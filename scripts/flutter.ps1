param()
$TaskFlutterArguments = @($args)
$ErrorActionPreference = 'Stop'
$TaskProjectDir = Split-Path -Parent $PSScriptRoot
$TaskWorkspaceDir = Split-Path -Parent (Split-Path -Parent $TaskProjectDir)
$TaskToolingDir = Join-Path $TaskWorkspaceDir 'work\tooling'
$TaskFlutter = Join-Path $TaskToolingDir 'flutter-source\flutter-stable\bin\flutter.bat'
if (Test-Path -LiteralPath $TaskFlutter) {
    $env:PUB_CACHE = Join-Path $TaskToolingDir 'pub-cache'
    $env:GRADLE_USER_HOME = Join-Path $TaskToolingDir 'gradle-home'
    $env:ANDROID_HOME = Join-Path $TaskToolingDir 'android-sdk'
    $env:ANDROID_AVD_HOME = Join-Path $TaskWorkspaceDir 'work\android-avd'
    $env:ANDROID_EMULATOR_HOME = Join-Path $TaskWorkspaceDir 'work\android-emulator-config'
    $TaskJdk = Get-ChildItem -LiteralPath (Join-Path $TaskToolingDir 'jdk17') -Directory | Select-Object -First 1
    $env:JAVA_HOME = $TaskJdk.FullName
} else {
    $TaskFlutter = (Get-Command flutter -ErrorAction Stop).Source
}
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
if (!$TaskFlutterArguments) { $TaskFlutterArguments = @('doctor', '-v') }
Push-Location -LiteralPath $TaskProjectDir
try {
    & $TaskFlutter @TaskFlutterArguments
    $TaskExitCode = $LASTEXITCODE
} finally { Pop-Location }
exit $TaskExitCode
