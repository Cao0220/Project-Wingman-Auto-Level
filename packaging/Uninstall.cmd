@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Manage.ps1" -Action Uninstall %*
set "result=%errorlevel%"
if not "%result%"=="0" pause
exit /b %result%
