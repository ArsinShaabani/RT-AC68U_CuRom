#!/bin/sh
# ArsinPXE & ArsinShop v4.2 Pro Command Center JSON API
# Features: ISO loop rescan, Live PXE/DHCP/TFTP log tail, Wake-on-LAN, Boot Menu Config, Live Clients

echo "Content-Type: application/json; charset=utf-8"
echo "Cache-Control: no-store"
echo ""

. /usr/lib/arsin-common.sh

json_escape() {
	printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g; s/	/ /g' | tr -d '\r\n'
}

url_decode() {
	printf '%s' "$1" | sed 's/+/ /g; s/%20/ /g; s/%7C/|/g; s/%2D/-/g; s/%3A/:/g; s/%5F/_/g'
}

ACTION=""
P_MAC=""
P_TITLE=""
P_TIMEOUT=""
P_DEFAULT=""
OLDIFS="$IFS"
IFS='&'
for kv in $QUERY_STRING; do
	case "$kv" in
		action=*)  ACTION="${kv#action=}" ;;
		mac=*)     P_MAC="$(url_decode "${kv#mac=}")" ;;
		title=*)   P_TITLE="$(url_decode "${kv#title=}")" ;;
		timeout=*) P_TIMEOUT="${kv#timeout=}" ;;
		default=*) P_DEFAULT="${kv#default=}" ;;
	esac
done
IFS="$OLDIFS"

# Action: Wake-on-LAN magic packet
if [ "$ACTION" = "wol" ]; then
	CLEAN_MAC=$(printf '%s' "$P_MAC" | tr -cd '0-9A-Fa-f')
	if [ "${#CLEAN_MAC}" -ne 12 ]; then
		echo '{"ok":false,"message":"فرمت MAC نامعتبر است (مثلاً 00:E0:C5:32:D7:7A)"}'
		exit 0
	fi
	python3 - "$CLEAN_MAC" <<'PYEOF' >/dev/null 2>&1
import socket, sys
mac = bytes.fromhex(sys.argv[1])
pkt = b'\xff' * 6 + mac * 16
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
s.sendto(pkt, ('192.168.1.255', 9))
s.sendto(pkt, ('255.255.255.255', 9))
s.close()
PYEOF
	printf '{"ok":true,"message":"پکت Wake-on-LAN برای %s ارسال شد ⚡"}\n' "$(json_escape "$P_MAC")"
	exit 0
fi

# Action: Save PXE Boot Menu settings
if [ "$ACTION" = "save_cfg" ]; then
	SAFE_TITLE=$(printf '%s' "$P_TITLE" | tr -cd 'A-Za-z0-9 ._|-')
	[ -z "$SAFE_TITLE" ] && SAFE_TITLE="ARSIN REPAIR SHOP | GIGABIT PXE STATION"
	SAFE_TO=$(printf '%s' "$P_TIMEOUT" | tr -cd '0-9')
	[ -z "$SAFE_TO" ] && SAFE_TO=60
	[ "$SAFE_TO" -lt 5 ] && SAFE_TO=5
	[ "$SAFE_TO" -gt 300 ] && SAFE_TO=300
	SAFE_DEF=$(printf '%s' "$P_DEFAULT" | tr -cd 'A-Za-z0-9_')
	[ -z "$SAFE_DEF" ] && SAFE_DEF="local"
	cat <<EOF > /etc/arsin-pxe.conf
PXE_TITLE="${SAFE_TITLE}"
PXE_TIMEOUT="${SAFE_TO}"
PXE_DEFAULT="${SAFE_DEF}"
EOF
	printf '{"ok":true,"message":"تنظیمات منوی بوت ذخیره شد ✅"}\n'
	exit 0
fi

# Action: Live PXE / DHCP / TFTP / SMB log tail
if [ "$ACTION" = "logs" ]; then
	LINES=$(logread 2>/dev/null | grep -iE 'dnsmasq-dhcp|dnsmasq-tftp|ksmbd|lan[1-4]|pxe' | tail -n 35)
	printf '{"ok":true,"logs":"%s"}\n' "$(printf '%s' "$LINES" | sed 's/\\/\\\\/g; s/"/\\"/g' | awk '{printf "%s\\n", $0}')"
	exit 0
fi

# Action: Rescan & auto-mount ISOs
if [ "$ACTION" = "rescan" ]; then
	[ -x /usr/bin/arsin-pxe-mount ] && /usr/bin/arsin-pxe-mount >/dev/null 2>&1 || true
fi

LAN_IP=$(json_escape "$(get_lan_ip)")
USB_MOUNTED="false"
USB_FREE_GB="0"
USB_TOTAL_GB="0"
if is_mounted "/mnt/usb"; then
	USB_MOUNTED="true"
	DF_USB=$(df -k /mnt/usb 2>/dev/null | tail -n 1)
	USB_TOTAL_GB=$(echo "$DF_USB" | awk '{printf "%.1f", $2/1048576}')
	USB_FREE_GB=$(echo "$DF_USB" | awk '{printf "%.1f", $4/1048576}')
