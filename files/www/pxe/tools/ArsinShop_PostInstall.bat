@echo off
chcp 65001 >nul
title ArsinShop Post-Install & Hardware Diagnostics Toolkit (ASUS RT-AC68U v4.5)
color 0B
set ROUTER_IP=192.168.50.1
for /f "tokens=3" %%G in ('route print 0.0.0.0 2^>nul ^| findstr /C:" 0.0.0.0 "') do set ROUTER_IP=%%G
set SMB_USER=WORKGROUP\arsin
set SMB_PASS=arsin123

:menu
cls
echo ========================================================================
echo    ArsinShop Repair Station - Post-Install & Diagnostics Toolkit v4.2
echo    Router Server: %ROUTER_IP% (Gigabit LAN SMB3 Authenticated)
echo ========================================================================
echo.
echo   [1] Map ALL Shop SSD Drives (S: Software, D: Drivers, T: Tools)
echo   [2] Open Software Archive   (\\%ROUTER_IP%\Software)
echo   [3] Open Drivers Archive    (\\%ROUTER_IP%\Drivers)
echo   [4] Open Repair Tools       (\\%ROUTER_IP%\Tools)
echo   [5] Run PC / Laptop Hardware Health, Disk SMART & Battery Report
echo   [6] Open ArsinHub, ArsinPXE & ArsinLocalShare Portals in Browser
echo   [7] Enable SMB3 Access + Check Router Gigabit Link Speed
echo   [8] Cleanup: Disconnect ALL Shop Network Drives (Customer Delivery!)
echo   [0] Exit
echo.
set /p CH="Select option [0-8]: "

if "%CH%"=="1" goto map_drives
if "%CH%"=="2" start "" "\\%ROUTER_IP%\Software" & goto menu
if "%CH%"=="3" start "" "\\%ROUTER_IP%\Drivers" & goto menu
if "%CH%"=="4" start "" "\\%ROUTER_IP%\Tools" & goto menu
if "%CH%"=="5" goto hw_diag
if "%CH%"=="6" start "" "http://%ROUTER_IP%:8888/" & start "" "http://%ROUTER_IP%:8095/" & start "" "http://%ROUTER_IP%:8080/" & goto menu
if "%CH%"=="7" goto net_check
if "%CH%"=="8" goto unmap_drives
if "%CH%"=="0" exit /b 0
goto menu

:map_drives
echo Mapping S:, D:, T: to \\%ROUTER_IP% (SMB3 authenticated for Win 10/11 24H2+)...
net use S: /delete /y >nul 2>&1
net use D: /delete /y >nul 2>&1
net use T: /delete /y >nul 2>&1
net use S: "\\%ROUTER_IP%\Software" %SMB_PASS% /user:%SMB_USER% /persistent:no
net use D: "\\%ROUTER_IP%\Drivers"  %SMB_PASS% /user:%SMB_USER% /persistent:no
net use T: "\\%ROUTER_IP%\Tools"    %SMB_PASS% /user:%SMB_USER% /persistent:no
echo.
echo Done! Drives S: (Software), D: (Drivers), T: (Tools) are ready in This PC.
pause
goto menu

:hw_diag
cls
echo Generating Full Hardware Health, Storage & Battery Report...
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

:net_check
cls
echo Checking Gigabit Link Speed & Latency to %ROUTER_IP%...
powershell -NoProfile -Command "Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object Name, InterfaceDescription, LinkSpeed | Format-Table -AutoSize"
ping -n 4 %ROUTER_IP%
pause
goto menu

:unmap_drives
net use S: /delete /y >nul 2>&1
net use D: /delete /y >nul 2>&1
net use T: /delete /y >nul 2>&1
net use Z: /delete /y >nul 2>&1
net use "\\%ROUTER_IP%\IPC$" /delete /y >nul 2>&1
echo All shop network drives disconnected cleanly! Ready for customer delivery.
pause
goto menu
