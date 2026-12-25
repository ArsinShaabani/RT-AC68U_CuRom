#!/bin/sh
# Dynamic WinPE launcher injector for wimboot (pure native ISO loader over Samba 4 SMB3)
# Mounts the ISO/Folder share as Z: (plus D: Drivers, S: Software, T: Tools)
# and launches the ISO's own native setup.exe with ZERO modifications or overrides!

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
printf 'title ArsinPXE Native Windows Installer - %s\r\n' "$SUB"
printf 'color 0B\r\n'
printf 'echo ===========================================================================\r\n'
printf 'echo   ArsinPXE Repair Shop - Pure Native Windows ISO Installer (Samba 4 SMB3)\r\n'
printf 'echo   Image : \\\\%s\\%s\\%s\r\n' "$LAN_IP" "$SHARE" "$SUB"
printf 'echo ===========================================================================\r\n'
printf 'echo.\r\n'
printf 'echo [1/4] Initializing WinPE Network...\r\n'
printf 'wpeutil waitfornetwork >nul 2>&1\r\n'
printf 'wpeutil disablefirewall >nul 2>&1\r\n'
printf 'reg add HKLM\\SYSTEM\\CurrentControlSet\\Services\\LanmanWorkstation\\Parameters /v AllowInsecureGuestAuth /t REG_DWORD /d 1 /f >nul 2>&1\r\n'
printf 'reg add HKLM\\SYSTEM\\CurrentControlSet\\Services\\LanmanWorkstation\\Parameters /v RequireSecuritySignature /t REG_DWORD /d 0 /f >nul 2>&1\r\n'
printf 'net start lanmanworkstation >nul 2>&1\r\n'
printf 'ping -n 2 %s >nul\r\n' "$LAN_IP"
printf 'echo [2/4] Mounting \\\\%s\\%s as Z: ...\r\n' "$LAN_IP" "$SHARE"
printf 'set RETRY=0\r\n'
printf ':mount_loop\r\n'
printf 'net use * /delete /y >nul 2>&1\r\n'
printf 'net use Z: \\\\%s\\%s arsin123 /user:WORKGROUP\\arsin >nul 2>&1\r\n' "$LAN_IP" "$SHARE"
printf 'if not exist "Z:\\" net use Z: \\\\%s\\%s arsin123 /user:%s\\arsin >nul 2>&1\r\n' "$LAN_IP" "$SHARE" "$LAN_IP"
printf 'if not exist "Z:\\" net use Z: \\\\%s\\%s "" /user:guest >nul 2>&1\r\n' "$LAN_IP" "$SHARE"
printf 'if not exist "Z:\\" net use Z: \\\\%s\\%s >nul 2>&1\r\n' "$LAN_IP" "$SHARE"
printf 'if exist "Z:\\%s\\setup.exe" goto map_shop\r\n' "$SUB"
printf 'if exist "Z:\\%s\\sources\\setup.exe" goto map_shop\r\n' "$SUB"
printf 'set /a RETRY+=1\r\n'
printf 'if %%RETRY%% GEQ 12 goto mount_fail\r\n'
printf 'echo   Waiting for Gigabit LAN / Samba4 (attempt %%RETRY%%/12)...\r\n'
printf 'ping -n 3 127.0.0.1 >nul\r\n'
printf 'goto mount_loop\r\n'
printf ':map_shop\r\n'
printf 'echo [3/4] Mapping Shop Drives (D: Drivers, S: Software, T: Tools)...\r\n'
printf 'net use D: \\\\%s\\Drivers  arsin123 /user:WORKGROUP\\arsin >nul 2>&1\r\n' "$LAN_IP"
printf 'net use S: \\\\%s\\Software arsin123 /user:WORKGROUP\\arsin >nul 2>&1\r\n' "$LAN_IP"
printf 'net use T: \\\\%s\\Tools    arsin123 /user:WORKGROUP\\arsin >nul 2>&1\r\n' "$LAN_IP"
printf 'echo [4/4] Launching your ISO native setup.exe ...\r\n'
printf 'cd /d "Z:\\%s"\r\n' "$SUB"
printf 'if exist "Z:\\%s\\setup.exe" (\r\n' "$SUB"
printf '    "Z:\\%s\\setup.exe"\r\n' "$SUB"
printf ') else (\r\n'
printf '    "Z:\\%s\\sources\\setup.exe"\r\n' "$SUB"
printf ')\r\n'
printf 'goto end\r\n'
printf ':mount_fail\r\n'
printf 'echo.\r\n'
printf 'echo [!] Could not auto-mount \\\\%s\\%s:\r\n' "$LAN_IP" "$SHARE"
printf 'ipconfig\r\n'
printf 'ping -n 2 %s\r\n' "$LAN_IP"
printf 'net use * /delete /y >nul 2>&1\r\n'
printf 'net use Z: \\\\%s\\%s arsin123 /user:WORKGROUP\\arsin\r\n' "$LAN_IP" "$SHARE"
printf 'dir Z:\\\r\n'
printf ':end\r\n'
