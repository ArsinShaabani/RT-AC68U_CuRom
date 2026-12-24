#!/bin/sh
# ArsinHub Live Telemetry JSON API

echo "Content-Type: application/json; charset=utf-8"
echo "Cache-Control: no-store"
echo ""

HOST=$(uci -q get system.@system[0].hostname || hostname)
MODEL=$(cat /tmp/sysinfo/model 2>/dev/null || echo "ASUS RT-AC68U")
VER=$(grep '^DISTRIB_RELEASE=' /etc/openwrt_release 2>/dev/null | cut -d"'" -f2)
[ -z "$VER" ] && VER="24.10.8"

UPTIME_SEC=$(cut -d. -f1 /proc/uptime 2>/dev/null || echo 0)
LOAD=$(awk '{print $1" "$2" "$3}' /proc/loadavg 2>/dev/null || echo "0.00 0.00 0.00")

MEM_TOTAL=$(awk '/^MemTotal:/{print $2}' /proc/meminfo 2>/dev/null || echo 1)
MEM_AVAIL=$(awk '/^MemAvailable:/{print $2}' /proc/meminfo 2>/dev/null || awk '/^MemFree:/{print $2}' /proc/meminfo 2>/dev/null || echo 0)
MEM_USED=$((MEM_TOTAL - MEM_AVAIL))
[ "$MEM_USED" -lt 0 ] && MEM_USED=0

SWAP_TOTAL=$(awk '/^SwapTotal:/{print $2}' /proc/meminfo 2>/dev/null || echo 0)
SWAP_FREE=$(awk '/^SwapFree:/{print $2}' /proc/meminfo 2>/dev/null || echo 0)
SWAP_USED=$((SWAP_TOTAL - SWAP_FREE))
[ "$SWAP_USED" -lt 0 ] && SWAP_USED=0

CLIENTS=0
[ -f /tmp/dhcp.leases ] && CLIENTS=$(wc -l < /tmp/dhcp.leases | tr -d ' ')

USB_MOUNTED="false"
USB_TOTAL=0
USB_USED=0
USB_AVAIL=0
if mountpoint -q /mnt/usb 2>/dev/null; then
	USB_MOUNTED="true"
	DF_LINE=$(df -k /mnt/usb | tail -n 1)
	USB_TOTAL=$(echo "$DF_LINE" | awk '{print $2}')
	USB_USED=$(echo "$DF_LINE" | awk '{print $3}')
	USB_AVAIL=$(echo "$DF_LINE" | awk '{print $4}')
fi

is_running() {
	pgrep -f "$1" >/dev/null 2>&1 && echo "true" || echo "false"
}

PW_ON=$(uci -q get passwall2.@global[0].enabled || echo 0)
VPN_XRAY=$(is_running "xray")
VPN_SB=$(is_running "sing-box")
VPN_WG="false"
ip link show type wireguard 2>/dev/null | grep -q "UP" && VPN_WG="true"
VPN_OVPN=$(is_running "openvpn")

SVC_SHARE=$(is_running "arsinlocalshare_daemon.py")
SVC_SMB=$(is_running "smbd")
SVC_FTP=$(is_running "vsftpd")
SVC_DLNA=$(is_running "minidlnad")
SVC_ARIA2=$(is_running "aria2c")
SVC_TTYD=$(is_running "ttyd")
SVC_ADBLOCK="false"
[ "$(uci -q get adblock.global.adb_enabled)" = "1" ] && SVC_ADBLOCK="true"

LAN_IP=$(uci -q get network.lan.ipaddr || echo "192.168.1.1")

cat <<EOF
{
  "hostname": "$HOST",
  "model": "$MODEL",
  "openwrt": "$VER",
  "curom_version": "1.0.0",
  "lan_ip": "$LAN_IP",
  "uptime_sec": $UPTIME_SEC,
  "load": "$LOAD",
  "mem_total_kb": $MEM_TOTAL,
  "mem_used_kb": $MEM_USED,
  "swap_total_kb": $SWAP_TOTAL,
  "swap_used_kb": $SWAP_USED,
  "clients": $CLIENTS,
  "usb": {
    "mounted": $USB_MOUNTED,
    "total_kb": $USB_TOTAL,
    "used_kb": $USB_USED,
    "avail_kb": $USB_AVAIL
  },
  "vpn": {
    "passwall2_enabled": $( [ "$PW_ON" = "1" ] && echo "true" || echo "false" ),
    "xray_running": $VPN_XRAY,
    "singbox_running": $VPN_SB,
    "wireguard_up": $VPN_WG,
    "openvpn_running": $VPN_OVPN
  },
  "services": {
    "arsinlocalshare": $SVC_SHARE,
    "samba4": $SVC_SMB,
    "vsftpd": $SVC_FTP,
    "minidlna": $SVC_DLNA,
    "aria2": $SVC_ARIA2,
    "ttyd": $SVC_TTYD,
    "adblock": $SVC_ADBLOCK
  }
}
EOF
