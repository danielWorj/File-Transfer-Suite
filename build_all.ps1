# =============================================================================
#  SenIci — compilation complète (en local)
#  1. App Android     -> release\SenIci.apk
#  2. Serveur Python  -> release\SenIci\server\SenIciServer.exe (sans console)
#                        + release\SenIci\server\mobile\SenIci.apk
#  3. App de bureau   -> release\SenIci\SenIci.exe (Flutter Windows)
#  4. Installateur    -> release\SenIci-Setup-1.0.0.exe (si Inno Setup est installé)
#
#  Prérequis : Flutter, Visual Studio Build Tools (« Développement Desktop en C++ »),
#              Inno Setup 6 (facultatif). Sinon : GitHub Actions (.github/workflows/build.yml).
#  Usage : powershell -ExecutionPolicy Bypass -File build_all.ps1
# =============================================================================
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
$release = Join-Path $root "release\SenIci"

Write-Host "`n[1/4] Application Android (APK)..." -ForegroundColor Cyan
Push-Location (Join-Path $root "fts")
flutter build apk --release
New-Item -ItemType Directory -Force (Join-Path $root "release") | Out-Null
Copy-Item -Force "build\app\outputs\flutter-apk\app-release.apk" (Join-Path $root "release\SenIci.apk")
Pop-Location

Write-Host "`n[2/4] Serveur (PyInstaller)..." -ForegroundColor Cyan
Push-Location (Join-Path $root "backend")
if (-not (Test-Path ".\env\Scripts\python.exe")) { python -m venv env }
& .\env\Scripts\pip.exe install -q -r requirements.txt pyinstaller
& .\env\Scripts\python.exe -m PyInstaller app.spec --clean --noconfirm --distpath (Join-Path $release "server") --workpath build
Pop-Location
New-Item -ItemType Directory -Force (Join-Path $release "server\mobile") | Out-Null
Copy-Item -Force (Join-Path $root "release\SenIci.apk") (Join-Path $release "server\mobile\SenIci.apk")

Write-Host "`n[3/4] Application de bureau (Flutter Windows)..." -ForegroundColor Cyan
Push-Location (Join-Path $root "desktop")
flutter build windows --release
Copy-Item -Recurse -Force "build\windows\x64\runner\Release\*" $release
Pop-Location

Write-Host "`n[4/4] Installateur (Inno Setup)..." -ForegroundColor Cyan
$iscc = @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe", "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe") |
  Where-Object { Test-Path $_ } | Select-Object -First 1
if ($iscc) { & $iscc (Join-Path $root "installer\fts.iss") }
else { Write-Host "Inno Setup non installé : installateur ignoré (le dossier release\SenIci reste utilisable tel quel)." -ForegroundColor Yellow }

Write-Host "`nTerminé. Résultats dans $root\release" -ForegroundColor Green
