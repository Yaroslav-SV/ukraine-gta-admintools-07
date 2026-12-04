# UKRAINE GTA Admin Tools 07 | Made by Yaroslav Sviridov
# Основна логіка нижче захищена (зашифрована). Блок автооновлення вище — звичайний текст.
$global:ToolRoot = $PSScriptRoot

# ---- Автооновлення (цей блок НЕ зашифрований — сюди можна вписати свій GitHub) ----
$RepoOwner = 'Yaroslav-SV'                  # <- ваш логін на GitHub
$RepoName  = 'ukraine-gta-admintools-07'     # <- назва репозиторію
$Branch    = 'main'
$GhToken   = ''                              # <- (необов'язково) токен для приватного репозиторію; порожньо = публічний

$global:UpdLogFile = Join-Path (Join-Path $env:APPDATA 'UkraineGtaAdminTool') 'update.log'
function Write-UpdLog($t) {
    try {
        New-Item -ItemType Directory -Force -Path (Split-Path $global:UpdLogFile) | Out-Null
        Add-Content -Path $global:UpdLogFile -Value ((Get-Date).ToString('u') + '  ' + $t)
    } catch {}
}
function Parse-UATVersion([string]$text) {
    if ($null -eq $text) { return $null }
    $t = $text.Trim()
    if (-not $t) { return $null }
    if ($t -notmatch '\.') { $t = $t + '.0' }   # "7" -> "7.0", щоб System.Version це прийняв
    try { return [version]$t } catch { return $null }
}
function ConvertTo-UATText($content) {
    # Invoke-WebRequest іноді повертає .Content як byte[] замість рядка (залежно від Content-Type відповіді) - приводимо явно.
    if ($null -eq $content) { return '' }
    if ($content -is [byte[]]) { return [System.Text.Encoding]::UTF8.GetString($content) }
    return [string]$content
}

