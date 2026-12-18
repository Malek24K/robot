@echo off
setlocal
cd /d "%~dp0"
where flutter >nul 2>nul || (echo Flutter is not on PATH. Install Flutter and Android SDK first. & exit /b 1)
call dart tool\setup.dart
if errorlevel 1 goto failed
call dart tool\check_android.dart
if errorlevel 1 goto failed
call flutter clean
if errorlevel 1 goto failed
call flutter pub get
if errorlevel 1 goto failed
call flutter analyze --no-fatal-infos
if errorlevel 1 goto failed
call dart tool\test_android_bridge.dart
if errorlevel 1 goto failed
call dart tool\test_branding.dart
if errorlevel 1 goto failed
call flutter test
if errorlevel 1 goto failed
if defined VIMO_UPDATE_FEED_URL (
  echo Building with online feed: %VIMO_UPDATE_FEED_URL%
  call flutter build apk --debug --dart-define=VIMO_UPDATE_FEED_URL=%VIMO_UPDATE_FEED_URL%
) else (
  echo No update feed configured. Manual OTA still works.
  call flutter build apk --debug
)
if errorlevel 1 goto failed
echo APK: %CD%\build\app\outputs\flutter-apk\app-debug.apk
exit /b 0
:failed
echo Build stopped. Keep the first error above; do not install an old APK.
exit /b 1
