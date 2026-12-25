@echo off
title ArsinUSB Creator v4.2 - RT-AC68U CuRom USB/SSD Setup Wizard
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0ArsinUSB_Creator.ps1"
if errorlevel 1 (
    echo.
    echo [!] Error launching GUI. Press any key to exit...
    pause >nul
)
