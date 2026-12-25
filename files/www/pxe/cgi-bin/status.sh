#!/bin/sh
# ArsinPXE & ArsinShop Inventory JSON API

echo "Content-Type: application/json; charset=utf-8"
echo "Cache-Control: no-store"
echo ""

json_escape() {
	printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr -d '\r\n'
}

LAN_IP=$(json_escape "$(uci -q get network.lan.ipaddr || echo '192.168.1.1')")
USB_MOUNTED="false"
mountpoint -q /mnt/usb 2>/dev/null && USB_MOUNTED="true"

TFTP_ON="false"
[ "$(uci -q get dhcp.@dnsmasq[0].enable_tftp 2>/dev/null)" = "1" ] && TFTP_ON="true"

BOOT_READY="false"
[ -f /srv/tftp/undionly.kpxe ] && [ -f /srv/tftp/snponly.efi ] && [ -f /srv/tftp/wimboot ] && BOOT_READY="true"

PXE_ROOT="/mnt/usb/pxe"
SHOP_ROOT="/mnt/usb/shop"

printf '{"ok":true,"lan_ip":"%s","usb_mounted":%s,"tftp_enabled":%s,"bootloaders_ready":%s,' \
	"$LAN_IP" "$USB_MOUNTED" "$TFTP_ON" "$BOOT_READY"

# 1. Windows Installer folders
printf '"windows":['
FIRST=1
if [ -d "$PXE_ROOT/windows" ]; then
	for D in "$PXE_ROOT/windows"/*; do
		[ -d "$D" ] || continue
		HAS_WIM="false"
		if [ -f "$D/sources/boot.wim" ] || [ -f "$D/SOURCES/BOOT.WIM" ] || [ -f "$D/Sources/boot.wim" ]; then
			HAS_WIM="true"
		fi
		NAME=$(json_escape "$(basename "$D")")
		[ "$FIRST" -eq 0 ] && printf ','
		FIRST=0
		printf '{"name":"%s","ready":%s}' "$NAME" "$HAS_WIM"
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
		NAME=$(json_escape "$BN")
		SZ=0
		[ -f "$F" ] && SZ=$(wc -c < "$F" 2>/dev/null | tr -d ' ')
		[ "$FIRST" -eq 0 ] && printf ','
		FIRST=0
		printf '{"name":"%s","size":%s}' "$NAME" "${SZ:-0}"
	done
fi
printf '],"isos":['

# 3. Linux / Rescue ISOs
FIRST=1
if [ -d "$PXE_ROOT/isos" ]; then
	for F in "$PXE_ROOT/isos"/*.iso "$PXE_ROOT/isos"/*.ISO; do
		[ -f "$F" ] || continue
		NAME=$(json_escape "$(basename "$F")")
		SZ=$(wc -c < "$F" 2>/dev/null | tr -d ' ')
		[ "$FIRST" -eq 0 ] && printf ','
		FIRST=0
		printf '{"name":"%s","size":%s}' "$NAME" "${SZ:-0}"
	done
fi
printf '],"shop_counts":{'

CNT_SW=0; [ -d "$SHOP_ROOT/software" ] && CNT_SW=$(ls -1A "$SHOP_ROOT/software" 2>/dev/null | wc -l | tr -d ' ')
CNT_DR=0; [ -d "$SHOP_ROOT/drivers" ] && CNT_DR=$(ls -1A "$SHOP_ROOT/drivers" 2>/dev/null | wc -l | tr -d ' ')
CNT_TL=0; [ -d "$SHOP_ROOT/tools" ] && CNT_TL=$(ls -1A "$SHOP_ROOT/tools" 2>/dev/null | wc -l | tr -d ' ')

printf '"software":%s,"drivers":%s,"tools":%s}}\n' "${CNT_SW:-0}" "${CNT_DR:-0}" "${CNT_TL:-0}"
