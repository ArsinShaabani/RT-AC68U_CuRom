#!/bin/sh
# Dynamic WinPE launcher injector for wimboot (generates winpeshl.ini & ArsinInstall.bat on the fly!)
# Fixes premature WinPE reboot by calling sources\setup.exe with start /wait and keeping shell alive!
# Also pre-maps S: (Software), D: (Drivers), T: (Tools) so Load Driver works inside Windows Setup!

echo "Content-Type: text/plain; charset=utf-8"
echo "Cache-Control: no-store"
echo ""

. /usr/lib/arsin-common.sh
LAN_IP="$(get_lan_ip)"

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

printf '@echo off\r\n'
printf 'title ArsinPXE v4.2 Auto-Installer - %s\r\n' "$SUB"
printf 'color 0B\r\n'
printf 'echo ===========================================================================\r\n'
printf 'echo   ArsinPXE v4.2 Repair Shop - Gigabit Windows Network Installer\r\n'
printf 'echo   Image : \\\\%s\\%s\\%s\r\n' "$LAN_IP" "$SHARE" "$SUB"
printf 'echo ===========================================================================\r\n'
printf 'echo.\r\n'
printf 'echo [1/4] Initializing WinPE Network and SMB3 Client...\r\n'
printf 'wpeutil waitfornetwork >nul 2>&1\r\n'
printf 'wpeutil disablefirewall >nul 2>&1\r\n'
printf 'reg add HKLM\\SYSTEM\\CurrentControlSet\\Services\\LanmanWorkstation\\Parameters /v AllowInsecureGuestAuth /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
printf 'reg add HKLM\\SYSTEM\\CurrentControlSet\\Services\\LanmanWorkstation\\Parameters /v RequireSecuritySignature /t REG_DWORD /d 0 /f >nul 2>&1\r\n'
printf 'net start lanmanworkstation >nul 2>&1\r\n'
printf 'ping -n 2 %s >nul\r\n' "$LAN_IP"
printf 'echo [2/4] Mounting \\\\%s\\%s as Z: (SMB3 Authenticated)...\r\n' "$LAN_IP" "$SHARE"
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
printf 'echo [3/4] Pre-mapping Shop Drives (D: Drivers, S: Software, T: Tools)...\r\n'
printf 'net use D: \\\\%s\\Drivers  arsin123 /user:WORKGROUP\\arsin >nul 2>&1\r\n' "$LAN_IP"
printf 'net use S: \\\\%s\\Software arsin123 /user:WORKGROUP\\arsin >nul 2>&1\r\n' "$LAN_IP"
printf 'net use T: \\\\%s\\Tools    arsin123 /user:WORKGROUP\\arsin >nul 2>&1\r\n' "$LAN_IP"
printf 'echo       TIP: Need NVMe/VMD storage driver in Setup? Browse D:\\ !\r\n'
printf 'echo [4/4] Launching Local RAM Windows Setup with Gigabit SMB3 Image...\r\n'
printf 'set IMG_FILE=\r\n'
printf 'if exist "Z:\\%s\\sources\\install.wim" set IMG_FILE=Z:\\%s\\sources\\install.wim\r\n' "$SUB" "$SUB"
printf 'if not defined IMG_FILE if exist "Z:\\%s\\sources\\install.esd" set IMG_FILE=Z:\\%s\\sources\\install.esd\r\n' "$SUB" "$SUB"
printf 'if not defined IMG_FILE if exist "Z:\\%s\\sources\\install.swm" set IMG_FILE=Z:\\%s\\sources\\install.swm\r\n' "$SUB" "$SUB"
printf 'if exist "X:\\sources\\setup.exe" if defined IMG_FILE (\r\n'
printf '    echo       Running X:\\sources\\setup.exe /installfrom:"%%IMG_FILE%%"\r\n'
printf '    start "" /wait "X:\\sources\\setup.exe" /installfrom:"%%IMG_FILE%%"\r\n'
printf '    goto after_setup\r\n'
printf ')\r\n'
printf 'cd /d "Z:\\%s"\r\n' "$SUB"
printf 'if exist "Z:\\%s\\setup.exe" (\r\n' "$SUB"
printf '    start "" /wait "Z:\\%s\\setup.exe"\r\n' "$SUB"
printf ') else if exist "Z:\\%s\\sources\\setup.exe" (\r\n' "$SUB"
printf '    start "" /wait "Z:\\%s\\sources\\setup.exe"\r\n' "$SUB"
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
