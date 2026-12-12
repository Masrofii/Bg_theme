@echo off
setlocal EnableExtensions
chcp 65001 >nul
title Teshii Setup
mode con: cols=100 lines=42 >nul 2>nul
cd /d "%~dp0"

if not exist "%~dp0Setup.ps1" (
    echo.
    echo   Setup.ps1 is missing. Extract the whole Teshii folder and try again.
    echo.
    pause
    exit /b 1
)

set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS%" (
    where powershell >nul 2>nul
    if errorlevel 1 (
        echo.
        echo   Windows PowerShell was not found on this PC.
        echo.
        pause
        exit /b 1
    )
    set "PS=powershell.exe"
)

"%PS%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Setup.ps1" %*
set "RC=%ERRORLEVEL%"

if not "%RC%"=="0" (
    echo.
    echo   Setup stopped with code %RC%.
    echo.
    pause
)

exit /b %RC%
