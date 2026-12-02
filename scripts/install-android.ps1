<#
.SYNOPSIS
  Installs (or updates) the TransClip APK over adb with Google Play recorded as its installer.

.DESCRIPTION
  Banking apps refuse to open while an accessibility service from a sideloaded app is enabled:
  they look up who installed each enabled service and only trust com.android.vending. Installing
  through adb with "-i com.android.vending" records Play as the installer, the same thing an
  installer app does through Shizuku. The APK itself is unchanged. An update keeps all app data
  (pairing, settings). The one-time grants are applied again afterwards.

.EXAMPLE
  .\scripts\install-android.ps1 -Serial b928c121
  .\scripts\install-android.ps1 -Serial b928c121 -Apk dist\TransClip-1.1.0.apk
#>
param(
    [string]$Serial,
    [string]$Apk
)

$ErrorActionPreference = 'Stop'
$pkg = 'io.transclip.app'
$playStore = 'com.android.vending'

function Find-Adb {
    $onPath = Get-Command adb -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }
    foreach ($sdk in @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, "$env:LOCALAPPDATA\Android\Sdk")) {
        if ($sdk -and (Test-Path "$sdk\platform-tools\adb.exe")) { return "$sdk\platform-tools\adb.exe" }
    }
    throw 'adb not found. Install Android platform-tools or set ANDROID_HOME.'
}

function Invoke-Adb([string[]]$AdbArgs) {
    $all = @()
    if ($Serial) { $all += @('-s', $Serial) }
    $all += $AdbArgs
    # cmd merges stderr into stdout without PowerShell 5.1 turning it into error records.
    $quoted = ($all | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }) -join ' '
    $out = cmd /c "`"$adb`" $quoted 2>&1"
    return ($out | Out-String).Trim()
}

$adb = Find-Adb
$root = Split-Path -Parent $PSScriptRoot

if (-not $Apk) {
    $latest = Get-ChildItem "$root\dist\TransClip-*.apk" -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $latest) { throw 'No dist\TransClip-*.apk found. Run scripts\build-release.ps1 or pass -Apk.' }
    $Apk = $latest.FullName
}
if (-not (Test-Path $Apk)) { throw "APK not found: $Apk" }
$Apk = (Resolve-Path $Apk).Path

$state = Invoke-Adb @('get-state')
if ($state -ne 'device') { throw "No usable device ($state). Connect one, or pass -Serial when several are attached." }

Write-Host "Installing $Apk with installer $playStore"
# Xiaomi/POCO reject USB installs while the screen is off.
Invoke-Adb @('shell', 'input', 'keyevent', 'KEYCODE_WAKEUP') | Out-Null
$result = Invoke-Adb @('install', '-r', '-i', $playStore, $Apk)
Write-Host $result
if ($result -notmatch 'Success') {
    if ($result -match 'UPDATE_INCOMPATIBLE') {
        throw 'The installed app is signed with a different key. Uninstall it first (pairing is lost) and run this again.'
    }
    throw 'Install failed.'
}

$installer = Invoke-Adb @('shell', "dumpsys package $pkg | grep installerPackageName")
Write-Host $installer
if ($installer -notmatch [regex]::Escape("installerPackageName=$playStore")) {
    throw 'The installer was not recorded as Google Play; banking apps will still flag TransClip.'
}

# Same one-time grants as a fresh setup; harmless when they are already held.
foreach ($perm in @('android.permission.WRITE_SECURE_SETTINGS', 'android.permission.BLUETOOTH_CONNECT', 'android.permission.POST_NOTIFICATIONS')) {
    $r = Invoke-Adb @('shell', 'pm', 'grant', $pkg, $perm)
    if ($r) { Write-Host "pm grant $perm : $r" }
}
Invoke-Adb @('shell', 'dumpsys', 'deviceidle', 'whitelist', "+$pkg") | Out-Null

Write-Host 'Done. Turn the TransClip accessibility service off and on once, then open the banking app.'
