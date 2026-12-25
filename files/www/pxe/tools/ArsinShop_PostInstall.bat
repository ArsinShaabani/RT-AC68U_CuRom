@echo off
chcp 65001 >nul
title ArsinShop Post-Install & Hardware Diagnostics Toolkit (ASUS RT-AC68U)
color 0B
set ROUTER_IP=192.168.1.1

:menu
cls
echo ========================================================================
echo    ArsinShop Repair Station — Post-Install & Diagnostics Toolkit
echo    Router Server: %ROUTER_IP% (Gigabit LAN SMB3)
echo ========================================================================
echo.
echo   [1] Map Shop SSD Drives (S: Software, D: Drivers, T: Tools)
echo   [2] Open Software Archive   (\\%ROUTER_IP%\Software)
echo   [3] Open Drivers Archive    (\\%ROUTER_IP%\Drivers)
echo   [4] Open Repair Tools       (\\%ROUTER_IP%\Tools)
echo   [5] Run PC / Laptop Hardware Health & Battery Wear Report
echo   [6] Open ArsinShop & ArsinLocalShare Web Portals in Browser
echo   [7] Cleanup: Disconnect Shop Network Drives (Before Customer Delivery)
echo   [0] Exit
echo.
set /p CH="Select option [0-7]: "

if "%CH%"=="1" goto map_drives
if "%CH%"=="2" start "" "\\%ROUTER_IP%\Software" & goto menu
if "%CH%"=="3" start "" "\\%ROUTER_IP%\Drivers" & goto menu
if "%CH%"=="4" start "" "\\%ROUTER_IP%\Tools" & goto menu
if "%CH%"=="5" goto hw_diag
if "%CH%"=="6" start "" "http://%ROUTER_IP%:8095/" & start "" "http://%ROUTER_IP%:8080/" & goto menu
if "%CH%"=="7" goto unmap_drives
if "%CH%"=="0" exit /b 0
goto menu

:map_drives
echo Mapping S:, D:, T: to \\%ROUTER_IP%...
net use S: /delete /y >nul 2>&1
net use D: /delete /y >nul 2>&1
net use T: /delete /y >nul 2>&1
net use S: "\\%ROUTER_IP%\Software" /persistent:no
net use D: "\\%ROUTER_IP%\Drivers"  /persistent:no
net use T: "\\%ROUTER_IP%\Tools"    /persistent:no
echo Done! Drives S: (Software), D: (Drivers), T: (Tools) are ready.
pause
goto menu

:hw_diag
cls
echo Generating Hardware Health & Missing Drivers Report...
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$cs=Get-CimInstance Win32_ComputerSystem; $cpu=Get-CimInstance Win32_Processor; $os=Get-CimInstance Win32_OperatingSystem; $gpu=Get-CimInstance Win32_VideoController; $bios=Get-CimInstance Win32_BIOS;" ^
  "Write-Host '=== SYSTEM SUMMARY ===' -ForegroundColor Cyan;" ^
  "Write-Host ('Model   : ' + $cs.Manufacturer + ' ' + $cs.Model);" ^
  "Write-Host ('Serial  : ' + $bios.SerialNumber);" ^
  "Write-Host ('CPU     : ' + ($cpu.Name -join ', '));" ^
  "Write-Host ('RAM     : ' + [math]::Round($cs.TotalPhysicalMemory/1GB,2) + ' GB');" ^
  "Write-Host ('GPU     : ' + ($gpu.Name -join ', '));" ^
  "Write-Host ('OS      : ' + $os.Caption + ' (' + $os.Version + ')');" ^
  "Write-Host ''; Write-Host '=== STORAGE DISKS ===' -ForegroundColor Cyan;" ^
  "Get-PhysicalDisk | Select-Object FriendlyName, MediaType, HealthStatus, @{N='SizeGB';E={[math]::Round($_.Size/1GB,1)}} | Format-Table -AutoSize;" ^
  "Write-Host '=== MISSING / PROBLEM DRIVERS ===' -ForegroundColor Yellow;" ^
  "$bad = Get-CimInstance Win32_PnPEntity | Where-Object { $_.ConfigManagerErrorCode -ne 0 };" ^
  "if ($bad) { $bad | Select-Object Name, ConfigManagerErrorCode | Format-Table -AutoSize } else { Write-Host 'All Device Manager drivers OK!' -ForegroundColor Green };" ^
  "Write-Host '=== LAPTOP BATTERY ===' -ForegroundColor Cyan;" ^
  "$bat = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue;" ^
  "if ($bat) { $bat | Select-Object Name, EstimatedChargeRemaining, Status | Format-Table -AutoSize; powercfg /batteryreport /output \"$env:USERPROFILE\Desktop\Battery_Report.html\" | Out-Null; Write-Host 'Saved full battery wear report to Desktop\Battery_Report.html' -ForegroundColor Green } else { Write-Host 'No battery detected (Desktop PC)' }"
pause
goto menu

:unmap_drives
net use S: /delete /y >nul 2>&1
net use D: /delete /y >nul 2>&1
net use T: /delete /y >nul 2>&1
net use Z: /delete /y >nul 2>&1
echo All shop network drives disconnected cleanly! Ready for customer delivery.
pause
goto menu
