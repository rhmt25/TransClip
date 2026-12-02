<#
.SYNOPSIS
  Arrow-key menu that installs or updates TransClip on this PC and on phones attached over USB.

.DESCRIPTION
  Installs the release files of the current version from dist\. Before the menu opens it checks
  that they are newer than every source file and runs build-release.ps1 -SkipTests when they are
  missing or out of date, so what gets installed is always the latest code. Use -NoBuild to skip.
  Phones go through install-android.ps1, so Google Play is recorded as the installer.
  Windows: the running app is asked to quit, the exe is copied to
  %LOCALAPPDATA%\Programs\TransClip and started again (it re-registers its autostart entry).
  Start it with Update-TransClip.cmd in the repo root.
#>

param([switch]$NoBuild)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$pkg = 'io.transclip.app'
$winDir = "$env:LOCALAPPDATA\Programs\TransClip"
$winExe = "$winDir\transclip.exe"

function Find-Adb {
    $onPath = Get-Command adb -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }
    foreach ($sdk in @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, "$env:LOCALAPPDATA\Android\Sdk")) {
        if ($sdk -and (Test-Path "$sdk\platform-tools\adb.exe")) { return "$sdk\platform-tools\adb.exe" }
    }
    return $null
}

function Invoke-Adb([string[]]$AdbArgs) {
    $quoted = ($AdbArgs | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }) -join ' '
    return ((cmd /c "`"$adb`" $quoted 2>&1") | Out-String).Trim()
}

function Get-Version {
    $m = Select-String -Path "$root\android\app\build.gradle.kts" -Pattern 'versionName\s*=\s*"([^"]+)"' |
        Select-Object -First 1
    return $m.Matches[0].Groups[1].Value
}

# Newest write time of the given source folders and files (build output folders are ignored).
function Get-NewestSource([string[]]$Dirs, [string[]]$Files) {
    $newest = Get-Date '2000-01-01'
    $all = @($Files | Where-Object { Test-Path $_ } | ForEach-Object { Get-Item $_ })
    foreach ($d in $Dirs) {
        if (Test-Path $d) {
            $all += Get-ChildItem $d -Recurse -File -ErrorAction SilentlyContinue |
                Where-Object { $_.FullName -notmatch '[\\/](target|build|bin)[\\/]' }
        }
    }
    foreach ($f in $all) { if ($f.LastWriteTime -gt $newest) { $newest = $f.LastWriteTime } }
    return $newest
}

# Rebuilds dist\ when an artifact is missing or older than the newest source of its platform.
function Update-Artifacts {
    $winSrc = Get-NewestSource @("$root\windows\app", "$root\windows\crates") @("$root\windows\Cargo.toml", "$root\windows\Cargo.lock")
    $andSrc = Get-NewestSource @("$root\android\app\src", "$root\android\engine\src", "$root\android\proto\src") @("$root\android\app\build.gradle.kts", "$root\android\build.gradle.kts")
    $stale = @()
    foreach ($a in @(@($apkFile, $andSrc), @($exeFile, $winSrc))) {
        $file = $a[0]; $src = $a[1]
        if (-not (Test-Path $file)) { $stale += "$(Split-Path $file -Leaf) (belum ada)" }
        elseif ((Get-Item $file).LastWriteTime -lt $src) { $stale += "$(Split-Path $file -Leaf) (lebih lama dari kode)" }
    }
    if (-not $stale) { return }
    Write-Host "File di dist\ belum terbaru: $($stale -join ', ')" -ForegroundColor Yellow
    if ($NoBuild) { Write-Host 'Dilewati karena -NoBuild.' -ForegroundColor Yellow; return }
    Write-Host 'Membangun ulang (tanpa tes), mohon tunggu...' -ForegroundColor Cyan
    & "$PSScriptRoot\build-release.ps1" -SkipTests
    if ($LASTEXITCODE -ne 0 -and $null -ne $LASTEXITCODE) { throw 'Build gagal.' }
}
function Get-Phones {
    if (-not $adb) { return @() }
    $lines = (Invoke-Adb @('devices')) -split "`r?`n" | Select-Object -Skip 1
    $phones = @()
    foreach ($line in $lines) {
        if ($line -notmatch '^(\S+)\s+(\S+)') { continue }
        $serial = $Matches[1]; $state = $Matches[2]
        $name = $serial; $installed = ''
        if ($state -eq 'device') {
            $name = Invoke-Adb @('-s', $serial, 'shell', 'getprop', 'ro.product.marketname')
            if (-not $name) { $name = Invoke-Adb @('-s', $serial, 'shell', 'getprop', 'ro.product.model') }
            $v = Invoke-Adb @('-s', $serial, 'shell', "dumpsys package $pkg | grep versionName")
            if ($v -match 'versionName=(\S+)') { $installed = $Matches[1] }
        }
        $phones += [pscustomobject]@{ Serial = $serial; State = $state; Name = $name; Installed = $installed }
    }
    return $phones
}

function Install-Windows {
    Write-Host "`n=== Windows (PC ini) ===" -ForegroundColor Cyan
    if (-not (Test-Path $exeFile)) { throw "Tidak ada $exeFile. Jalankan scripts\build-release.ps1 dulu." }
    $running = Get-Process transclip -ErrorAction SilentlyContinue
    if ($running) {
        Write-Host 'Menutup TransClip yang sedang berjalan...'
        $cli = ($running | Select-Object -First 1).Path
        if (-not $cli) { $cli = $winExe }
        if (Test-Path $cli) { & $cli --quit | Out-Null }
        $deadline = (Get-Date).AddSeconds(15)
        while ((Get-Process transclip -ErrorAction SilentlyContinue) -and (Get-Date) -lt $deadline) {
            Start-Sleep -Milliseconds 300
        }
        if (Get-Process transclip -ErrorAction SilentlyContinue) {
            Write-Host 'Tidak menutup sendiri dalam 15 detik, proses dihentikan paksa.'
            Get-Process transclip -ErrorAction SilentlyContinue | Stop-Process -Force
            Start-Sleep -Milliseconds 500
        }
    }
    New-Item -ItemType Directory -Force $winDir | Out-Null
    Copy-Item $exeFile $winExe -Force
    Start-Process $winExe
    Write-Host "Terpasang: $winExe ($version), sudah dijalankan." -ForegroundColor Green
}

function Install-Phone($phone) {
    Write-Host "`n=== HP: $($phone.Name) ($($phone.Serial)) ===" -ForegroundColor Cyan
    if ($phone.State -ne 'device') {
        throw "Status '$($phone.State)'. Buka kunci HP dan izinkan USB debugging untuk PC ini."
    }
    if (-not (Test-Path $apkFile)) { throw "Tidak ada $apkFile. Jalankan scripts\build-release.ps1 dulu." }
    Write-Host 'Bila muncul pop-up "Install via USB" di HP, ketuk Install.' -ForegroundColor Yellow
    & "$PSScriptRoot\install-android.ps1" -Serial $phone.Serial -Apk $apkFile
    Write-Host 'Selesai.' -ForegroundColor Green
}

function Invoke-Target($target) {
    try {
        if ($target -eq 'windows') { Install-Windows } else { Install-Phone $target }
        return $true
    } catch {
        Write-Host "GAGAL: $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}

function Build-Menu {
    $items = @()
    $phones = @(Get-Phones)
    $all = @('windows') + @($phones | Where-Object { $_.State -eq 'device' })
    $items += [pscustomobject]@{ Label = "Update semua (Windows + $($all.Count - 1) HP)"; Action = 'all'; Targets = $all }
    $winNow = ''
    if (Test-Path $winExe) { $winNow = (Get-Item $winExe).VersionInfo.ProductVersion }
    if (-not $winNow) { $winNow = $(if (Test-Path $winExe) { 'terpasang' } else { 'belum terpasang' }) }
    $items += [pscustomobject]@{ Label = "Windows (PC ini)  [$winNow]"; Action = 'one'; Targets = @('windows') }
    $i = 1
    foreach ($p in $phones) {
        $note = if ($p.State -ne 'device') { $p.State } elseif ($p.Installed) { $p.Installed } else { 'belum terpasang' }
        $items += [pscustomobject]@{ Label = "HP $i : $($p.Name) ($($p.Serial))  [$note]"; Action = 'one'; Targets = @($p) }
        $i++
    }
    $items += [pscustomobject]@{ Label = 'Muat ulang daftar HP'; Action = 'refresh'; Targets = @() }
    $items += [pscustomobject]@{ Label = 'Keluar'; Action = 'exit'; Targets = @() }
    return $items
}

function Show-Menu($items, [int]$selected) {
    Clear-Host
    Write-Host "TransClip $version - install / update lewat USB" -ForegroundColor Cyan
    if (-not $adb) { Write-Host 'adb tidak ditemukan; hanya Windows yang bisa dipasang.' -ForegroundColor Yellow }
    Write-Host "Panah atas/bawah untuk memilih, Enter untuk menjalankan, Esc untuk keluar.`n"
    for ($i = 0; $i -lt $items.Count; $i++) {
        if ($i -eq $selected) { Write-Host "  > $($items[$i].Label)" -ForegroundColor Black -BackgroundColor Cyan }
        else { Write-Host "    $($items[$i].Label)" }
    }
}

$adb = Find-Adb
$version = Get-Version
$apkFile = "$root\dist\TransClip-$version.apk"
$exeFile = "$root\dist\TransClip-$version-windows-x64.exe"

Update-Artifacts

Write-Host 'Mencari HP yang terhubung...'
$items = Build-Menu
$selected = 0
$cursor = [Console]::CursorVisible
try {
    [Console]::CursorVisible = $false
    while ($true) {
        Show-Menu $items $selected
        $key = [Console]::ReadKey($true).Key
        if ($key -eq 'UpArrow') { $selected = ($selected - 1 + $items.Count) % $items.Count; continue }
        if ($key -eq 'DownArrow') { $selected = ($selected + 1) % $items.Count; continue }
        if ($key -eq 'Escape') { break }
        if ($key -ne 'Enter') { continue }

        $item = $items[$selected]
        if ($item.Action -eq 'exit') { break }
        if ($item.Action -eq 'refresh') {
            Clear-Host; Write-Host 'Mencari HP yang terhubung...'
            $items = Build-Menu; $selected = 0; continue
        }

        [Console]::CursorVisible = $true
        Clear-Host
        $failed = 0
        foreach ($t in $item.Targets) { if (-not (Invoke-Target $t)) { $failed++ } }
        $ok = $item.Targets.Count - $failed
        Write-Host "`nRingkasan: $ok berhasil, $failed gagal." -ForegroundColor $(if ($failed) { 'Yellow' } else { 'Green' })
        Write-Host 'Tekan tombol apa saja untuk kembali ke menu.'
        [Console]::ReadKey($true) | Out-Null
        [Console]::CursorVisible = $false
        Clear-Host; Write-Host 'Mencari HP yang terhubung...'
        $items = Build-Menu
    }
} finally {
    [Console]::CursorVisible = $cursor
}
