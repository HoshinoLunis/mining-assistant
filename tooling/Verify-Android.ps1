#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_.:-]*$')]
    [string]$DeviceId,

    [ValidateSet('Quick', 'Full')]
    [string]$Mode = 'Quick',

    [string]$AdbPath,

    [string]$LogDirectory = (Join-Path ([IO.Path]::GetTempPath()) (
        'mining-android-' + (Get-Date -Format yyyyMMdd-HHmmss-fff)
    ))
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$root = Split-Path $PSScriptRoot
$package = 'dev.mineraltools.mining_assistant'
$remoteUi = '/sdcard/mining-verify-' + [guid]::NewGuid().ToString('N') + '.xml'
$LogDirectory = (New-Item -ItemType Directory -Path $LogDirectory -Force).FullName
$log = Join-Path $LogDirectory 'verification.log'
$deviceReady = $false

function Write-Log([string]$Message) {
    $Message | Add-Content -LiteralPath $log -Encoding utf8
    Write-Host $Message
}

function Invoke-Tool([string]$Program, [string[]]$Arguments) {
    Write-Log ("$Program " + ($Arguments -join ' '))
    $lines = & $Program @Arguments 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
    foreach ($line in $lines) { Write-Log $line }
    Write-Log "Exit code $code"
    if ($code -ne 0) { throw "$Program failed with exit code $code." }
    return $lines
}

function Invoke-Adb([string[]]$Arguments) {
    Invoke-Tool $AdbPath (@('-s', $DeviceId) + $Arguments)
}

function Invoke-DeviceShell([string]$Command) {
    Invoke-Adb @('shell', $Command)
}

function Start-App {
    $null = Invoke-DeviceShell "am force-stop $package"
    $launch = Invoke-DeviceShell "am start -W -n $package/.MainActivity"
    if (($launch -join "`n") -notmatch '(?m)^Status:\s*ok\s*$') {
        throw 'The launcher activity did not cold-start successfully.'
    }
    if (-not (Invoke-DeviceShell "pidof $package")) { throw 'Application process missing.' }
}

function Get-UiTree {
    $command = "rm -f $remoteUi && uiautomator dump $remoteUi >/dev/null && cat $remoteUi"
    $raw = & $AdbPath -s $DeviceId shell $command 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Accessibility snapshot failed: $raw" }
    [xml]($raw -join "`n")
}

function Find-UiNode([xml]$Tree, [string]$Pattern, [string]$ClassName = '') {
    $Tree.SelectNodes('//node') | Where-Object {
        (-not $ClassName -or $_.GetAttribute('class') -eq $ClassName) -and
        ($_.GetAttribute('text') -match $Pattern -or
         $_.GetAttribute('content-desc') -match $Pattern)
    } | Select-Object -First 1
}

function Wait-UiNode([string]$Pattern, [string]$ClassName = '', [string]$Evidence = '', [switch]$Scroll) {
    $lastError = ''
    $tree = $null
    for ($attempt = 1; $attempt -le 5; $attempt++) {
        try {
            $tree = Get-UiTree
            $node = Find-UiNode $tree $Pattern $ClassName
            if ($node) {
                if ($Evidence) { $tree.Save((Join-Path $LogDirectory "$Evidence.xml")) }
                Write-Log "Found UI element matching $Pattern"
                return $node
            }
            if ($Scroll -and $attempt -lt 5) {
                $rootNode = $tree.SelectSingleNode('//node[@scrollable="true"]')
                if (-not $rootNode) { $rootNode = $tree.SelectSingleNode('/hierarchy/node') }
                if ($rootNode -and $rootNode.GetAttribute('bounds') -match '^\[(\d+),(\d+)\]\[(\d+),(\d+)\]$') {
                    $x = ([int]$Matches[1] + [int]$Matches[3]) -shr 1
                    $top = [int]$Matches[2]
                    $height = [int]$Matches[4] - $top
                    $fromY = [int]($top + 0.8 * $height)
                    $toY = [int]($top + 0.35 * $height)
                    $null = Invoke-DeviceShell "input swipe $x $fromY $x $toY 320"
                }
            }
        } catch {
            $lastError = $_.Exception.Message
        }
        Start-Sleep -Milliseconds 400
    }
    if ($tree) { $tree.Save((Join-Path $LogDirectory 'last-ui.xml')) }
    throw "UI element not found: $Pattern. $lastError"
}

function Touch-UiNode([System.Xml.XmlElement]$Node) {
    if ($Node.GetAttribute('bounds') -notmatch '^\[(\d+),(\d+)\]\[(\d+),(\d+)\]$') {
        throw 'An accessible UI node has no tappable bounds.'
    }
    $x = ([int]$Matches[1] + [int]$Matches[3]) -shr 1
    $y = ([int]$Matches[2] + [int]$Matches[4]) -shr 1
    $null = Invoke-DeviceShell "input tap $x $y"
}

function Touch-Label([string]$Label, [switch]$Scroll) {
    Touch-UiNode (Wait-UiNode ('(?m)^' + [regex]::Escape($Label) + '$') -Scroll:$Scroll)
}

