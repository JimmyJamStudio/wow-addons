@echo off
title EZGG Installer
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0install.ps1"
if errorlevel 1 (
    echo.
    echo Something went wrong during installation. See the message above.
    pause
)
