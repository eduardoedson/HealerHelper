@echo off
rem Regenerates the CurseForge description and changelog in the dist folder.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build-description.ps1" %*
pause
