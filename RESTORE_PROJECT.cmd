@echo off
setlocal DisableDelayedExpansion
cd /d "%~dp0"
set "VIMO_PROJECT=%~1"
if not defined VIMO_PROJECT set /p "VIMO_PROJECT=Paste the existing Flutter project folder (contains pubspec.yaml): "
if not defined VIMO_PROJECT goto :missing
set "VIMO_PROJECT=%VIMO_PROJECT:"=%"
where py >nul 2>nul
if not errorlevel 1 (
  py -3 "%~dp0tools\project_update.py" restore "%VIMO_PROJECT%\."
) else (
  where python >nul 2>nul
  if errorlevel 1 goto :python_missing
  python "%~dp0tools\project_update.py" restore "%VIMO_PROJECT%\."
)
if errorlevel 1 goto :failed
echo.
echo Completed. Your native platform folders were preserved.
pause
exit /b 0
:missing
echo No project path was entered. Nothing changed.
pause
exit /b 1
:python_missing
echo Python 3.9 or newer is required. Install it, then run this script again.
pause
exit /b 1
:failed
echo.
echo The operation stopped. Read the message above. Do not copy unrelated native files.
pause
exit /b 1
