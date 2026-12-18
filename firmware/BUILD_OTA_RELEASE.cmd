@echo off
setlocal
cd /d "%~dp0"
where python >nul 2>nul || (echo Install Python 3.10 or newer first. & exit /b 1)
python -m pip install -r requirements-ota.txt
if errorlevel 1 exit /b 1
python build_firmware.py %*
if errorlevel 1 exit /b 1
echo OTA package is in the releases folder. Back up the owner key; never send it to users.
