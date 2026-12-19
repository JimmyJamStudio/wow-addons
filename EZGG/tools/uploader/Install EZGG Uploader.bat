@echo off
rem Sets up the EZGG data uploader: asks for your upload code and adds a background task.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0EZGG-Uploader.ps1" -Setup
echo.
pause
