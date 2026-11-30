param(
    [string]$AvdName = 'Internship_API35',
    [ValidateRange(5554, 5682)][int]$Port = 5554
)
$ErrorActionPreference = 'Stop'
if ($Port % 2 -ne 0) { Write-Host 'Android emulator console ports must be even.'; exit 1 }
$TaskProjectDir = Split-Path -Parent $PSScriptRoot
$TaskWorkspaceDir = Split-Path -Parent (Split-Path -Parent $TaskProjectDir)
$TaskToolingDir = Join-Path $TaskWorkspaceDir 'work\tooling'
$TaskSdk = Join-Path $TaskToolingDir 'android-sdk'
if (!(Test-Path -LiteralPath $TaskSdk)) { $TaskSdk = $env:ANDROID_HOME }
if (!$TaskSdk) { Write-Host 'Android SDK not found. Open the local development workspace or set ANDROID_HOME.'; exit 1 }
$TaskEmulator = Join-Path $TaskSdk 'emulator\emulator.exe'
$TaskAdb = Join-Path $TaskSdk 'platform-tools\adb.exe'
if (!(Test-Path -LiteralPath $TaskEmulator) -or !(Test-Path -LiteralPath $TaskAdb)) {
    Write-Host 'Install Android Emulator and Android SDK Platform-Tools first. See DEBUGGING.md.'; exit 1
}
$env:ANDROID_HOME = $TaskSdk
if (!$env:ANDROID_AVD_HOME) { $env:ANDROID_AVD_HOME = Join-Path $TaskWorkspaceDir 'work\android-avd' }
if (!$env:ANDROID_EMULATOR_HOME) { $env:ANDROID_EMULATOR_HOME = Join-Path $TaskWorkspaceDir 'work\android-emulator-config' }
$TaskAvds = @(& $TaskEmulator -list-avds)
if ($LASTEXITCODE -ne 0 -or $TaskAvds -notcontains $AvdName) {
    Write-Host "Virtual phone '$AvdName' is not configured. See DEBUGGING.md."; exit 1
}
$TaskSerial = "emulator-$Port"
$TaskDevices = @(& $TaskAdb devices)
if ($LASTEXITCODE -ne 0) { Write-Host 'Android device tools failed. Retry Flutter: list connected devices.'; exit 1 }
$TaskExisting = @($TaskDevices | Where-Object { $_ -match "^$TaskSerial\s" })
if ($TaskExisting.Count -gt 0) {
    $TaskExistingName = @(& $TaskAdb -s $TaskSerial emu avd name 2>&1)
    if ($TaskExistingName -notcontains $AvdName) {
        Write-Host "Port $Port belongs to another virtual phone. Close it or choose a different emulator port/profile."; exit 1
    }
    Write-Host "Waiting for the existing $AvdName virtual phone..."
} else {
    $TaskAcceleration = @(& $TaskEmulator -accel-check 2>&1)
    if ($LASTEXITCODE -ne 0) {
        Write-Host ($TaskAcceleration -join [Environment]::NewLine)
        Write-Host 'Enable Windows Hypervisor Platform in Windows Features, restart Windows, and retry. See DEBUGGING.md.'; exit 1
    }
    $TaskRuntime = Join-Path $TaskWorkspaceDir 'work\emulator-runtime'
    New-Item -ItemType Directory -Force -Path $TaskRuntime | Out-Null
    $TaskArguments = @('-avd', $AvdName, '-port', "$Port", '-gpu', 'auto', '-no-boot-anim', '-camera-back', 'none', '-camera-front', 'none')
    # This is the interactive virtual-phone window used to inspect and test the app.
    Start-Process -FilePath $TaskEmulator -ArgumentList $TaskArguments -WindowStyle Normal -RedirectStandardOutput (Join-Path $TaskRuntime 'stdout.log') -RedirectStandardError (Join-Path $TaskRuntime 'stderr.log') | Out-Null
    Write-Host "Starting $AvdName. First boot can take a few minutes..."
}
$TaskDeadline = (Get-Date).AddMinutes(4)
while ((Get-Date) -lt $TaskDeadline) {
    try { $TaskBoot = (& $TaskAdb -s $TaskSerial shell getprop sys.boot_completed 2>&1 | Out-String).Trim() }
    catch { $TaskBoot = '' }
    if ($TaskBoot -eq '1') {
        & $TaskAdb -s $TaskSerial shell input keyevent 82 | Out-Null
        Write-Host "Android emulator ready: $AvdName ($TaskSerial). Starting Flutter debugging."
        exit 0
    }
    Start-Sleep -Seconds 2
}
Write-Host 'The virtual phone did not finish booting within four minutes. Check its window and work/emulator-runtime logs, then retry.'
exit 1
