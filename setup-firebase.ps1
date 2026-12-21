# Connects Check&Tick to a Firebase project: database, rules, Flutter config.
param([string]$Project = 'lab5-aimanhasan')
$ErrorActionPreference = 'Continue'
$env:Path = "C:\Program Files\nodejs;$env:APPDATA\npm;$env:LOCALAPPDATA\Pub\Cache\bin;C:\flutter\flutter\bin;$env:Path"
Set-Location $PSScriptRoot

Write-Host "`n== Realtime Database instances ==" -ForegroundColor Cyan
$list = cmd /c "firebase database:instances:list --project $Project 2>nul" | Out-String
Write-Host $list
if ($list -notmatch 'default-rtdb') {
    Write-Host "Creating default database in asia-southeast1 (Singapore)..." -ForegroundColor Cyan
    firebase database:instances:create "$Project-default-rtdb" --location asia-southeast1 --project $Project
}

Write-Host "`n== Deploying security rules ==" -ForegroundColor Cyan
firebase deploy --only database --project $Project --non-interactive

Write-Host "`n== Connecting the Flutter app (flutterfire configure) ==" -ForegroundColor Cyan
Set-Location app
flutterfire configure --project $Project --platforms android,ios --android-package-name com.checktick.check_tick --ios-bundle-id com.checktick.checkTick --yes --overwrite-firebase-options

Write-Host "`nDONE" -ForegroundColor Green
