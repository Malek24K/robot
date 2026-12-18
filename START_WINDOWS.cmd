@echo off
setlocal
cd /d "%~dp0"
call dart tool\setup.dart
if errorlevel 1 exit /b 1
call dart tool\check_android.dart
if errorlevel 1 exit /b 1
call flutter clean
if errorlevel 1 exit /b 1
call flutter pub get
if errorlevel 1 exit /b 1
call flutter run %*