function Test-ForUpdate([bool]$Verbose) {
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $apiBase = "https://api.github.com/repos/$RepoOwner/$RepoName/contents"
        $ghHeaders = @{ 'User-Agent' = 'UkraineGtaAdminTools' }
        if ($GhToken) { $ghHeaders['Authorization'] = "token $GhToken" }
        $rawHeaders = $ghHeaders + @{ 'Accept' = 'application/vnd.github.v3.raw' }
        $localVerFile = Join-Path $global:ToolRoot 'version.txt'
        $skipFile = Join-Path $global:ToolRoot 'skip_version.txt'
        $localVerText = $null
        if (Test-Path -LiteralPath $localVerFile) { $localVerText = Get-Content -LiteralPath $localVerFile -Raw }
        $localVer = Parse-UATVersion $localVerText
        if (-not $localVer) { $localVer = [version]'0.0' }
        $skipVerText = $null
        if (Test-Path -LiteralPath $skipFile) { $skipVerText = Get-Content -LiteralPath $skipFile -Raw }
        $skipVer = Parse-UATVersion $skipVerText
        Write-UpdLog ("Перевірка. Локальна версія: $localVer. URL: $apiBase/version.txt")

        $resp = Invoke-WebRequest -Uri "$apiBase/version.txt`?ref=$Branch" -Headers $rawHeaders -UseBasicParsing -TimeoutSec 8
        $remoteVerText = ConvertTo-UATText $resp.Content
        $remoteVer = Parse-UATVersion $remoteVerText
        Write-UpdLog ("Відповідь GitHub: '" + $remoteVerText.Trim() + "' (розпізнано як: $remoteVer)")

        if (-not $remoteVer) {
            Write-UpdLog 'version.txt на GitHub не вдалося розпізнати як номер версії.'
            if ($Verbose) {
                Add-Type -AssemblyName PresentationFramework
                [void][System.Windows.MessageBox]::Show("Не вдалося перевірити оновлення: файл version.txt на GitHub не містить коректного номера версії (приклади правильного формату: 1.1, 2.0).`n`nВміст відповіді: " + $remoteVerText, 'Перевірка оновлень')
            }
            return
        }
        if ($remoteVer -le $localVer) {
            Write-UpdLog "Версія актуальна ($localVer), оновлення не потрібне."
            if ($Verbose) {
                Add-Type -AssemblyName PresentationFramework
                [void][System.Windows.MessageBox]::Show("У вас встановлена остання версія ($localVer).`n`nНа GitHub: $remoteVer.", 'Перевірка оновлень')
            }
            return
        }
        if ($skipVer -and $remoteVer -eq $skipVer -and -not $Verbose) {
            Write-UpdLog "Версію $remoteVer вже відхилено раніше — не питаю повторно автоматично."
            return
        }

        Add-Type -AssemblyName PresentationFramework
        $msg = "Доступне оновлення Admin Tools до версії $remoteVer (зараз встановлено $localVer).`n`nОновити зараз?"
        $ans = [System.Windows.MessageBox]::Show($msg, 'UKRAINE GTA Admin Tools — оновлення', 'YesNo', 'Question')
        Write-UpdLog "Користувач відповів: $ans"
        if ($ans -eq 'Yes') {
            $ufiles = 'AdminTool.ps1', 'Atools_07.ico', 'logo07.png', 'bgpattern.png'
            $tmp = Join-Path $env:TEMP ('UATupd_' + [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $tmp | Out-Null
            $ok = $true
            foreach ($f in $ufiles) {
                try { Invoke-WebRequest -Uri "$apiBase/$f`?ref=$Branch" -Headers $rawHeaders -OutFile (Join-Path $tmp $f) -UseBasicParsing -TimeoutSec 20 }
                catch { $ok = $false; Write-UpdLog ("Помилка завантаження " + $f + ': ' + $_.Exception.Message) }
            }
            if ($ok) {
                foreach ($f in $ufiles) { Copy-Item -LiteralPath (Join-Path $tmp $f) -Destination (Join-Path $global:ToolRoot $f) -Force }
                Set-Content -LiteralPath $localVerFile -Value $remoteVer.ToString() -Encoding ASCII
                Remove-Item -LiteralPath $skipFile -Force -ErrorAction SilentlyContinue
                Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
                Write-UpdLog "Оновлено до версії $remoteVer. Перезапуск."
                $me = Join-Path $global:ToolRoot 'AdminTool.ps1'
                Start-Process powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden', '-File', "`"$me`"")
                [System.Environment]::Exit(0)
            } else {
                Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
                [void][System.Windows.MessageBox]::Show('Не вдалося завантажити оновлення (перевірте інтернет). Запускаю поточну версію.', 'UKRAINE GTA Admin Tools')
            }
        } else {
            Set-Content -LiteralPath $skipFile -Value $remoteVer.ToString() -Encoding ASCII
        }
    } catch {
        Write-UpdLog ('Помилка перевірки: ' + $_.Exception.Message)
        if ($Verbose) {
            try {
                Add-Type -AssemblyName PresentationFramework
                [void][System.Windows.MessageBox]::Show('Не вдалося перевірити оновлення: ' + $_.Exception.Message, 'Перевірка оновлень')
            } catch {}
        }
    }
}
Test-ForUpdate $false
# ---- Кінець блоку автооновлення ----

try {
    $d = @(
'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'
    ) -join ''
    $h = [System.Security.Cryptography.SHA256]::Create()
    $k = $h.ComputeHash([System.Text.Encoding]::UTF8.GetBytes(('c3b686d0de8b2dee' + 'e34cf4709ffb3063')))
    $b = [Convert]::FromBase64String($d)
    $iv = New-Object byte[] 16
    [Array]::Copy($b, 0, $iv, 0, 16)
    $aes = [System.Security.Cryptography.Aes]::Create()
    $aes.Mode = 'CBC'; $aes.Padding = 'PKCS7'; $aes.Key = $k; $aes.IV = $iv
    $p = $aes.CreateDecryptor().TransformFinalBlock($b, 16, $b.Length - 16)
    $ms = New-Object System.IO.MemoryStream(, $p)
    $ds = New-Object System.IO.Compression.DeflateStream($ms, [System.IO.Compression.CompressionMode]::Decompress)
    $sr = New-Object System.IO.StreamReader($ds, [System.Text.Encoding]::UTF8)
    $c = $sr.ReadToEnd()
    Invoke-Expression $c
}
catch {
    try { Add-Type -AssemblyName PresentationFramework; [void][System.Windows.MessageBox]::Show(($_ | Out-String), 'Admin Tools') } catch {}
}
