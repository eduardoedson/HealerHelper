@echo off
rem Runs build-zip.ps1 without changing the PowerShell execution policy.
rem Any arguments are passed through, for example: build-zip.cmd -Source "C:\path\to\HealerHelper"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build-zip.ps1" %*
pause
