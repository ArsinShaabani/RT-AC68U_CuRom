#!/usr/bin/env bash
# Validate shell syntax, Python syntax, and JSON files in the RT-AC68U_CuRom overlay
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
echo "=== Checking bash build script ==="
bash -n "${ROOT_DIR}/scripts/build.sh"
echo "  OK: scripts/build.sh"

echo "=== Checking OpenWrt POSIX sh scripts ==="
for f in \
  "${ROOT_DIR}/files/etc/init.d/arsinlocalshare" \
  "${ROOT_DIR}/files/etc/uci-defaults/90-arsin-system" \
  "${ROOT_DIR}/files/etc/uci-defaults/91-arsin-network-vpn" \
  "${ROOT_DIR}/files/etc/uci-defaults/92-arsin-services" \
  "${ROOT_DIR}/files/etc/hotplug.d/block/90-arsin-usb" \
  "${ROOT_DIR}/files/usr/bin/arsin-ctl" \
  "${ROOT_DIR}/files/www/arsinhub/cgi-bin/status.sh" \
  "${ROOT_DIR}/files/www/arcade/cgi-bin/roms.sh"; do
  sh -n "$f"
  echo "  OK: ${f#${ROOT_DIR}/}"
done

echo "=== Checking Python files ==="
python3 -m py_compile \
  "${ROOT_DIR}/files/opt/arsinlocalshare/arsinlocalshare_daemon.py" \
  "${ROOT_DIR}/files/opt/arsinlocalshare/core/config.py" \
  "${ROOT_DIR}/files/opt/arsinlocalshare/core/server.py" \
  "${ROOT_DIR}/files/opt/arsinlocalshare/core/retro.py" \
  "${ROOT_DIR}/files/opt/arsinlocalshare/core/qr_mini.py"
echo "  OK: All Python files compiled cleanly"

echo "=== Checking JSON files ==="
jq empty "${ROOT_DIR}/files/usr/share/luci/menu.d/luci-app-arsin-hub.json"
echo "  OK: LuCI menu JSON valid"
