@echo off
setlocal DisableDelayedExpansion
set "VIMO_SHOP_PROJECT=%~1"
if not defined VIMO_SHOP_PROJECT set /p "VIMO_SHOP_PROJECT=Paste your existing Flutter project folder (contains pubspec.yaml): "
if not defined VIMO_SHOP_PROJECT goto :missing
set "VIMO_SHOP_PROJECT=%VIMO_SHOP_PROJECT:"=%"
where py >nul 2>nul
if not errorlevel 1 (
  py -3 "%~dp0tools\apply_shop_fix.py" --project "%VIMO_SHOP_PROJECT%" --restore
) else (
  where python >nul 2>nul
  if errorlevel 1 goto :python_missing
  python "%~dp0tools\apply_shop_fix.py" --project "%VIMO_SHOP_PROJECT%" --restore
)
if errorlevel 1 goto :failed
echo.
echo Previous shop and pubspec restored. Run flutter pub get before rebuilding.
pause
exit /b 0
:missing
echo No project path supplied. Nothing changed.
pause
exit /b 1
:python_missing
echo Python 3.9 or later is required. Nothing changed.
pause
exit /b 1
:failed
echo Repair stopped. Read the first error above; do not copy files over the old folder.
pause
exit /b 1
