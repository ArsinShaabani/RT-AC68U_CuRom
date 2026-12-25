#!/bin/sh
# Dynamic WinPE launcher injector for wimboot (generates winpeshl.ini, ArsinInstall.bat & ArsinBypass.xml)
# - Runs local RAM X:\sources\setup.exe /installfrom:... over Gigabit SMB3 (zero 0x80004005 / lock bugs!)
# - Preserves the ISO's own ei.cfg, pid.txt, $OEM$, and autounattend.xml automatically!
# - Injects Win11 TPM/SecureBoot/RAM/CPU/Storage bypass + skips License/EULA/Microsoft Account/BitLocker/Privacy!
# - Pre-maps D: (Drivers), S: (Software), T: (Tools) so Load Driver & Post-Install work seamlessly!

echo "Content-Type: text/plain; charset=utf-8"
echo "Cache-Control: no-store"
echo ""

. /usr/lib/arsin-common.sh
LAN_IP="$(get_lan_ip)"

WIN_BYPASS="1"
[ -f /etc/arsin-pxe.conf ] && . /etc/arsin-pxe.conf 2>/dev/null || true

TYPE="ini"
SHARE="PXE"
SUB=""
OLDIFS="$IFS"
IFS='&'
for kv in $QUERY_STRING; do
	case "$kv" in
		type=*)  TYPE="${kv#type=}" ;;
		share=*) SHARE="${kv#share=}" ;;
		sub=*)   SUB="${kv#sub=}" ;;
		win=*)   SUB="windows/${kv#win=}" ;;
	esac
done
IFS="$OLDIFS"

# URL decode & convert forward slashes to Windows backslashes
SUB=$(printf '%s' "$SUB" | sed 's/%20/ /g; s/%28/(/g; s/%29/)/g; s/%2B/+/g; s/%26/\&/g; s|/|\\|g')

if [ "$TYPE" = "ini" ]; then
	printf '[LaunchApps]\r\n'
	printf '%%SYSTEMDRIVE%%\\Windows\\System32\\wpeinit.exe\r\n'
	printf '%%SYSTEMDRIVE%%\\Windows\\System32\\cmd.exe /k ArsinInstall.bat\r\n'
	exit 0
fi

if [ "$TYPE" = "xml" ]; then
	awk '{printf "%s\r\n", $0}' <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<unattend xmlns="urn:schemas-microsoft-com:unattend">
  <settings pass="windowsPE">
    <component name="Microsoft-Windows-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
      <UserData>
        <AcceptEula>true</AcceptEula>
      </UserData>
      <ComplianceCheck>
        <DisplayReport>Never</DisplayReport>
      </ComplianceCheck>
    </component>
  </settings>
  <settings pass="specialize">
    <component name="Microsoft-Windows-Deployment" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
      <RunSynchronous>
        <RunSynchronousCommand wcm:action="add">
          <Order>1</Order>
          <Path>reg add HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE /v BypassNRO /t REG_DWORD /d 1 /f</Path>
        </RunSynchronousCommand>
        <RunSynchronousCommand wcm:action="add">
          <Order>2</Order>
          <Path>reg add HKLM\SYSTEM\CurrentControlSet\Control\BitLocker /v PreventDeviceEncryption /t REG_DWORD /d 1 /f</Path>
        </RunSynchronousCommand>
      </RunSynchronous>
    </component>
  </settings>
  <settings pass="oobeSystem">
    <component name="Microsoft-Windows-Shell-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
      <OOBE>
        <HideEULAPage>true</HideEULAPage>
        <HideOEMRegistrationScreen>true</HideOEMRegistrationScreen>
        <HideOnlineAccountScreens>true</HideOnlineAccountScreens>
        <HideWirelessSetupInOOBE>true</HideWirelessSetupInOOBE>
        <ProtectYourPC>3</ProtectYourPC>
      </OOBE>
    </component>
  </settings>
</unattend>
EOF
	exit 0
fi

