@echo off
setlocal
cd /d "%~dp0"
echo ===============================================
echo   CHUPA ^| Full Java Backend + Browser Frontend
 echo ===============================================
echo.
echo This launch requires a Java Development Kit (21 or newer).
echo Gradle will download dependencies on the first run.
echo.
call gradlew.bat runWeb
if errorlevel 1 (
  echo.
  echo CHUPA did not start. Check the error above.
  pause
)