fi

DNSMASQ_UP="false"
pgrep -f "dnsmasq" >/dev/null 2>&1 && DNSMASQ_UP="true"

TFTP_ON="false"
[ "$DNSMASQ_UP" = "true" ] && [ "$(uci -q get dhcp.@dnsmasq[0].enable_tftp 2>/dev/null)" = "1" ] && TFTP_ON="true"

SMB_ON="false"
pgrep -f "ksmbd.mountd" >/dev/null 2>&1 && SMB_ON="true"

BOOT_READY="false"
[ -f /srv/tftp/undionly.kpxe ] && [ -f /srv/tftp/snponly.efi ] && [ -f /srv/tftp/wimboot ] && BOOT_READY="true"

LOOP_CAP="false"
if grep -q "loop" /proc/devices 2>/dev/null || [ -e /dev/loop0 ] || [ -e /dev/loop-control ]; then
	LOOP_CAP="true"
fi

PXE_TITLE="ARSIN REPAIR SHOP | GIGABIT PXE STATION"
PXE_TIMEOUT="60"
PXE_DEFAULT="local"
[ -f /etc/arsin-pxe.conf ] && . /etc/arsin-pxe.conf

PXE_ROOT="$(get_pxe_root)"
SW_DIR="$(get_shop_sw_dir)"
DRV_DIR="$(get_shop_drv_dir)"
TLS_DIR="$(get_shop_tools_dir)"
MNT_BASE="/tmp/pxe-mounts"

printf '{"ok":true,"lan_ip":"%s","usb_mounted":%s,"usb_free_gb":"%s","usb_total_gb":"%s","tftp_enabled":%s,"smb_enabled":%s,"bootloaders_ready":%s,"loop_iso_ready":%s,"pxe_root":"%s","config":{"title":"%s","timeout":%s,"default":"%s"},' \
	"$LAN_IP" "$USB_MOUNTED" "$USB_FREE_GB" "$USB_TOTAL_GB" "$TFTP_ON" "$SMB_ON" "$BOOT_READY" "$LOOP_CAP" \
	"$(json_escape "$PXE_ROOT")" "$(json_escape "$PXE_TITLE")" "${PXE_TIMEOUT:-60}" "$(json_escape "$PXE_DEFAULT")"

