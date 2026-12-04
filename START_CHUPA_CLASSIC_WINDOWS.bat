@echo off
cd /d "%~dp0"
call gradlew.bat runClassicDesktop
if errorlevel 1 pause
