@echo off
setlocal
set "VIMO_VISUAL_PACKAGE=%~dp0"
set "VIMO_VISUAL_PROJECT=%~1"
if not defined VIMO_VISUAL_PROJECT set /p "VIMO_VISUAL_PROJECT=Flutter project folder (contains pubspec.yaml): "
if not defined VIMO_VISUAL_PROJECT (
  echo No project folder was provided.
  exit /b 1
)
set "VIMO_VISUAL_PROJECT=%VIMO_VISUAL_PROJECT:"=%"
py -3 --version >nul 2>&1
if errorlevel 1 goto vimo_python_fallback
py -3 "%VIMO_VISUAL_PACKAGE%tools\apply_visual_refresh.py" --project "%VIMO_VISUAL_PROJECT%\."
set "VIMO_VISUAL_RESULT=%ERRORLEVEL%"
goto vimo_done
:vimo_python_fallback
python --version >nul 2>&1
if errorlevel 1 (
  echo Python 3.10 or newer is required. Install Python and try again.
  exit /b 1
)
python "%VIMO_VISUAL_PACKAGE%tools\apply_visual_refresh.py" --project "%VIMO_VISUAL_PROJECT%\."
set "VIMO_VISUAL_RESULT=%ERRORLEVEL%"
:vimo_done
if not "%VIMO_VISUAL_RESULT%"=="0" echo Installation stopped. Read the error above; do not overwrite conflicting files.
if "%~1"=="" pause
exit /b %VIMO_VISUAL_RESULT%
