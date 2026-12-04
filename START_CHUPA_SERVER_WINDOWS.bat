@echo off
cd /d "%~dp0"
call gradlew.bat runServer
if errorlevel 1 pause
