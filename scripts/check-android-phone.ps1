param()
$ErrorActionPreference = 'Stop'
$TaskProjectDir = Split-Path -Parent $PSScriptRoot
$TaskWorkspaceDir = Split-Path -Parent (Split-Path -Parent $TaskProjectDir)
$TaskAdb = Join-Path $TaskWorkspaceDir 'work\tooling\android-sdk\platform-tools\adb.exe'
if (!(Test-Path -LiteralPath $TaskAdb)) { $TaskAdb = (Get-Command adb -ErrorAction Stop).Source }
$TaskDevices = @(& $TaskAdb devices)
if ($LASTEXITCODE -ne 0) { Write-Host 'Android device tools failed. Run Flutter: list connected devices.'; exit 1 }
$TaskReadyPhones = @($TaskDevices | Where-Object { $_ -match '^\S+\s+device\s*$' -and $_ -notmatch '^emulator-' })
if ($TaskReadyPhones.Count -gt 0) { Write-Host 'Authorized USB Android phone detected. Starting Flutter debugging.'; exit 0 }
if ($TaskDevices | Where-Object { $_ -match '\sunauthorized\s*$' }) {
    Write-Host 'Unlock the phone and tap Allow on the USB debugging authorization prompt.'
} elseif ($TaskDevices | Where-Object { $_ -match '\soffline\s*$' }) {
    Write-Host 'The phone is offline. Reconnect the USB cable and authorize debugging again.'
} else {
    Write-Host 'No authorized Android phone detected. Connect a data-capable USB cable and enable USB debugging.'
}
exit 1
