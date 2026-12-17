@echo off
title GPSChanger - Weekly refresh
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\2-install.ps1" -Refresh
echo.
pause
