@echo off
chcp 65001 >nul
title ArsinArcade PS1 (.cue/.bin) to .CHD Converter (MAME chdman)
color 0B
cd /d "%~dp0"

if not exist "chdman.exe" (
    echo [!] chdman.exe not found next to this script!
    pause
    exit /b 1
)

echo =======================================================================
echo   ArsinArcade PS1 (.cue/.bin) to .CHD Lossless Converter
echo   Converts all .cue files in Roms\psx (or dropped .cue file) to .chd
echo =======================================================================
echo.

if not "%~1"=="" (
    echo Converting dropped file: %~nx1
    "%~dp0chdman.exe" createcd -i "%~1" -o "%~dpn1.chd"
    echo.
    echo Done! Output: %~dpn1.chd
    pause
    exit /b 0
)

set "PSX_DIR=%~dp0..\..\Roms\psx"
if not exist "%PSX_DIR%" set "PSX_DIR=%~dp0"

echo Scanning for .cue files in: %PSX_DIR%
set FOUND=0
for %%F in ("%PSX_DIR%\*.cue") do (
    set FOUND=1
    if exist "%%~dpnF.chd" (
        echo [SKIP] Already converted: %%~nxF
    ) else (
        echo [CONVERT] %%~nxF  --^>  %%~nF.chd
        "%~dp0chdman.exe" createcd -i "%%~fF" -o "%%~dpnF.chd"
    )
)

if "%FOUND%"=="0" (
    echo No .cue files found in %PSX_DIR%.
    echo Tip: Drag and drop any .cue file directly onto this .bat file!
)
echo.
echo All conversions complete!
pause
