#!/bin/sh
# RT-AC68U_CuRom v4.1 — Shared helper library for USB mount, LAN IP & case-insensitive SSD folder resolution

get_lan_ip() {
	local ip
	ip=$(uci -q get network.lan.ipaddr 2>/dev/null || echo "192.168.50.1")
	ip="${ip%%/*}"
	[ -n "$ip" ] && echo "$ip" || echo "192.168.50.1"
}

is_mounted() {
	local mp="$1"
	awk -v m="$mp" '$2 == m {f=1} END {exit !f}' /proc/mounts 2>/dev/null
}

# Find first existing directory matching candidate paths under /mnt/usb
resolve_usb_dir() {
	for cand in "$@"; do
		if [ -d "$cand" ]; then
			echo "$cand"
			return 0
		fi
	done
	echo "$1"
	return 1
}

get_pxe_root() {
	resolve_usb_dir "/mnt/usb/PXE" "/mnt/usb/pxe"
}

get_roms_root() {
	resolve_usb_dir "/mnt/usb/Roms" "/mnt/usb/roms" "/mnt/usb/ROMS"
}

get_shop_sw_dir() {
	resolve_usb_dir "/mnt/usb/Software" "/mnt/usb/shop/software" "/mnt/usb/software"
}

get_shop_drv_dir() {
	resolve_usb_dir "/mnt/usb/Drivers" "/mnt/usb/shop/drivers" "/mnt/usb/drivers"
}

get_shop_tools_dir() {
	resolve_usb_dir "/mnt/usb/Tools" "/mnt/usb/shop/tools" "/mnt/usb/tools"
}