function Hide-Keyboard {
    $keyboard = & $AdbPath -s $DeviceId shell 'dumpsys input_method' 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Cannot check the Android keyboard: $keyboard" }
    if (($keyboard -join "`n") -match '\b(?:mInputShown|inputShown)=true\b') {
        $null = Invoke-DeviceShell 'input keyevent 4'
    }
}

function Set-NumericField([string]$Label, [int]$Index, [string]$Value) {
    $class = 'android.widget.EditText'
    $tree = Get-UiTree
    $field = Find-UiNode $tree ([regex]::Escape($Label)) $class
    if (-not $field) {
        # Android's accessibility dump can omit the InputDecoration label of
        # an empty Flutter TextField. The two verification forms each expose
        # exactly two numeric fields in reading order.
        $fields = $tree.SelectNodes("//node[@class='$class' and @package='$package']")
        if ($fields.Count -ne 2) {
            $tree.Save((Join-Path $LogDirectory 'last-ui.xml'))
            throw "Cannot locate the input $Label in its two-field form."
        }
        $field = $fields[$Index]
    }
    Touch-UiNode $field
    $null = Invoke-DeviceShell "input text $Value"
    $null = Wait-UiNode ('^' + [regex]::Escape($Value) + '$') $class
    Hide-Keyboard
}

function Test-CalculatorHistory {
    # Distinct input text also proves that the record came from this run.
    $feedInput = ('0' * (Get-Random -Minimum 1 -Maximum 15)) + '100.' + ('0' * (Get-Random -Minimum 1 -Maximum 15))
    $productInput = ('0' * (Get-Random -Minimum 1 -Maximum 15)) + '25.' + ('0' * (Get-Random -Minimum 1 -Maximum 15))
    Touch-UiNode (Wait-UiNode '(?m)^分类(?:\s|$)')
    $null = Wait-UiNode '(?m)^工具分类$'
    Touch-UiNode (Wait-UiNode '(?m)^选矿指标(?:\s|$)' -Scroll)
    Touch-UiNode (Wait-UiNode '(?m)^干基产率(?:\s|$)' -Scroll)
    Set-NumericField '干给矿质量' 0 $feedInput
    Set-NumericField '干产品质量' 1 $productInput
    Touch-Label '计算' -Scroll
    $null = Wait-UiNode '(?m)^25(?:\.0+)?\s*%' -Scroll -Evidence 'yield-result'
    Touch-UiNode (Wait-UiNode '(?m)^查看计算过程(?:,|\s|$)' -Scroll)
    $null = Wait-UiNode '统一质量单位|干基产率\s*=' -Evidence 'yield-teaching' -Scroll
    $null = Wait-UiNode '(?m)(?:^|=\s*)25(?:\.0+)?\s*%' -Scroll
    Touch-Label '保存记录' -Scroll
    $null = Wait-UiNode '已保存|保存成功' -Evidence 'yield-saved'

    Start-App
    Touch-UiNode (Wait-UiNode '(?m)^历史(?:\s|$)')
    $null = Wait-UiNode '(?m)^计算历史$'
    $searchClass = 'android.widget.EditText'
    # Android omits the hint on the empty Flutter search field.
    $history = Get-UiTree
    $searchFields = $history.SelectNodes("//node[@class='$searchClass' and @package='$package']")
    if ($searchFields.Count -ne 1) {
        $history.Save((Join-Path $LogDirectory 'last-ui.xml'))
        throw 'Cannot locate the single history search field.'
    }
    Touch-UiNode $searchFields[0]
    $null = Invoke-DeviceShell "input text $feedInput"
    $null = Wait-UiNode ('^' + [regex]::Escape($feedInput) + '$') $searchClass
    Hide-Keyboard
    Touch-UiNode (Wait-UiNode '(?m)^100 kg · 25 kg$' -Scroll -Evidence 'history-search-summary')
    $null = Wait-UiNode '(?m)^记录详情$'
    $null = Wait-UiNode '(?m)^公式标识：dry_mass_yield$'
    $null = Wait-UiNode '(?m)^公式版本：1$' -Evidence 'history-formula-version'
    $null = Wait-UiNode '(?m)^计算时间：\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$' -Evidence 'history-calculated-at'
    $null = Wait-UiNode ([regex]::Escape("干给矿质量：「$feedInput」 kg")) -Scroll
    $null = Wait-UiNode ([regex]::Escape("干产品质量：「$productInput」 kg")) -Scroll -Evidence 'history-original-inputs'
    $null = Wait-UiNode '(?m)^(?:干基产率：)?25 %$' -Scroll -Evidence 'history-result'
    Write-Log 'Device calculation, teaching, save and cold-start history passed.'
}

