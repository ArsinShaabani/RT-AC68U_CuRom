#!/bin/sh
# ArsinArcade v4.1 CGI API — Fixed /proc/mounts USB detection + case-insensitive Roms/roms scanning

echo "Content-Type: application/json; charset=utf-8"
echo "Cache-Control: no-store"
echo ""

. /usr/lib/arsin-common.sh

ROM_ROOT="$(get_roms_root)"
EJS_LOCAL="/mnt/usb/arcade/emulatorjs/data/loader.js"
SYNC_LOG="/tmp/arsin_ejs_sync.log"
SYNC_PID="/tmp/arsin_ejs_sync.pid"

json_escape() {
	printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g; s/	/\\t/g' | tr -d '\r\n'
}

ACTION=""
case "$QUERY_STRING" in
	*action=sync_cores*) ACTION="sync_cores" ;;
	*action=sync_status*) ACTION="sync_status" ;;
esac

if [ "$ACTION" = "sync_cores" ]; then
	if ! is_mounted "/mnt/usb"; then
		echo '{"ok":false,"message":"هیچ فلش یا SSD به پورت USB روتر متصل نیست!"}'
		exit 0
	fi
	if [ -f "$SYNC_PID" ] && kill -0 "$(cat "$SYNC_PID" 2>/dev/null)" 2>/dev/null; then
		echo '{"ok":true,"running":true,"message":"در حال دانلود هسته‌های آفلاین EmulatorJS..."}'
		exit 0
	fi
	(
		mkdir -p /mnt/usb/arcade/emulatorjs
		echo "Starting EmulatorJS offline download..." > "$SYNC_LOG"
		cd /tmp || exit 1
		if curl -fsSL --connect-timeout 15 -o ejs.zip "https://cdn.emulatorjs.org/releases/4.2.3.zip" 2>>"$SYNC_LOG" || \
		   curl -fsSL --connect-timeout 15 -o ejs.zip "https://github.com/EmulatorJS/EmulatorJS/archive/refs/heads/main.zip" 2>>"$SYNC_LOG"; then
			rm -rf /tmp/ejs_extract
			mkdir -p /tmp/ejs_extract
			unzip -oq ejs.zip -d /tmp/ejs_extract >>"$SYNC_LOG" 2>&1
			rm -f ejs.zip
			SUBDIR=$(find /tmp/ejs_extract -maxdepth 2 -type d -name "data" | head -n 1)
			if [ -n "$SUBDIR" ]; then
				cp -rf "$SUBDIR" /mnt/usb/arcade/emulatorjs/
				ln -sfn /mnt/usb/arcade/emulatorjs /www/arcade/emulatorjs
				echo "DONE" >> "$SYNC_LOG"
			else
				echo "FAILED: data directory not found inside zip." >> "$SYNC_LOG"
			fi
			rm -rf /tmp/ejs_extract
		else
			echo "FAILED: Unable to download EmulatorJS archive (check internet/VPN)." >> "$SYNC_LOG"
		fi
		rm -f "$SYNC_PID"
	) </dev/null >/dev/null 2>&1 &
	echo $! > "$SYNC_PID"
	echo '{"ok":true,"running":true,"message":"دانلود هسته‌های آفلاین EmulatorJS روی SSD/USB شروع شد (۲ تا ۴ دقیقه)."}'
	exit 0
fi

if [ "$ACTION" = "sync_status" ]; then
	RUNNING="false"
	[ -f "$SYNC_PID" ] && kill -0 "$(cat "$SYNC_PID" 2>/dev/null)" 2>/dev/null && RUNNING="true"
	OFFLINE="false"
	[ -f "$EJS_LOCAL" ] && OFFLINE="true"
	LAST_LINE=""
	[ -f "$SYNC_LOG" ] && LAST_LINE=$(tail -n 1 "$SYNC_LOG")
	printf '{"ok":true,"running":%s,"offline_ready":%s,"log":"%s"}\n' "$RUNNING" "$OFFLINE" "$(json_escape "$LAST_LINE")"
	exit 0
fi

USB_MOUNTED="false"
if is_mounted "/mnt/usb"; then
	USB_MOUNTED="true"
	[ -d "$ROM_ROOT" ] && ln -sfn "$ROM_ROOT" /www/arcade/usb-roms
	[ -d /mnt/usb/arcade/emulatorjs ] && ln -sfn /mnt/usb/arcade/emulatorjs /www/arcade/emulatorjs
fi

OFFLINE_READY="false"
[ -f "$EJS_LOCAL" ] && OFFLINE_READY="true"

PSX_BIOS=""
for b in scph5501.bin SCPH5501.BIN scph1001.bin SCPH1001.BIN psxonpsp660.bin openbios.bin OPENBIOS.BIN; do
	if [ -f "$ROM_ROOT/psx/$b" ]; then
		PSX_BIOS="$b"
		break
	fi
done

printf '{"ok":true,"usb_mounted":%s,"rom_root":"%s","offline_cores":%s,"psx_bios":"%s","systems":{' \
	"$USB_MOUNTED" "$(json_escape "$ROM_ROOT")" "$OFFLINE_READY" "$(json_escape "$PSX_BIOS")"

FIRST_SYS=1
for SYS in nes snes sega segagg gba gb psx n64 atari2600; do
	[ "$FIRST_SYS" -eq 0 ] && printf ','
	FIRST_SYS=0
	printf '"%s":[' "$SYS"
	DIR="$ROM_ROOT/$SYS"
	if [ -d "$DIR" ]; then
		FIRST_FILE=1
		for F in "$DIR"/*; do
			[ -f "$F" ] || continue
			NAME=$(basename "$F")
			case "$NAME" in
				.*|README*|readme*|scph*.bin|SCPH*.BIN|psxonpsp*.bin|openbios*.bin|OPENBIOS*.BIN|*.cue|*.CUE) continue ;;
			esac
			SIZE=$(ls -ln "$F" 2>/dev/null | awk '{print $5}')
			[ -z "$SIZE" ] && SIZE=0
			[ "$FIRST_FILE" -eq 0 ] && printf ','
			FIRST_FILE=0
			ESC_NAME=$(json_escape "$NAME")
			printf '{"name":"%s","size":%s}' "$ESC_NAME" "$SIZE"
		done
	fi
	printf ']'
done

printf '}}\n'
