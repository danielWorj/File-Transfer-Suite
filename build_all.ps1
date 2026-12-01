# =============================================================================
#  FTS — compilation complète
#  1. Serveur Python  -> release\FTS\server\Fts.exe  (sans console)
#  2. App de bureau   -> release\FTS\fts_desktop.exe (Flutter Windows)
#  3. Installateur    -> release\FTS-Setup-1.0.0.exe (si Inno Setup est installé)
#  4. App Android     -> release\FTS-android.apk
#
#  Prérequis : Flutter, Visual Studio Build Tools (« Développement Desktop en C++ »),
#              Inno Setup 6 (facultatif, pour l'installateur).
#  Usage : powershell -ExecutionPolicy Bypass -File build_all.ps1
# =============================================================================
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
$release = Join-Path $root "release\FTS"

Write-Host "`n[1/4] Serveur (PyInstaller)..." -ForegroundColor Cyan
Push-Location (Join-Path $root "backend")
if (-not (Test-Path ".\env\Scripts\python.exe")) { python -m venv env }
& .\env\Scripts\pip.exe install -q -r requirements.txt pyinstaller
& .\env\Scripts\python.exe -m PyInstaller app.spec --clean --noconfirm --distpath (Join-Path $release "server") --workpath build
Pop-Location

Write-Host "`n[2/4] Application de bureau (Flutter Windows)..." -ForegroundColor Cyan
Push-Location (Join-Path $root "desktop")
flutter build windows --release
Copy-Item -Recurse -Force "build\windows\x64\runner\Release\*" $release
Pop-Location

Write-Host "`n[3/4] Installateur (Inno Setup)..." -ForegroundColor Cyan
$iscc = @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe", "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe") |
  Where-Object { Test-Path $_ } | Select-Object -First 1
if ($iscc) { & $iscc (Join-Path $root "installer\fts.iss") }
else { Write-Host "Inno Setup non installé : installateur ignoré (le dossier release\FTS reste utilisable tel quel)." -ForegroundColor Yellow }

Write-Host "`n[4/4] Application Android (APK)..." -ForegroundColor Cyan
Push-Location (Join-Path $root "fts")
flutter build apk --release
Copy-Item -Force "build\app\outputs\flutter-apk\app-release.apk" (Join-Path $root "release\FTS-android.apk")
Pop-Location

Write-Host "`nTerminé. Résultats dans $root\release" -ForegroundColor Green
