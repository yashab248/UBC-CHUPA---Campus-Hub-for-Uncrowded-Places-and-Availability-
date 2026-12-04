@echo off
setlocal
cd /d "%~dp0"
title Build CHUPA for Windows

echo.
echo  ================================================================
echo    CHUPA - building the standalone Windows app
echo    The first run downloads Gradle and libraries (internet needed)
echo    and takes a few minutes. Later runs are much faster.
echo  ================================================================
echo.

where java >nul 2>nul
if errorlevel 1 goto nojava

call gradlew.bat --no-daemon zipApp
if errorlevel 1 goto failed

rem Optional extra: a real Setup installer. Only attempted if WiX Toolset 3.x is installed.
set "HAVEWIX="
where candle.exe >nul 2>nul && set "HAVEWIX=1"
if defined HAVEWIX (
    echo.
    echo  WiX found - also building the Setup installer...
    call gradlew.bat --no-daemon packageInstaller
    if errorlevel 1 echo  [!] The Setup installer could not be built. The portable app above is fine.
)

echo.
echo  ================================================================
echo    DONE
echo.
echo    Run it now:        build\jpackage\app\CHUPA\CHUPA.exe
echo    Share with others: build\distributions\CHUPA-portable.zip
if exist "build\jpackage\installer\*.exe" echo    Setup installer:   build\jpackage\installer\
echo.
echo    Windows may warn "Windows protected your PC" because the app is
echo    not code-signed: click More info, then Run anyway.
echo  ================================================================
echo.
start "" explorer "%~dp0build\jpackage\app\CHUPA"
pause
exit /b 0

:nojava
echo  [!] Java was not found on this computer.
echo      Install a JDK, version 21 recommended, from https://adoptium.net
echo      then double-click this file again.
echo      This is only needed to BUILD the app, not to run it.
pause
exit /b 1

:failed
echo.
echo  [!] The build failed. Scroll up to read the error.
echo      Common fixes: use a full JDK 17 or newer, not a JRE, and check your internet connection.
pause
exit /b 1
