@echo off
title Forever Planner Installer
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"
if errorlevel 1 (
    echo.
    echo Something went wrong during installation. See the message above.
    pause
)
