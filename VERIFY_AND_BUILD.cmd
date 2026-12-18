@echo off
setlocal DisableDelayedExpansion
set "CI=true"
set "FLUTTER_SUPPRESS_ANALYTICS=true"
set "DASH__SUPPRESS_ANALYTICS=true"
cd /d "%~dp0"
if not exist pubspec.yaml goto :wrong_folder
set "VIMO_TEST_DIR=test\vimo_wifi_fix"
if not exist "%VIMO_TEST_DIR%\" set "VIMO_TEST_DIR=test"
if not exist "%VIMO_TEST_DIR%\" goto :wrong_folder
where flutter >nul 2>nul
if errorlevel 1 goto :no_flutter
call flutter pub get
if errorlevel 1 goto :failed
call flutter analyze --no-pub --no-fatal-infos lib "%VIMO_TEST_DIR%"
if errorlevel 1 goto :failed
if exist "%VIMO_TEST_DIR%" (
  call flutter test --no-pub "%VIMO_TEST_DIR%"
  if errorlevel 1 goto :failed
)
if not exist "android\app\src\main\AndroidManifest.xml" goto :no_android
call dart tool/install_wifi_bridge.dart
if errorlevel 1 goto :failed
if defined VIMO_UPDATE_FEED_URL (
  call flutter build apk --debug --dart-define=VIMO_UPDATE_FEED_URL="%VIMO_UPDATE_FEED_URL%" %*
) else (
  call flutter build apk --debug %*
)
if errorlevel 1 goto :failed
echo.
echo APK ready: build\app\outputs\flutter-apk\app-debug.apk
echo Debug build only. Use your existing release signing/build process for distribution.
pause
exit /b 0
:wrong_folder
echo Open this script from the existing Flutter project root, after applying the Wi-Fi + feature architecture update.
pause
exit /b 1
:no_flutter
echo Flutter 3.35 or newer must be installed and available on PATH.
pause
exit /b 1
:no_android
echo Analysis completed. The existing Android platform folder is missing.
echo Keep the native project supplied with VIMO. Do not regenerate it: it contains Wi-Fi provisioning bridges.
pause
exit /b 1
:failed
echo.
echo Verification or build failed. Read the first error above; no later build step was run.
pause
exit /b 1