printf '@echo off\r\n'
printf 'title ArsinPXE v4.3 Turbo Installer - %s\r\n' "$SUB"
printf 'color 0B\r\n'
printf 'echo ===========================================================================\r\n'
printf 'echo   ArsinPXE v4.3 Repair Shop - Gigabit Turbo Windows Installer\r\n'
printf 'echo   Image : \\\\%s\\%s\\%s\r\n' "$LAN_IP" "$SHARE" "$SUB"
printf 'echo ===========================================================================\r\n'
printf 'echo.\r\n'
printf 'echo [1/5] Initializing WinPE Network and SMB3 Client...\r\n'
printf 'wpeutil waitfornetwork >nul 2>&1\r\n'
printf 'wpeutil disablefirewall >nul 2>&1\r\n'
printf 'reg add HKLM\\SYSTEM\\CurrentControlSet\\Services\\LanmanWorkstation\\Parameters /v AllowInsecureGuestAuth /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
printf 'reg add HKLM\\SYSTEM\\CurrentControlSet\\Services\\LanmanWorkstation\\Parameters /v RequireSecuritySignature /t REG_DWORD /d 0 /f >nul 2>&1\r\n'
printf 'net start lanmanworkstation >nul 2>&1\r\n'
printf 'ping -n 2 %s >nul\r\n' "$LAN_IP"
printf 'echo [2/5] Mounting \\\\%s\\%s as Z: (SMB3 Authenticated)...\r\n' "$LAN_IP" "$SHARE"
printf 'set RETRY=0\r\n'
printf ':mount_loop\r\n'
printf 'net use * /delete /y >nul 2>&1\r\n'
printf 'net use Z: \\\\%s\\%s arsin123 /user:WORKGROUP\\arsin >nul 2>&1\r\n' "$LAN_IP" "$SHARE"
printf 'if not exist "Z:\\" net use Z: \\\\%s\\%s arsin123 /user:%s\\arsin >nul 2>&1\r\n' "$LAN_IP" "$SHARE" "$LAN_IP"
printf 'if not exist "Z:\\" net use Z: \\\\%s\\%s "" /user:guest >nul 2>&1\r\n' "$LAN_IP" "$SHARE"
printf 'if not exist "Z:\\" net use Z: \\\\%s\\%s >nul 2>&1\r\n' "$LAN_IP" "$SHARE"
printf 'if exist "Z:\\%s\\sources\\install.wim" goto map_shop\r\n' "$SUB"
printf 'if exist "Z:\\%s\\sources\\install.esd" goto map_shop\r\n' "$SUB"
printf 'if exist "Z:\\%s\\sources\\install.swm" goto map_shop\r\n' "$SUB"
printf 'if exist "Z:\\%s\\sources\\setup.exe" goto map_shop\r\n' "$SUB"
printf 'if exist "Z:\\%s\\setup.exe" goto map_shop\r\n' "$SUB"
printf 'set /a RETRY+=1\r\n'
printf 'if %%RETRY%% GEQ 8 goto mount_fail\r\n'
printf 'echo   Waiting for Gigabit LAN / SMB3 (attempt %%RETRY%%/8)...\r\n'
printf 'ping -n 3 127.0.0.1 >nul\r\n'
printf 'goto mount_loop\r\n'
printf ':map_shop\r\n'
printf 'echo [3/5] Pre-mapping Shop Drives (D: Drivers, S: Software, T: Tools)...\r\n'
printf 'net use D: \\\\%s\\Drivers  arsin123 /user:WORKGROUP\\arsin >nul 2>&1\r\n' "$LAN_IP"
printf 'net use S: \\\\%s\\Software arsin123 /user:WORKGROUP\\arsin >nul 2>&1\r\n' "$LAN_IP"
printf 'net use T: \\\\%s\\Tools    arsin123 /user:WORKGROUP\\arsin >nul 2>&1\r\n' "$LAN_IP"
printf 'echo [4/5] Applying Hardware Bypass (TPM/SecureBoot/RAM/CPU) + ISO Config...\r\n'
if [ "$WIN_BYPASS" = "1" ]; then
	printf 'reg add HKLM\\SYSTEM\\Setup\\LabConfig /v BypassTPMCheck /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
	printf 'reg add HKLM\\SYSTEM\\Setup\\LabConfig /v BypassSecureBootCheck /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
	printf 'reg add HKLM\\SYSTEM\\Setup\\LabConfig /v BypassRAMCheck /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
	printf 'reg add HKLM\\SYSTEM\\Setup\\LabConfig /v BypassCPUCheck /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
	printf 'reg add HKLM\\SYSTEM\\Setup\\LabConfig /v BypassStorageCheck /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
	printf 'reg add HKLM\\SYSTEM\\Setup\\LabConfig /v BypassDiskCheck /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
	printf 'reg add HKLM\\SYSTEM\\Setup\\MoSetup /v AllowUpgradesWithUnsupportedTPMOrCPU /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
