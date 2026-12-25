#!/bin/sh
# Dynamic WinPE launcher injector for wimboot (generates winpeshl.ini, ArsinInstall.bat & ArsinBypass.xml)
# - Injects Win11 TPM/SecureBoot/RAM/CPU/Storage/Disk LabConfig hardware bypass registry keys
# - Runs the ISO's OWN native Z:\%SUB%\setup.exe (preserving native ei.cfg, $OEM$, split .swm & license terms!)
# - Also provides instant local-RAM fallback commands (ram.bat / retail.bat) if needed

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
printf 'title ArsinPXE v4.4 Native Turbo Installer - %s\r\n' "$SUB"
printf 'color 0B\r\n'
printf 'echo ===========================================================================\r\n'
printf 'echo   ArsinPXE v4.4 Repair Shop - Gigabit Native Windows Installer\r\n'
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
printf 'if exist "Z:\\%s\\setup.exe" goto map_shop\r\n' "$SUB"
printf 'if exist "Z:\\%s\\sources\\setup.exe" goto map_shop\r\n' "$SUB"
printf 'if exist "Z:\\%s\\sources\\install.wim" goto map_shop\r\n' "$SUB"
printf 'if exist "Z:\\%s\\sources\\install.esd" goto map_shop\r\n' "$SUB"
printf 'if exist "Z:\\%s\\sources\\install.swm" goto map_shop\r\n' "$SUB"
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
printf 'echo [4/5] Injecting Hardware Bypass (TPM 2.0 / SecureBoot / RAM / CPU / Disk)...\r\n'
if [ "$WIN_BYPASS" = "1" ]; then
	printf 'reg add HKLM\\SYSTEM\\Setup\\LabConfig /v BypassTPMCheck /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
	printf 'reg add HKLM\\SYSTEM\\Setup\\LabConfig /v BypassSecureBootCheck /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
	printf 'reg add HKLM\\SYSTEM\\Setup\\LabConfig /v BypassRAMCheck /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
	printf 'reg add HKLM\\SYSTEM\\Setup\\LabConfig /v BypassCPUCheck /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
	printf 'reg add HKLM\\SYSTEM\\Setup\\LabConfig /v BypassStorageCheck /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
	printf 'reg add HKLM\\SYSTEM\\Setup\\LabConfig /v BypassDiskCheck /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
	printf 'reg add HKLM\\SYSTEM\\Setup\\MoSetup /v AllowUpgradesWithUnsupportedTPMOrCPU /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
fi
printf 'set IMG_FILE=\r\n'
printf 'if exist "Z:\\%s\\sources\\install.wim" set IMG_FILE=Z:\\%s\\sources\\install.wim\r\n' "$SUB" "$SUB"
printf 'if not defined IMG_FILE if exist "Z:\\%s\\sources\\install.esd" set IMG_FILE=Z:\\%s\\sources\\install.esd\r\n' "$SUB" "$SUB"
printf 'if not defined IMG_FILE if exist "Z:\\%s\\sources\\install.swm" set IMG_FILE=Z:\\%s\\sources\\install.swm\r\n' "$SUB" "$SUB"
printf 'set ISO_UNATTEND=\r\n'
printf 'if exist "Z:\\%s\\autounattend.xml" set ISO_UNATTEND=/unattend:"Z:\\%s\\autounattend.xml"\r\n' "$SUB" "$SUB"
printf 'if not defined ISO_UNATTEND if exist "Z:\\%s\\unattend.xml" set ISO_UNATTEND=/unattend:"Z:\\%s\\unattend.xml"\r\n' "$SUB" "$SUB"
printf 'echo @echo off> X:\\Windows\\System32\\ram.bat\r\n'
printf 'echo del /f /q X:\\sources\\ei.cfg ^>nul 2^>^&1>> X:\\Windows\\System32\\ram.bat\r\n'
printf 'echo start "" /wait "X:\\sources\\setup.exe" /installfrom:"%%IMG_FILE%%">> X:\\Windows\\System32\\ram.bat\r\n'
printf 'echo       TIP: Need NVMe/VMD storage driver in Setup? Browse D:\\ !\r\n'
printf 'echo [5/5] Launching ISO Native Setup GUI (Z:\\%s\\setup.exe)...\r\n' "$SUB"
printf 'cd /d "Z:\\%s"\r\n' "$SUB"
printf 'if exist "Z:\\%s\\setup.exe" (\r\n' "$SUB"
printf '    "Z:\\%s\\setup.exe" %%ISO_UNATTEND%%\r\n' "$SUB"
printf ') else if exist "Z:\\%s\\sources\\setup.exe" (\r\n' "$SUB"
printf '    "Z:\\%s\\sources\\setup.exe" %%ISO_UNATTEND%%\r\n' "$SUB"
printf ') else if exist "X:\\sources\\setup.exe" if defined IMG_FILE (\r\n'
printf '    "X:\\sources\\setup.exe" /installfrom:"%%IMG_FILE%%" %%ISO_UNATTEND%%\r\n'
printf ')\r\n'
printf 'echo.\r\n'
printf 'echo ===========================================================================\r\n'
printf 'echo   Native ISO Setup launched! Keep this CMD window open while installing.\r\n'
printf 'echo   Shop Drives ready: Z: (Windows)  D: (Drivers)  S: (Software)  T: (Tools)\r\n'
printf 'echo   Fallback: type "ram" to run X:\\sources\\setup.exe /installfrom directly.\r\n'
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
