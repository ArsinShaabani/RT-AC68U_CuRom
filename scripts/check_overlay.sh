#!/usr/bin/env bash
# RT-AC68U_CuRom v2.0 — Comprehensive Overlay Syntax, Security & Brick-Safety Validator
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "=== 1. Checking bash build script ==="
bash -n "${ROOT_DIR}/scripts/build.sh"
echo "  OK: scripts/build.sh"

echo "=== 2. Checking OpenWrt POSIX sh scripts ==="
for f in \
  "${ROOT_DIR}/files/etc/init.d/arsinlocalshare" \
  "${ROOT_DIR}/files/etc/init.d/arsin-safeboot" \
  "${ROOT_DIR}/files/etc/uci-defaults/zz-90-arsin-system" \
  "${ROOT_DIR}/files/etc/uci-defaults/zz-91-arsin-network-vpn" \
  "${ROOT_DIR}/files/etc/uci-defaults/zz-92-arsin-services" \
  "${ROOT_DIR}/files/etc/uci-defaults/zz-93-arsin-wifi" \
  "${ROOT_DIR}/files/etc/hotplug.d/block/90-arsin-usb" \
  "${ROOT_DIR}/files/usr/bin/arsin-ctl" \
  "${ROOT_DIR}/files/usr/bin/arsin-pxe-mount" \
  "${ROOT_DIR}/files/usr/lib/arsin-common.sh" \
  "${ROOT_DIR}/files/www/arsinhub/cgi-bin/status.sh" \
  "${ROOT_DIR}/files/www/arcade/cgi-bin/roms.sh" \
  "${ROOT_DIR}/files/www/pxe/cgi-bin/boot.ipxe" \
  "${ROOT_DIR}/files/www/pxe/cgi-bin/winpe-script.sh" \
  "${ROOT_DIR}/files/www/pxe/cgi-bin/status.sh"; do
  sh -n "$f"
  echo "  OK: ${f#${ROOT_DIR}/}"
done

echo "=== 3. Checking Python files (without polluting files/ with __pycache__) ==="
PYTHONDONTWRITEBYTECODE=1 python3 -c "
import py_compile, tempfile, os
root = '${ROOT_DIR}/files/opt/arsinlocalshare'
files = [
  'arsinlocalshare_daemon.py',
  'core/config.py',
  'core/server.py',
  'core/retro.py',
  'core/qr_mini.py',
]
for rel in files:
  with tempfile.NamedTemporaryFile(suffix='.pyc', delete=True) as tmp:
    py_compile.compile(os.path.join(root, rel), cfile=tmp.name, doraise=True)
print('  OK: All Python files compiled cleanly (zero bytecode pollution)')
"

echo "=== 4. Checking JSON files ==="
jq empty "${ROOT_DIR}/files/usr/share/luci/menu.d/luci-app-arsin-hub.json"
echo "  OK: LuCI menu JSON valid"

echo "=== 5. Brick-Safety & Regression Assertions ==="
# 5a. Ensure no __pycache__ or *.pyc inside files/
if find "${ROOT_DIR}/files" \( -name "__pycache__" -o -name "*.pyc" \) | grep -q .; then
  echo "FAIL: Found __pycache__ or *.pyc inside files/!" >&2
  exit 1
fi
echo "  OK: No __pycache__/*.pyc in files/"

# 5b. Ensure vsftpd.conf uses valid OpenWrt directives (ftpd_banner + allow_writeable_chroot)
if grep -q '^ftp_banner=' "${ROOT_DIR}/files/etc/vsftpd.conf"; then
  echo "FAIL: Invalid directive ftp_banner in vsftpd.conf (must be ftpd_banner)!" >&2
  exit 1
fi
grep -q '^ftpd_banner=' "${ROOT_DIR}/files/etc/vsftpd.conf"
grep -q '^allow_writeable_chroot=YES' "${ROOT_DIR}/files/etc/vsftpd.conf"
grep -q '^check_shell=NO' "${ROOT_DIR}/files/etc/vsftpd.conf"
echo "  OK: vsftpd.conf directives verified"

# 5c. Ensure flow_offloading is disabled for PassWall2 TProxy compatibility
grep -q "flow_offloading='0'" "${ROOT_DIR}/files/etc/uci-defaults/zz-91-arsin-network-vpn"
echo "  OK: flow_offloading=0 verified for PassWall2 TProxy"

# 5d. Ensure UCI defaults NEVER touch bootloader/mtd/nvram or break LAN IP
if grep -rnE '(mtd write|flash_erase|nvram (set|commit|erase)|network\.lan\.ipaddr=)' "${ROOT_DIR}/files/etc/uci-defaults/"; then
  echo "FAIL: Dangerous mtd/nvram/LAN-altering command found in uci-defaults!" >&2
  exit 1
fi
echo "  OK: Zero mtd/nvram/LAN-lockout mutations in uci-defaults"

# 5e. Ensure built-in PXE bootloaders exist (BIOS + UEFI + wimboot)
for b in undionly.kpxe snponly.efi snponly-i386.efi wimboot; do
  test -s "${ROOT_DIR}/files/srv/tftp/${b}"
done
echo "  OK: Built-in iPXE BIOS/UEFI + wimboot bootloaders verified"

echo "=== ALL CHECKS PASSED ==="
