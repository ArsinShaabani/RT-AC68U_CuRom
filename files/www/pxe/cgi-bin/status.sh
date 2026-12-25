#!/bin/sh
# ArsinPXE & ArsinShop v4.1 Inventory JSON API (Fixed /proc/mounts + Case-Insensitive + ISO Loop Mount Rescan!)

echo "Content-Type: application/json; charset=utf-8"
echo "Cache-Control: no-store"
echo ""

. /usr/lib/arsin-common.sh

json_escape() {
	printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr -d '\r\n'
}

case "$QUERY_STRING" in
	*action=rescan*)
		[ -x /usr/bin/arsin-pxe-mount ] && /usr/bin/arsin-pxe-mount >/dev/null 2>&1 || true
		;;
esac

LAN_IP=$(json_escape "$(get_lan_ip)")
USB_MOUNTED="false"
is_mounted "/mnt/usb" && USB_MOUNTED="true"

DNSMASQ_UP="false"
pgrep -f "dnsmasq" >/dev/null 2>&1 && DNSMASQ_UP="true"

TFTP_ON="false"
[ "$DNSMASQ_UP" = "true" ] && [ "$(uci -q get dhcp.@dnsmasq[0].enable_tftp 2>/dev/null)" = "1" ] && TFTP_ON="true"

BOOT_READY="false"
[ -f /srv/tftp/undionly.kpxe ] && [ -f /srv/tftp/snponly.efi ] && [ -f /srv/tftp/wimboot ] && BOOT_READY="true"

LOOP_CAP="false"
if grep -q "loop" /proc/devices 2>/dev/null || [ -e /dev/loop0 ] || [ -e /dev/loop-control ]; then
	LOOP_CAP="true"
fi

PXE_ROOT="$(get_pxe_root)"
SW_DIR="$(get_shop_sw_dir)"
DRV_DIR="$(get_shop_drv_dir)"
TLS_DIR="$(get_shop_tools_dir)"
MNT_BASE="/tmp/pxe-mounts"

printf '{"ok":true,"lan_ip":"%s","usb_mounted":%s,"tftp_enabled":%s,"bootloaders_ready":%s,"loop_iso_ready":%s,"pxe_root":"%s",' \
	"$LAN_IP" "$USB_MOUNTED" "$TFTP_ON" "$BOOT_READY" "$LOOP_CAP" "$(json_escape "$PXE_ROOT")"

# 1. Windows Installers (BOTH extracted folders AND raw .ISO files in windows/)
printf '"windows":['
FIRST=1
if [ -d "$PXE_ROOT/windows" ]; then
	for ITEM in "$PXE_ROOT/windows"/*; do
		[ -e "$ITEM" ] || continue
		BN=$(basename "$ITEM")
		case "$BN" in .*|README*|readme*) continue ;; esac
		READY="false"
		KIND="folder"
		if [ -d "$ITEM" ]; then
			if [ -f "$ITEM/sources/boot.wim" ] || [ -f "$ITEM/SOURCES/BOOT.WIM" ] || [ -f "$ITEM/Sources/boot.wim" ]; then
				READY="true"
			fi
		elif [ -f "$ITEM" ]; then
			case "$BN" in
				*.iso|*.ISO)
					KIND="iso"
					ID=$(printf '%s' "$BN" | sed 's/\.iso$//I; s/[^A-Za-z0-9._-]/_/g')
					is_mounted "$MNT_BASE/$ID" && READY="true"
					;;
				*) continue ;;
			esac
		fi
		[ "$FIRST" -eq 0 ] && printf ','
		FIRST=0
		printf '{"name":"%s","kind":"%s","ready":%s}' "$(json_escape "$BN")" "$KIND" "$READY"
	done
fi
printf '],"winpe":['

# 2. WinPE files/folders
FIRST=1
if [ -d "$PXE_ROOT/winpe" ]; then
	for F in "$PXE_ROOT/winpe"/*; do
		[ -e "$F" ] || continue
		BN=$(basename "$F")
		case "$BN" in .*|README*|readme*) continue ;; esac
		SZ=0; [ -f "$F" ] && SZ=$(ls -ln "$F" 2>/dev/null | awk '{print $5}')
		[ "$FIRST" -eq 0 ] && printf ','
		FIRST=0
		printf '{"name":"%s","size":%s}' "$(json_escape "$BN")" "${SZ:-0}"
	done
fi
printf '],"isos":['

# 3. Linux / Rescue ISOs in isos/
FIRST=1
if [ -d "$PXE_ROOT/isos" ]; then
	for F in "$PXE_ROOT/isos"/*.iso "$PXE_ROOT/isos"/*.ISO; do
		[ -f "$F" ] || continue
		BN=$(basename "$F")
		ID=$(printf '%s' "$BN" | sed 's/\.iso$//I; s/[^A-Za-z0-9._-]/_/g')
		MNTED="false"
		is_mounted "$MNT_BASE/$ID" && MNTED="true"
		SZ=$(ls -ln "$F" 2>/dev/null | awk '{print $5}')
		[ "$FIRST" -eq 0 ] && printf ','
		FIRST=0
		printf '{"name":"%s","size":%s,"mounted":%s}' "$(json_escape "$BN")" "${SZ:-0}" "$MNTED"
	done
fi
printf '],"shop_counts":{'

CNT_SW=0; [ -d "$SW_DIR" ] && CNT_SW=$(ls -1A "$SW_DIR" 2>/dev/null | wc -l | tr -d ' ')
CNT_DR=0; [ -d "$DRV_DIR" ] && CNT_DR=$(ls -1A "$DRV_DIR" 2>/dev/null | wc -l | tr -d ' ')
CNT_TL=0; [ -d "$TLS_DIR" ] && CNT_TL=$(ls -1A "$TLS_DIR" 2>/dev/null | wc -l | tr -d ' ')

printf '"software":%s,"drivers":%s,"tools":%s}}\n' "${CNT_SW:-0}" "${CNT_DR:-0}" "${CNT_TL:-0}"
