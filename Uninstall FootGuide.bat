@echo off
rem Double-click to uninstall FootGuide. Runs uninstall.ps1, which finds ITGmania by itself.
title Uninstall FootGuide
if not exist "%~dp0tools\theme-patch.ps1" (
    echo Please extract the whole ZIP first, then run this file from the extracted folder.
    echo.
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall.ps1" %*
set "result=%errorlevel%"
echo.
pause
exit /b %result%