function Test-ReagentCalculation {
    Start-App
    Touch-UiNode (Wait-UiNode '(?m)^分类(?:\s|$)')
    $null = Wait-UiNode '(?m)^工具分类$'
    Touch-UiNode (Wait-UiNode '(?m)^药剂配制与用量(?:\s|$)' -Scroll)
    Touch-UiNode (Wait-UiNode '(?m)^按体积计算药剂质量(?:\s|$)' -Scroll)
    Set-NumericField '药剂质量浓度' 0 '3'
    Set-NumericField '配成溶液总体积' 1 '50'
    Touch-Label '计算' -Scroll
    $null = Wait-UiNode '(?m)^1\.5\s*g(?:\s|$)' -Scroll -Evidence 'reagent-result'
    Touch-UiNode (Wait-UiNode '(?m)^查看计算过程(?:,|\s|$)' -Scroll)
    $null = Wait-UiNode '3(?:\.0+)?\s*% \(m/V\)' -Scroll -Evidence 'reagent-teaching'
    Write-Log 'Device reagent calculation passed: 3% (m/V), 50 mL, 1.5 g.'
}

function Test-DeviceLogs([string]$Since) {
    $deviceLogs = Invoke-DeviceShell "logcat -d -v threadtime -T '$Since' -s flutter AndroidRuntime"
    $deviceLogs | Set-Content -LiteralPath (Join-Path $LogDirectory 'device-logcat.log') -Encoding utf8
    if ($deviceLogs -match '\bE\s+flutter\s*:|Exception caught by .*library|RenderFlex.*overflow|FlutterError|FATAL EXCEPTION') {
        throw 'Flutter exception, layout overflow, or Android crash found in device-logcat.log.'
    }
    Write-Log 'No Flutter exception, layout overflow, or Android crash found in device logs.'
}

Push-Location $root
try {
    Write-Log "Mode $Mode, device $DeviceId, UTC $([DateTime]::UtcNow.ToString('o'))"
    . .\Enter-DevEnvironment.ps1
    if (-not $AdbPath) { $AdbPath = (Get-Command adb -CommandType Application).Source }
    if ($DeviceId -match ':\d+$') {
        $null = Invoke-Tool $AdbPath @('connect', $DeviceId)
    }
    if ((Invoke-Adb @('get-state') | Select-Object -Last 1) -ne 'device') {
        throw "ADB device $DeviceId is unavailable or requires authorization."
    }
    $deviceReady = $true

    $abiList = (Invoke-DeviceShell 'getprop ro.product.cpu.abilist' | Select-Object -Last 1).Split(',')
    $target = @{ 'x86_64' = 'android-x64'; 'arm64-v8a' = 'android-arm64' }
    $abi = $abiList | Where-Object { $target.ContainsKey($_.Trim()) } | Select-Object -First 1
    if (-not $abi) { throw "Device reports no supported 64-bit ABI: $abiList" }
    $abi = $abi.Trim()
    Write-Log "Selected Android ABI $abi"

    if ($Mode -eq 'Full') {
        $null = Invoke-Tool 'dart' @('format', '--output=none', '--set-exit-if-changed', 'packages/mining_core/lib', 'packages/mining_core/test', 'lib', 'test')
        Push-Location packages/mining_core
        try {
            $null = Invoke-Tool 'dart' @('analyze')
            $null = Invoke-Tool 'dart' @('test', '--reporter', 'expanded')
        } finally { Pop-Location }
        $null = Invoke-Tool 'flutter' @('analyze', '--no-pub')
        $null = Invoke-Tool 'flutter' @('test', '--no-pub', '--reporter', 'expanded')
    }

    $null = Invoke-Tool 'flutter' @('build', 'apk', '--debug', '--no-pub', '--split-per-abi', '--target-platform', $target[$abi])
    $apk = (Resolve-Path "build/app/outputs/flutter-apk/app-$abi-debug.apk").Path
    $apkHash = Get-FileHash -LiteralPath $apk -Algorithm SHA256
    Write-Log "APK SHA-256 $($apkHash.Hash) $apk"
    $buildTools = Get-ChildItem (Join-Path $env:ANDROID_SDK_ROOT 'build-tools') -Directory |
        Sort-Object { [version]($_.Name -replace '-.*$','') } -Descending |
        Where-Object { Test-Path (Join-Path $_.FullName 'apksigner.bat') } |
        Select-Object -First 1
    if (-not $buildTools) { throw 'Android SDK Build Tools with apksigner are required.' }
    $null = Invoke-Tool (Join-Path $buildTools.FullName 'apksigner.bat') @('verify', '--verbose', '--print-certs', $apk)

    # -r keeps existing data. A signature mismatch fails and is not retried by uninstalling.
    $installation = Invoke-Adb @('install', '-r', $apk)
    if (($installation -join "`n") -notmatch '(?m)^Success\s*$') { throw 'ADB did not confirm installation.' }
    if ($Mode -eq 'Full') {
        $deviceLogStart = Invoke-DeviceShell "date '+%m-%d %H:%M:%S.000'" | Select-Object -Last 1
    }
    Start-App
    if ($Mode -eq 'Full') {
        Test-CalculatorHistory
        Test-ReagentCalculation
        Test-DeviceLogs $deviceLogStart
    }
    Write-Log 'Android verification completed successfully.'
} catch {
    Write-Log "FAILED $($_.Exception.Message)"
    exit 1
} finally {
    if ($deviceReady -and $Mode -eq 'Full') {
        & $AdbPath -s $DeviceId shell "rm -f $remoteUi" *> $null
    }
    Pop-Location
    Write-Host "Verification log $log"
}
