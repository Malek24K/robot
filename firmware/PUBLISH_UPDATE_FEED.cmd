@echo off
setlocal
cd /d "%~dp0"
where python >nul 2>nul || (echo Python is required. & exit /b 1)
python publish_update_feed.py %*
exit /b %errorlevel%
