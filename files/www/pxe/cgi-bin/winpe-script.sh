#!/bin/sh
# Dynamic WinPE launcher injector for wimboot (generates winpeshl.ini & ArsinInstall.bat on the fly!)
# Supports BOTH loop-mounted ISO shares (\\IP\PXE-ISO\<id>) AND extracted folders (\\IP\PXE\windows\<name>)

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
	printf '%%SYSTEMDRIVE%%\\Windows\\System32\\cmd.exe /c ArsinInstall.bat\r\n'
	exit 0
fi

printf '@echo off\r\n'
printf 'title ArsinPXE Auto-Installer — %s\r\n' "$SUB"
printf 'color 0B\r\n'
printf 'echo =====================================================================\r\n'
printf 'echo   ArsinPXE v4.1 Repair Shop — Gigabit Windows Network Installer\r\n'
printf 'echo   Share : \\\\%s\\%s\\%s\r\n' "$LAN_IP" "$SHARE" "$SUB"
printf 'echo =====================================================================\r\n'
printf 'echo.\r\n'
printf 'echo [1/3] Initializing WinPE Gigabit Network...\r\n'
printf 'wpeinit\r\n'
printf 'ping -n 3 %s >nul\r\n' "$LAN_IP"
printf 'echo [2/3] Mounting \\\\%s\\%s as Z:...\r\n' "$LAN_IP" "$SHARE"
printf 'set RETRY=0\r\n'
printf ':mount_loop\r\n'
printf 'net use Z: \\\\%s\\%s /user:guest "" >nul 2>&1\r\n' "$LAN_IP" "$SHARE"
printf 'if exist "Z:\\%s\\setup.exe" goto run_setup\r\n' "$SUB"
printf 'if exist "Z:\\%s\\SETUP.EXE" goto run_setup\r\n' "$SUB"
printf 'set /a RETRY+=1\r\n'
printf 'if %%RETRY%% GEQ 10 goto mount_fail\r\n'
printf 'echo Waiting for network/DHCP (attempt %%RETRY%%/10)...\r\n'
printf 'ping -n 3 127.0.0.1 >nul\r\n'
printf 'goto mount_loop\r\n'
printf ':run_setup\r\n'
printf 'echo [3/3] Starting Windows Setup (Z:\\%s\\setup.exe)...\r\n' "$SUB"
printf '"Z:\\%s\\setup.exe"\r\n' "$SUB"
printf 'goto end\r\n'
printf ':mount_fail\r\n'
printf 'echo.\r\n'
printf 'echo [!] Could not auto-mount \\\\%s\\%s.\r\n' "$LAN_IP" "$SHARE"
printf 'echo     Check Ethernet driver or run ipconfig / diskpart below:\r\n'
printf 'cmd.exe\r\n'
printf ':end\r\n'
