[CmdletBinding()]
param(
    [string]$OutputDir = '',
    [switch]$SkipBuild
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8

$root = Split-Path -Parent $PSScriptRoot
if (-not $OutputDir) {
    $OutputDir = Join-Path $root 'build\windows-dist'
}

# Read version name from pubspec.yaml without modifying it
$pubspec = Get-Content -LiteralPath (Join-Path $root 'pubspec.yaml') -Encoding UTF8
$versionLine = $pubspec | Where-Object { $_ -match '^version:\s*([^\s+]+)' } | Select-Object -First 1
if (-not $versionLine -or $versionLine -notmatch '^version:\s*([^\s+]+)') {
    throw 'Cannot read version from pubspec.yaml.'
}
$appVersion = $Matches[1]
Write-Host "App version: $appVersion"

# Inline toolchain environment (works even when script execution policy blocks dot-sourcing)
$toolchain = Join-Path $root '.toolchain'
$env:JAVA_HOME = Join-Path $toolchain 'jdk'
$env:ANDROID_HOME = Join-Path $toolchain 'android-sdk'
$env:ANDROID_SDK_ROOT = Join-Path $toolchain 'android-sdk'
$env:ANDROID_USER_HOME = Join-Path $toolchain 'android-user'
$env:GRADLE_USER_HOME = Join-Path $toolchain 'gradle-cache'
$env:PUB_CACHE = Join-Path $toolchain 'pub-cache'
if (-not $env:PUB_HOSTED_URL) {
    $env:PUB_HOSTED_URL = 'https://pub.flutter-io.cn'
}
if (-not $env:FLUTTER_STORAGE_BASE_URL) {
    $env:FLUTTER_STORAGE_BASE_URL = 'https://storage.flutter-io.cn'
}
$innoDir = Join-Path $toolchain 'inno-setup'
$iscc = Join-Path $innoDir 'ISCC.exe'
$toolPaths = @(
    (Join-Path $toolchain 'flutter\bin'),
    (Join-Path $toolchain 'git\cmd'),
    (Join-Path $toolchain 'jdk\bin'),
    (Join-Path $toolchain 'android-sdk\cmdline-tools\latest\bin'),
    (Join-Path $toolchain 'android-sdk\platform-tools')
)
if (Test-Path -LiteralPath $iscc -PathType Leaf) {
    $toolPaths += $innoDir
}
$env:Path = ($toolPaths + ($env:Path -split ';' | Where-Object { $_ -and $_ -notin $toolPaths })) -join ';'

Push-Location $root
try {
    if (-not $SkipBuild) {
        Write-Host 'Running flutter build windows --release --no-pub ...'
        & (Join-Path $root 'tooling\flutter.cmd') build windows --release --no-pub
        if ($LASTEXITCODE -ne 0) {
            throw "flutter build windows failed with exit code $LASTEXITCODE."
        }
    }

    $releaseDir = Join-Path $root 'build\windows\x64\runner\Release'
    $required = @(
        (Join-Path $releaseDir 'mining_assistant.exe'),
        (Join-Path $releaseDir 'flutter_windows.dll'),
        (Join-Path $releaseDir 'data\flutter_assets')
    )
    foreach ($item in $required) {
        if (-not (Test-Path -LiteralPath $item)) {
            throw "Missing required Release artifact: $item"
        }
    }

    Write-Host '=== Release DLL inventory ==='
    $dlls = Get-ChildItem -LiteralPath $releaseDir -Recurse -Filter '*.dll' | Sort-Object FullName
    foreach ($dll in $dlls) {
        $rel = $dll.FullName.Substring($releaseDir.Length + 1)
        Write-Host ("  {0} ({1:N0} bytes)" -f $rel, $dll.Length)
    }
    $sqliteDll = $dlls | Where-Object { $_.Name -match 'sqlite' } | Select-Object -First 1
    if (-not $sqliteDll) {
        Write-Warning 'No *sqlite*.dll found in Release directory; verify sqlite3 native assets bundling!'
    } else {
        Write-Host "SQLite native DLL detected: $($sqliteDll.Name)"
    }

    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null

    # 1. Portable ZIP
    $portableBase = "mining-assistant-$appVersion-windows-x64-portable"
    $portableStage = Join-Path $root "build\windows-stage\$portableBase"
    $portableZip = Join-Path $OutputDir "$portableBase.zip"
    if (Test-Path -LiteralPath $portableStage) {
        Remove-Item -LiteralPath $portableStage -Recurse -Force
    }
    if (Test-Path -LiteralPath $portableZip) {
        Remove-Item -LiteralPath $portableZip -Force
    }
    New-Item -ItemType Directory -Path $portableStage -Force | Out-Null
    Copy-Item -Path (Join-Path $releaseDir '*') -Destination $portableStage -Recurse -Force
    Set-Content -LiteralPath (Join-Path $portableStage 'portable.flag') -Value 'portable' -Encoding ASCII
    @"
选矿计算助手 v$appVersion（Windows x64 绿色便携版）

使用说明：
1. 解压至任意可写目录后，双击 mining_assistant.exe 即可运行。
2. 保留 portable.flag 并确保 data\ 可写，计算历史与设置将保存到 data\mining_assistant.sqlite。缺少标记或目录不可写时，程序会改用系统用户目录。
3. 导出 Excel（.xlsx）与自定义公式（.miningformula）支持原生另存为对话框。
4. 升级前退出所有实例，备份旧版 data\mining_assistant.sqlite 以及同名的 -wal、-shm、-journal 文件（如有）。
5. 将新版完整解压到新的可写目录，首次启动前仅将备份的数据库及其附属文件复制到新 data\。请勿用旧 data\ 整体覆盖新目录，里面还有新版程序和资源。
6. 启动新版核对版本、历史和设置。确认无误前保留旧目录与备份。
"@ | Set-Content -LiteralPath (Join-Path $portableStage '使用说明.txt') -Encoding UTF8

    Write-Host "Creating portable ZIP: $portableZip ..."
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory(
        $portableStage,
        $portableZip,
        [System.IO.Compression.CompressionLevel]::Optimal,
        $false
    )

    # 2. Inno Setup installer EXE
    if (-not (Test-Path -LiteralPath $iscc -PathType Leaf)) {
        throw "Inno Setup compiler not found: $iscc"
    }
    $issPath = Join-Path $root 'packaging\windows\mining_assistant.iss'
    $setupBase = "mining-assistant-$appVersion-windows-x64-setup"
    $setupExe = Join-Path $OutputDir "$setupBase.exe"
    if (Test-Path -LiteralPath $setupExe) {
        Remove-Item -LiteralPath $setupExe -Force
    }
    Write-Host "Compiling Inno Setup installer: $setupExe ..."
    & $iscc "/DAppVersion=$appVersion" "/DSourceDir=$releaseDir" "/DOutputDir=$OutputDir" "/DOutputBaseFilename=$setupBase" $issPath
    if ($LASTEXITCODE -ne 0) {
        throw "ISCC failed with exit code $LASTEXITCODE."
    }

    # 3. SHA256SUMS.txt
    $sumLines = @()
    foreach ($artifact in @($portableZip, $setupExe)) {
        $info = Get-Item -LiteralPath $artifact
        $hash = (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash
        $sumLines += "$hash  $($info.Name)"
        Write-Host ("ARTIFACT: {0} | {1:N0} bytes | SHA-256: {2}" -f $info.Name, $info.Length, $hash)
    }
    $sumPath = Join-Path $OutputDir 'SHA256SUMS.txt'
    $sumLines | Set-Content -LiteralPath $sumPath -Encoding ASCII
    Write-Host "Checksums written to: $sumPath"
} finally {
    Pop-Location
}