fi
printf 'attrib -r "X:\\sources\\ei.cfg" >nul 2>&1\r\n'
printf 'if exist "Z:\\%s\\sources\\ei.cfg" (\r\n' "$SUB"
printf '    copy /y "Z:\\%s\\sources\\ei.cfg" "X:\\sources\\ei.cfg" >nul 2>&1\r\n' "$SUB"
printf '    echo       [+] Loaded ISO custom ei.cfg - Product Key skipped\r\n'
printf ') else (\r\n'
printf '    echo [EditionID]> "X:\\sources\\ei.cfg"\r\n'
printf '    echo.>> "X:\\sources\\ei.cfg"\r\n'
printf '    echo [Channel]>> "X:\\sources\\ei.cfg"\r\n'
printf '    echo Retail>> "X:\\sources\\ei.cfg"\r\n'
printf '    echo [VL]>> "X:\\sources\\ei.cfg"\r\n'
printf '    echo 0>> "X:\\sources\\ei.cfg"\r\n'
printf '    echo       [+] Generated fallback ei.cfg - Product Key skipped\r\n'
printf ')\r\n'
printf 'if exist "Z:\\%s\\sources\\pid.txt" copy /y "Z:\\%s\\sources\\pid.txt" "X:\\sources\\pid.txt" >nul 2>&1\r\n' "$SUB" "$SUB"
printf 'set SETUP_ARGS=\r\n'
printf 'if exist "Z:\\%s\\sources\\$OEM$" (\r\n' "$SUB"
printf '    set SETUP_ARGS=%%SETUP_ARGS%% /m:"Z:\\%s\\sources\\$OEM$"\r\n' "$SUB"
printf '    echo       [+] Detected ISO $OEM$ customization folder\r\n'
printf ')\r\n'
printf 'set UNATTEND_FILE=\r\n'
printf 'if exist "Z:\\%s\\autounattend.xml" set UNATTEND_FILE=Z:\\%s\\autounattend.xml\r\n' "$SUB" "$SUB"
printf 'if not defined UNATTEND_FILE if exist "Z:\\%s\\unattend.xml" set UNATTEND_FILE=Z:\\%s\\unattend.xml\r\n' "$SUB" "$SUB"
printf 'if not defined UNATTEND_FILE if exist "Z:\\%s\\sources\\autounattend.xml" set UNATTEND_FILE=Z:\\%s\\sources\\autounattend.xml\r\n' "$SUB" "$SUB"
if [ "$WIN_BYPASS" = "1" ]; then
	printf 'if not defined UNATTEND_FILE if exist "X:\\Windows\\System32\\ArsinBypass.xml" set UNATTEND_FILE=X:\\Windows\\System32\\ArsinBypass.xml\r\n'
fi
printf 'if defined UNATTEND_FILE (\r\n'
printf '    set SETUP_ARGS=%%SETUP_ARGS%% /unattend:"%%UNATTEND_FILE%%"\r\n'
printf '    echo       [+] Applying Auto-Bypass Answer File: %%UNATTEND_FILE%%\r\n'
printf ')\r\n'
printf 'echo       TIP: Need NVMe/VMD storage driver in Setup? Browse D:\\ !\r\n'
printf 'echo [5/5] Launching Turbo Windows Setup GUI...\r\n'
printf 'set IMG_FILE=\r\n'
printf 'if exist "Z:\\%s\\sources\\install.wim" set IMG_FILE=Z:\\%s\\sources\\install.wim\r\n' "$SUB" "$SUB"
printf 'if not defined IMG_FILE if exist "Z:\\%s\\sources\\install.esd" set IMG_FILE=Z:\\%s\\sources\\install.esd\r\n' "$SUB" "$SUB"
printf 'if not defined IMG_FILE if exist "Z:\\%s\\sources\\install.swm" set IMG_FILE=Z:\\%s\\sources\\install.swm\r\n' "$SUB" "$SUB"
printf 'if exist "X:\\sources\\setup.exe" if defined IMG_FILE (\r\n'
printf '    start "" /wait "X:\\sources\\setup.exe" /installfrom:"%%IMG_FILE%%" %%SETUP_ARGS%%\r\n'
printf '    goto after_setup\r\n'
printf ')\r\n'
printf 'cd /d "Z:\\%s"\r\n' "$SUB"
printf 'if exist "Z:\\%s\\setup.exe" (\r\n' "$SUB"
printf '    start "" /wait "Z:\\%s\\setup.exe" %%SETUP_ARGS%%\r\n' "$SUB"
printf ') else if exist "Z:\\%s\\sources\\setup.exe" (\r\n' "$SUB"
printf '    start "" /wait "Z:\\%s\\sources\\setup.exe" %%SETUP_ARGS%%\r\n' "$SUB"
printf ')\r\n'
printf ':after_setup\r\n'
printf 'echo.\r\n'
printf 'echo ===========================================================================\r\n'
printf 'echo   Windows Setup finished or closed.\r\n'
printf 'echo   Shop Drives ready: Z: (Windows)  D: (Drivers)  S: (Software)  T: (Tools)\r\n'
printf 'echo   Type "wpeutil reboot" when finished to restart the PC.\r\n'
printf 'echo ===========================================================================\r\n'
printf 'goto end\r\n'
printf ':mount_fail\r\n'
printf 'echo.\r\n'
printf 'echo [!] Could not auto-mount \\\\%s\\%s. Running live diagnostic:\r\n' "$LAN_IP" "$SHARE"
printf 'ipconfig\r\n'
printf 'ping -n 2 %s\r\n' "$LAN_IP"
printf 'net use * /delete /y >nul 2>&1\r\n'
printf 'net use Z: \\\\%s\\%s arsin123 /user:WORKGROUP\\arsin\r\n' "$LAN_IP" "$SHARE"
printf 'dir Z:\\\r\n'
printf ':end\r\n'
