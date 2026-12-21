# Builds the debug APK and installs it on the phone over wireless ADB.
# The project path is too long for Windows, so it is built through drive X:,
# and Gradle's cache must be on X: too (Gradle breaks when they differ).
param([string]$Device = '192.168.137.131:39415')
$ErrorActionPreference = 'Continue'
$root = $PSScriptRoot
if (-not (Test-Path 'X:\app')) { subst X: $root }
$env:GRADLE_USER_HOME = 'X:\.gradle'
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"

# One-time: move the shared cache here instead of downloading it again.
if (-not (Test-Path 'X:\.gradle') -and (Test-Path "$env:USERPROFILE\.gradle\caches")) {
    & 'X:\app\android\gradlew.bat' -p X:\app\android --stop | Out-Null
    New-Item -ItemType Directory 'X:\.gradle' | Out-Null
    Move-Item "$env:USERPROFILE\.gradle\caches" 'X:\.gradle\caches'
    Remove-Item -Recurse -Force 'X:\.gradle\caches\9.3.1\transforms' -ErrorAction SilentlyContinue
}

Set-Location X:\app
flutter build apk --debug --target-platform android-arm64
if ($LASTEXITCODE -ne 0) { Write-Host 'BUILD FAILED' -ForegroundColor Red; exit 1 }
& $adb connect $Device
& $adb -s $Device install -r build\app\outputs\flutter-apk\app-debug.apk
if ($LASTEXITCODE -ne 0) { Write-Host "INSTALL FAILED: phone $Device not reachable. Check the IP:port under Wireless debugging." -ForegroundColor Red; exit 1 }
& $adb -s $Device shell monkey -p com.checktick.check_tick -c android.intent.category.LAUNCHER 1 | Out-Null
Write-Host 'INSTALLED AND LAUNCHED' -ForegroundColor Green
