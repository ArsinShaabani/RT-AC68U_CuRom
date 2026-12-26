#!/bin/sh
# ArsinHub v4.1 Live Telemetry JSON API (Fixed /proc/mounts USB check, CIDR-stripped IP, Live LAN + Wi-Fi Devices!)

echo "Content-Type: application/json; charset=utf-8"
echo "Cache-Control: no-store"
echo ""

. /usr/lib/arsin-common.sh

json_escape() {
	printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr -d '\r\n'
}

HOST=$(json_escape "$(uci -q get system.@system[0].hostname || hostname)")
MODEL=$(json_escape "$(cat /tmp/sysinfo/model 2>/dev/null || echo 'ASUS RT-AC68U')")
VER=$(json_escape "$(grep '^DISTRIB_RELEASE=' /etc/openwrt_release 2>/dev/null | cut -d"'" -f2)")
[ -z "$VER" ] && VER="6.18"
LAN_IP=$(json_escape "$(get_lan_ip)")

UPTIME_SEC=$(cut -d. -f1 /proc/uptime 2>/dev/null || echo 0)
LOAD=$(json_escape "$(awk '{print $1" "$2" "$3}' /proc/loadavg 2>/dev/null || echo '0.00 0.00 0.00')")

MEM_TOTAL=$(awk '/^MemTotal:/{print $2}' /proc/meminfo 2>/dev/null || echo 1)
MEM_AVAIL=$(awk '/^MemAvailable:/{print $2}' /proc/meminfo 2>/dev/null || awk '/^MemFree:/{print $2}' /proc/meminfo 2>/dev/null || echo 0)
MEM_USED=$((MEM_TOTAL - MEM_AVAIL))
[ "$MEM_USED" -lt 0 ] && MEM_USED=0

SWAP_TOTAL=$(awk '/^SwapTotal:/{print $2}' /proc/meminfo 2>/dev/null || echo 0)
SWAP_FREE=$(awk '/^SwapFree:/{print $2}' /proc/meminfo 2>/dev/null || echo 0)
SWAP_USED=$((SWAP_TOTAL - SWAP_FREE))
[ "$SWAP_USED" -lt 0 ] && SWAP_USED=0

OV_TOTAL=0; OV_USED=0; OV_AVAIL=0
if df -k /overlay >/dev/null 2>&1; then
	OV_LINE=$(df -k /overlay | tail -n 1)
	OV_TOTAL=$(echo "$OV_LINE" | awk '{print $2}')
	OV_USED=$(echo "$OV_LINE" | awk '{print $3}')
	OV_AVAIL=$(echo "$OV_LINE" | awk '{print $4}')
fi

USB_MOUNTED="false"
USB_TOTAL=0; USB_USED=0; USB_AVAIL=0; USB_DEV=""
if is_mounted "/mnt/usb"; then
	USB_MOUNTED="true"
	DF_LINE=$(df -k /mnt/usb | tail -n 1)
	USB_DEV=$(json_escape "$(echo "$DF_LINE" | awk '{print $1}')")
	USB_TOTAL=$(echo "$DF_LINE" | awk '{print $2}')
	USB_USED=$(echo "$DF_LINE" | awk '{print $3}')
	USB_AVAIL=$(echo "$DF_LINE" | awk '{print $4}')
fi

# Collect ALL connected LAN + Wi-Fi devices (DHCP leases + active IPv4 br-lan ARP + iw station dump)
TMP_MACS="/tmp/arsin_clients_$$.tmp"
: > "$TMP_MACS"

# Wi-Fi stations (2.4G / 5G)
WIFI_2G_MACS=""
WIFI_5G_MACS=""
for IFACE in $(iw dev 2>/dev/null | awk '/Interface/{print $2}'); do
	FREQ=$(iw dev "$IFACE" info 2>/dev/null | awk '/channel/{print $3}' | tr -d '(')
	BAND="Wi-Fi"
	[ -n "$FREQ" ] && [ "$FREQ" -ge 5000 ] 2>/dev/null && BAND="Wi-Fi 5G" || BAND="Wi-Fi 2.4G"
	for MAC in $(iw dev "$IFACE" station dump 2>/dev/null | awk '/^Station/{print tolower($2)}'); do
		echo "$MAC|$BAND" >> "$TMP_MACS.wifi"
	done
done

# DHCP leases
if [ -f /tmp/dhcp.leases ]; then
	while read -r _ MAC IP NAME _; do
		[ -n "$MAC" ] || continue
		LMAC=$(echo "$MAC" | tr 'A-Z' 'a-z')
		echo "$LMAC|$IP|$NAME|DHCP" >> "$TMP_MACS"
	done < /tmp/dhcp.leases
fi

# Active IPv4 neighbors on br-lan (catches static-IP PCs like 192.168.1.10 too!)
ip -4 neigh show dev br-lan 2>/dev/null | while read -r IP _ MAC STATE _; do
	case "$STATE" in
		FAILED|INCOMPLETE) continue ;;
	esac
	[ -n "$MAC" ] || continue
	LMAC=$(echo "$MAC" | tr 'A-Z' 'a-z')
	if ! grep -qi "^${LMAC}|" "$TMP_MACS" 2>/dev/null; then
		echo "$LMAC|$IP|LAN Device|Static/ARP" >> "$TMP_MACS"
	fi
done