# 1. Windows Installers (ISO + Extracted folders)
printf '"windows":['
FIRST=1
if [ -d "$PXE_ROOT/windows" ]; then
	for ITEM in "$PXE_ROOT/windows"/*; do
		[ -e "$ITEM" ] || continue
		BN=$(basename "$ITEM")
		case "$BN" in .*|README*|readme*) continue ;; esac
		READY="false"
		KIND="folder"
		SZ=0
		if [ -d "$ITEM" ]; then
			if [ -f "$ITEM/sources/boot.wim" ] || [ -f "$ITEM/SOURCES/BOOT.WIM" ] || [ -f "$ITEM/Sources/boot.wim" ]; then
				READY="true"
			fi
		elif [ -f "$ITEM" ]; then
			case "$BN" in
				*.iso|*.ISO)
					KIND="iso"
					SZ=$(ls -ln "$ITEM" 2>/dev/null | awk '{print $5}')
					ID=$(printf '%s' "$BN" | sed 's/\.iso$//I; s/[^A-Za-z0-9._-]/_/g')
					is_mounted "$MNT_BASE/$ID" && READY="true"
					;;
				*) continue ;;
			esac
		fi
		[ "$FIRST" -eq 0 ] && printf ','
		FIRST=0
		printf '{"name":"%s","kind":"%s","size":%s,"ready":%s}' "$(json_escape "$BN")" "$KIND" "${SZ:-0}" "$READY"
	done
fi
printf '],"winpe":['

# 2. WinPE files/folders + auto-detected WinPE ISOs in isos/
FIRST=1
if [ -d "$PXE_ROOT/winpe" ]; then
	for F in "$PXE_ROOT/winpe"/*; do
		[ -e "$F" ] || continue
		BN=$(basename "$F")
		case "$BN" in .*|README*|readme*) continue ;; esac
		SZ=0; [ -f "$F" ] && SZ=$(ls -ln "$F" 2>/dev/null | awk '{print $5}')
		[ "$FIRST" -eq 0 ] && printf ','
		FIRST=0
		printf '{"name":"%s","size":%s,"ready":true}' "$(json_escape "$BN")" "${SZ:-0}"
	done
fi
if [ -d "$PXE_ROOT/isos" ]; then
	for F in "$PXE_ROOT/isos"/*.iso "$PXE_ROOT/isos"/*.ISO; do
		[ -f "$F" ] || continue
		BN=$(basename "$F")
		ID=$(printf '%s' "$BN" | sed 's/\.iso$//I; s/[^A-Za-z0-9._-]/_/g')
		if [ -d "$MNT_BASE/$ID" ] && is_mounted "$MNT_BASE/$ID"; then
			if [ -f "$MNT_BASE/$ID/sources/boot.wim" ] || [ -f "$MNT_BASE/$ID/SOURCES/BOOT.WIM" ]; then
				SZ=$(ls -ln "$F" 2>/dev/null | awk '{print $5}')
				[ "$FIRST" -eq 0 ] && printf ','
				FIRST=0
				printf '{"name":"%s","size":%s,"ready":true}' "$(json_escape "$BN")" "${SZ:-0}"
			fi
		fi
	done
fi
printf '],"isos":['

# 3. Linux / Rescue ISOs & Folders in isos/
FIRST=1
if [ -d "$PXE_ROOT/isos" ]; then
	for F in "$PXE_ROOT/isos"/*; do
		[ -e "$F" ] || continue
		BN=$(basename "$F")
		case "$BN" in .*|README*|readme*) continue ;; esac
		if [ -f "$F" ]; then
			case "$BN" in *.iso|*.ISO) ;; *) continue ;; esac
			ID=$(printf '%s' "$BN" | sed 's/\.iso$//I; s/[^A-Za-z0-9._-]/_/g')
			MNTED="false"
			is_mounted "$MNT_BASE/$ID" && MNTED="true"
			# Skip WinPE ISOs already listed above
			if [ "$MNTED" = "true" ] && { [ -f "$MNT_BASE/$ID/sources/boot.wim" ] || [ -f "$MNT_BASE/$ID/SOURCES/BOOT.WIM" ]; }; then
				continue
			fi
			SZ=$(ls -ln "$F" 2>/dev/null | awk '{print $5}')
			[ "$FIRST" -eq 0 ] && printf ','
			FIRST=0
			printf '{"name":"%s","size":%s,"mounted":%s,"kind":"iso"}' "$(json_escape "$BN")" "${SZ:-0}" "$MNTED"
		elif [ -d "$F" ]; then
			[ "$FIRST" -eq 0 ] && printf ','
			FIRST=0
			printf '{"name":"%s","size":0,"mounted":true,"kind":"folder"}' "$(json_escape "$BN")"
		fi
	done
fi
printf '],"clients":['

# 4. Live LAN & PXE/WinPE Clients (DHCP leases + active ARP)
FIRST=1
SEEN=" "
if [ -f /tmp/dhcp.leases ]; then
	while read -r _ MAC IP HOST _; do
		[ -z "$MAC" ] && continue
		LMAC=$(printf '%s' "$MAC" | tr 'A-F' 'a-f')
		SEEN="$SEEN$LMAC "
		IS_PE="false"
		case "$HOST" in minint-*|MININT-*) IS_PE="true" ;; esac
		[ "$HOST" = "*" ] && HOST="PXE / Client"
		[ "$FIRST" -eq 0 ] && printf ','
		FIRST=0
		printf '{"mac":"%s","ip":"%s","name":"%s","is_winpe":%s}' "$(json_escape "$LMAC")" "$(json_escape "$IP")" "$(json_escape "$HOST")" "$IS_PE"
	done < /tmp/dhcp.leases
fi
for line in $(ip -4 neigh show dev br-lan 2>/dev/null | awk '$4 == "lladdr" && ($6 == "REACHABLE" || $6 == "STALE" || $6 == "DELAY") {print $1 "|" tolower($5)}'); do
	IP="${line%%|*}"
	LMAC="${line##*|}"
	case "$SEEN" in *" $LMAC "*) continue ;; esac
	SEEN="$SEEN$LMAC "
	[ "$FIRST" -eq 0 ] && printf ','
	FIRST=0
	printf '{"mac":"%s","ip":"%s","name":"LAN Static Device","is_winpe":false}' "$(json_escape "$LMAC")" "$(json_escape "$IP")"
done
printf '],"shop_counts":{'

CNT_SW=0; [ -d "$SW_DIR" ] && CNT_SW=$(ls -1A "$SW_DIR" 2>/dev/null | wc -l | tr -d ' ')
CNT_DR=0; [ -d "$DRV_DIR" ] && CNT_DR=$(ls -1A "$DRV_DIR" 2>/dev/null | wc -l | tr -d ' ')
CNT_TL=0; [ -d "$TLS_DIR" ] && CNT_TL=$(ls -1A "$TLS_DIR" 2>/dev/null | wc -l | tr -d ' ')

printf '"software":%s,"drivers":%s,"tools":%s}}\n' "${CNT_SW:-0}" "${CNT_DR:-0}" "${CNT_TL:-0}"
