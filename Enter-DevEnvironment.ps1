# Configure tools and caches for the current PowerShell session.
$toolchainRoot = Join-Path $PSScriptRoot '.toolchain'
$flutterBin = Join-Path $toolchainRoot 'flutter\bin'
$gitBin = Join-Path $toolchainRoot 'git\cmd'
$javaRoot = Join-Path $toolchainRoot 'jdk'
$androidRoot = Join-Path $toolchainRoot 'android-sdk'
$sdkManagerBin = Join-Path $androidRoot 'cmdline-tools\latest\bin'
$platformTools = Join-Path $androidRoot 'platform-tools'

foreach ($tool in @(
    (Join-Path $flutterBin 'flutter.bat'),
    (Join-Path $gitBin 'git.exe'),
    (Join-Path $javaRoot 'bin\java.exe'),
    (Join-Path $sdkManagerBin 'sdkmanager.bat')
)) {
    if (-not (Test-Path -LiteralPath $tool -PathType Leaf)) {
        throw "Workspace tool is missing: $tool"
    }
}

$env:JAVA_HOME = $javaRoot
$env:ANDROID_HOME = $androidRoot
$env:ANDROID_SDK_ROOT = $androidRoot
$env:ANDROID_USER_HOME = Join-Path $toolchainRoot 'android-user'
$env:GRADLE_USER_HOME = Join-Path $toolchainRoot 'gradle-cache'
$env:PUB_CACHE = Join-Path $toolchainRoot 'pub-cache'

# Use the Flutter China User Group mirrors when no sources are already set.
if (-not $env:PUB_HOSTED_URL) {
    $env:PUB_HOSTED_URL = 'https://pub.flutter-io.cn'
}
if (-not $env:FLUTTER_STORAGE_BASE_URL) {
    $env:FLUTTER_STORAGE_BASE_URL = 'https://storage.flutter-io.cn'
}

$toolPaths = @($flutterBin, $gitBin, (Join-Path $javaRoot 'bin'), $sdkManagerBin, $platformTools)
$innoDir = Join-Path $toolchainRoot 'inno-setup'
if (Test-Path -LiteralPath (Join-Path $innoDir 'ISCC.exe') -PathType Leaf) {
    $toolPaths += $innoDir
}
$remainingPaths = $env:Path -split ';' | Where-Object { $_ -and $_ -notin $toolPaths }
$env:Path = ($toolPaths + $remainingPaths) -join ';'

Set-Alias -Name flutter -Value (Join-Path $PSScriptRoot 'tooling\flutter.cmd')
Set-Alias -Name dart -Value (Join-Path $PSScriptRoot 'tooling\dart.cmd')
