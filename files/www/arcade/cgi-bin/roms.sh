#!/bin/sh
# ArsinArcade CGI API — scans USB ROM folders & manages offline EmulatorJS cores

echo "Content-Type: application/json; charset=utf-8"
echo "Cache-Control: no-store"
echo ""

ROM_ROOT="/mnt/usb/roms"
EJS_LOCAL="/mnt/usb/arcade/emulatorjs/data/loader.js"
SYNC_LOG="/tmp/arsin_ejs_sync.log"
SYNC_PID="/tmp/arsin_ejs_sync.pid"

json_escape() {
	printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

# Parse query string action
ACTION=""
case "$QUERY_STRING" in
	*action=sync_cores*) ACTION="sync_cores" ;;
	*action=sync_status*) ACTION="sync_status" ;;
esac

if [ "$ACTION" = "sync_cores" ]; then
	if ! mountpoint -q /mnt/usb 2>/dev/null; then
		echo '{"ok":false,"message":"هیچ فلش USB به روتر متصل نیست! ابتدا یک فلش به پورت USB وصل کنید."}'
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
			if [ -d /tmp/ejs_extract/data ]; then
				cp -rf /tmp/ejs_extract/data /mnt/usb/arcade/emulatorjs/
			else
				SUBDIR=$(find /tmp/ejs_extract -maxdepth 2 -type d -name "data" | head -n 1)
				[ -n "$SUBDIR" ] && cp -rf "$SUBDIR" /mnt/usb/arcade/emulatorjs/
			fi
			rm -rf /tmp/ejs_extract
			ln -sfn /mnt/usb/arcade/emulatorjs /www/arcade/emulatorjs
			echo "DONE" >> "$SYNC_LOG"
		else
			echo "FAILED: Unable to download EmulatorJS archive (check internet/VPN)." >> "$SYNC_LOG"
		fi
		rm -f "$SYNC_PID"
	) </dev/null >/dev/null 2>&1 &
	echo $! > "$SYNC_PID"
	echo '{"ok":true,"running":true,"message":"دانلود هسته‌های آفلاین EmulatorJS روی USB شروع شد (ممکن است ۲ تا ۴ دقیقه طول بکشد)."}'
	exit 0
fi

if [ "$ACTION" = "sync_status" ]; then
	RUNNING="false"
	[ -f "$SYNC_PID" ] && kill -0 "$(cat "$SYNC_PID" 2>/dev/null)" 2>/dev/null && RUNNING="true"
	OFFLINE="false"
	[ -f "$EJS_LOCAL" ] && OFFLINE="true"
	LAST_LINE=""
	[ -f "$SYNC_LOG" ] && LAST_LINE=$(tail -n 1 "$SYNC_LOG" | tr -d '\r\n')
	printf '{"ok":true,"running":%s,"offline_ready":%s,"log":"%s"}\n' "$RUNNING" "$OFFLINE" "$(json_escape "$LAST_LINE")"
	exit 0
fi

USB_MOUNTED="false"
mountpoint -q /mnt/usb 2>/dev/null && USB_MOUNTED="true"

OFFLINE_READY="false"
[ -f "$EJS_LOCAL" ] && OFFLINE_READY="true"

printf '{"ok":true,"usb_mounted":%s,"offline_cores":%s,"systems":{' "$USB_MOUNTED" "$OFFLINE_READY"

FIRST_SYS=1
for SYS in nes snes sega gba gb psx n64 atari2600; do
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
				.*|README*|readme*) continue ;;
			esac
			SIZE=$(wc -c < "$F" 2>/dev/null | tr -d ' ')
			[ -z "$SIZE" ] && SIZE=0
			[ "$FIRST_FILE" -eq 0 ] && printf ','
			FIRST_FILE=0
			ESC_NAME=$(json_escape "$NAME")
			printf '{"name":"%s","size":%s,"url":"usb-roms/%s/%s"}' "$ESC_NAME" "$SIZE" "$SYS" "$ESC_NAME"
		done
	fi
	printf ']'
done

printf '}}\n'
