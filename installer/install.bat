@echo off
rem JMSC200A Linux installer - starts install.ps1 (Windows PowerShell)
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" %*
echo.
pause
