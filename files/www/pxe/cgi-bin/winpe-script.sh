#!/bin/sh
# Dynamic WinPE launcher injector for wimboot (generates winpeshl.ini & ArsinInstall.bat on the fly!)

echo "Content-Type: text/plain; charset=utf-8"
echo "Cache-Control: no-store"
echo ""

LAN_IP=$(uci -q get network.lan.ipaddr || echo "192.168.1.1")

TYPE="ini"
WIN_DIR=""
OLDIFS="$IFS"
IFS='&'
for kv in $QUERY_STRING; do
	case "$kv" in
		type=*) TYPE="${kv#type=}" ;;
		win=*)  WIN_DIR="${kv#win=}" ;;
	esac
done
IFS="$OLDIFS"

# Basic URL decode for spaces/%20 in folder name
WIN_DIR=$(printf '%s' "$WIN_DIR" | sed 's/%20/ /g; s/%28/(/g; s/%29/)/g; s/%2B/+/g; s/%26/\&/g')

if [ "$TYPE" = "ini" ]; then
	printf '[LaunchApps]\r\n'
	printf '%%SYSTEMDRIVE%%\\Windows\\System32\\wpeinit.exe\r\n'
	printf '%%SYSTEMDRIVE%%\\Windows\\System32\\cmd.exe /c ArsinInstall.bat\r\n'
	exit 0
fi

# Generate ArsinInstall.bat injected straight into WinPE System32!
printf '@echo off\r\n'
printf 'title ArsinPXE Auto-Installer — %s\r\n' "$WIN_DIR"
printf 'color 0B\r\n'
printf 'echo ==============================================================\r\n'
printf 'echo   ArsinPXE Repair Shop — Windows Network Installer (SMB3)\r\n'
printf 'echo   Target Image : %s\r\n' "$WIN_DIR"
printf 'echo   Router Server: %s\r\n' "$LAN_IP"
printf 'echo ==============================================================\r\n'
printf 'echo.\r\n'
printf 'echo [1/3] Initializing WinPE network adapter...\r\n'
printf 'wpeinit\r\n'
printf 'ping -n 3 %s >nul\r\n' "$LAN_IP"
printf 'echo [2/3] Connecting to \\\\%s\\PXE over Gigabit LAN...\r\n' "$LAN_IP"
printf 'set RETRY=0\r\n'
printf ':mount_loop\r\n'
printf 'net use Z: \\\\%s\\PXE /user:guest "" >nul 2>&1\r\n' "$LAN_IP"
printf 'if exist "Z:\\windows\\%s\\setup.exe" goto run_setup\r\n' "$WIN_DIR"
printf 'set /a RETRY+=1\r\n'
printf 'if %%RETRY%% GEQ 8 goto mount_fail\r\n'
printf 'echo Waiting for NIC/DHCP (attempt %%RETRY%%/8)...\r\n'
printf 'ping -n 3 127.0.0.1 >nul\r\n'
printf 'goto mount_loop\r\n'
printf ':run_setup\r\n'
printf 'echo [3/3] Launching Windows Setup from Z:\\windows\\%s\\setup.exe...\r\n' "$WIN_DIR"
printf 'Z:\\windows\\%s\\setup.exe\r\n' "$WIN_DIR"
printf 'goto end\r\n'
printf ':mount_fail\r\n'
printf 'echo.\r\n'
printf 'echo [!] Could not auto-mount \\\\%s\\PXE (check Ethernet driver or share).\r\n' "$LAN_IP"
printf 'echo     You can run ipconfig / diskpart / drvload manually below:\r\n'
printf 'cmd.exe\r\n'
printf ':end\r\n'