# Include Wi-Fi stations that haven't sent IPv4 yet
if [ -f "$TMP_MACS.wifi" ]; then
	while IFS='|' read -r LMAC BAND; do
		if ! grep -qi "^${LMAC}|" "$TMP_MACS" 2>/dev/null; then
			echo "$LMAC|-|Wi-Fi Client|$BAND" >> "$TMP_MACS"
		fi
	done < "$TMP_MACS.wifi"
fi

CLIENTS=0
CLIENT_JSON=""
if [ -s "$TMP_MACS" ]; then
	FIRST_C=1
	while IFS='|' read -r LMAC IP NAME SRC; do
		CLIENTS=$((CLIENTS + 1))
		CONN="LAN"
		if [ -f "$TMP_MACS.wifi" ]; then
			WB=$(awk -F'|' -v m="$LMAC" '$1==m {print $2; exit}' "$TMP_MACS.wifi")
			[ -n "$WB" ] && CONN="$WB"
		fi
		[ "$NAME" = "*" ] && NAME="Device"
		[ "$FIRST_C" -eq 0 ] && CLIENT_JSON="${CLIENT_JSON},"
		FIRST_C=0
		CLIENT_JSON="${CLIENT_JSON}{\"mac\":\"$(json_escape "$LMAC")\",\"ip\":\"$(json_escape "$IP")\",\"name\":\"$(json_escape "$NAME")\",\"conn\":\"$(json_escape "$CONN")\"}"
	done < "$TMP_MACS"
fi
rm -f "$TMP_MACS" "$TMP_MACS.wifi"

is_running() {
	if command -v pgrep >/dev/null 2>&1; then
		pgrep -f "$1" >/dev/null 2>&1 && echo "true" || echo "false"
	else
		ps w 2>/dev/null | grep -v grep | grep -q "$1" && echo "true" || echo "false"
	fi
}

PW_ON=$(uci -q get passwall2.@global[0].enabled || echo 0)
VPN_XRAY=$(is_running "xray")
VPN_SB=$(is_running "sing-box")
VPN_WG="false"
ip link show type wireguard 2>/dev/null | grep -q "UP" && VPN_WG="true"
VPN_OVPN=$(is_running "openvpn")

SVC_SHARE=$(is_running "arsinlocalshare_daemon.py")
SVC_SMB="false"
if [ "$(is_running "smbd")" = "true" ] || [ "$(is_running "ksmbd.mountd")" = "true" ]; then
	SVC_SMB="true"
fi
SVC_WIFI="false"
ls /sys/class/ieee80211/phy* >/dev/null 2>&1 && SVC_WIFI="true"
SVC_DNSMASQ=$(is_running "dnsmasq")
SVC_PXE="false"
[ "$SVC_DNSMASQ" = "true" ] && [ "$(uci -q get dhcp.@dnsmasq[0].enable_tftp 2>/dev/null)" = "1" ] && [ -f /srv/tftp/wimboot ] && SVC_PXE="true"
SVC_NFS="false"
if [ -d /proc/fs/nfsd ] && command -v exportfs >/dev/null 2>&1; then
	SVC_NFS="true"
fi
SVC_FTP=$(is_running "vsftpd")
SVC_DLNA=$(is_running "minidlnad")
SVC_ARIA2=$(is_running "aria2c")
SVC_TTYD=$(is_running "ttyd")
SVC_ADBLOCK="false"
[ "$(uci -q get adblock.global.adb_enabled 2>/dev/null)" = "1" ] && SVC_ADBLOCK="true"

BACKUP_COUNT=0
BACKUP_LAST=""
if [ -d /mnt/usb/Backups ]; then
	BACKUP_COUNT=$(ls -1 /mnt/usb/Backups/rt-ac68u-backup-*.tar.gz 2>/dev/null | wc -l)
	BACKUP_LAST=$(ls -1t /mnt/usb/Backups/rt-ac68u-backup-*.tar.gz 2>/dev/null | head -n 1)
	[ -n "$BACKUP_LAST" ] && BACKUP_LAST=$(json_escape "$(basename "$BACKUP_LAST")")
fi

CUROM_VER="4.5.1-WiFi-PXE-Pro"

cat <<EOF
{
  "hostname": "$HOST",
  "model": "$MODEL",
  "openwrt": "$VER",
  "curom_version": "$CUROM_VER",
  "lan_ip": "$LAN_IP",
  "uptime_sec": $UPTIME_SEC,
  "load": "$LOAD",
  "mem_total_kb": $MEM_TOTAL,
  "mem_used_kb": $MEM_USED,
  "swap_total_kb": $SWAP_TOTAL,
  "swap_used_kb": $SWAP_USED,
  "overlay": {
    "total_kb": $OV_TOTAL,
    "used_kb": $OV_USED,
    "avail_kb": $OV_AVAIL
  },
  "clients": $CLIENTS,
  "client_list": [$CLIENT_JSON],
  "usb": {
    "mounted": $USB_MOUNTED,
    "device": "$USB_DEV",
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
    "wifi_b43next": $SVC_WIFI,
    "dnsmasq": $SVC_DNSMASQ,
    "pxe_netboot": $SVC_PXE,
    "arsinlocalshare": $SVC_SHARE,
    "samba4": $SVC_SMB,
    "nfs": $SVC_NFS,
    "vsftpd": $SVC_FTP,
    "minidlna": $SVC_DLNA,
    "aria2": $SVC_ARIA2,
    "ttyd": $SVC_TTYD,
    "adblock": $SVC_ADBLOCK
  },
  "backup": {
    "count": ${BACKUP_COUNT:-0},
    "latest": "$BACKUP_LAST"
  }
}
EOF
