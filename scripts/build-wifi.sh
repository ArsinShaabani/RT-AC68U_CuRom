#!/usr/bin/env bash
# RT-AC68U_CuRom v3.0.0 — Wi-Fi Edition Builder
# Compiles OpenWrt main + PR #26717 (Linux 6.18 + kmod-b43-next Dual-Band 2.4GHz & 5GHz VHT80 Wi-Fi)
# with PassWall2 (FA) + Xray + sing-box + WireGuard + OpenVPN + ArsinLocalShare + ArsinArcade + NAS
set -euo pipefail

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

CUROM_VER="${CUROM_VER:-4.5.0-WiFi-PXE-Pro}"
PR_NUM="${PR_NUM:-26717}"
JOBS="${JOBS:-$(nproc)}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OPENWRT_DIR="${OPENWRT_DIR:-${ROOT_DIR}/build-wifi/openwrt}"
DIST_DIR="${ROOT_DIR}/dist-wifi"

mkdir -p "$(dirname "${OPENWRT_DIR}")" "${DIST_DIR}"

echo "================================================================="
echo "  RT-AC68U_CuRom v${CUROM_VER} — OpenWrt PR #${PR_NUM} (b43-next Wi-Fi)"
echo "  Jobs: ${JOBS} | OpenWrt Tree: ${OPENWRT_DIR}"
echo "================================================================="

# 1. Fetch OpenWrt PR #26717 (Linux 6.18 + b43-next + BCM4360 SPROM Rev 11)
if [ ! -d "${OPENWRT_DIR}/.git" ]; then
  mkdir -p "${OPENWRT_DIR}"
  git -C "${OPENWRT_DIR}" init
  git -C "${OPENWRT_DIR}" remote add origin https://github.com/openwrt/openwrt.git
fi

echo "[1/6] Fetching OpenWrt PR #${PR_NUM} (b43-next AC-PHY Wi-Fi)..."
git -C "${OPENWRT_DIR}" fetch --depth 100 origin "pull/${PR_NUM}/head"
git -C "${OPENWRT_DIR}" checkout -f FETCH_HEAD
git -C "${OPENWRT_DIR}" log -n 5 --oneline

# 2. Configure PassWall2 feeds cleanly (drop unused video feed) + clone Argon theme into package/
echo "[2/6] Configuring feeds (PassWall2 + PassWall-Packages) and Argon theme..."
cd "${OPENWRT_DIR}"
grep -v '^src-git video ' feeds.conf.default > feeds.conf
grep -q "passwall_packages" feeds.conf || echo "src-git passwall_packages https://github.com/Openwrt-Passwall/openwrt-passwall-packages.git;main" >> feeds.conf
grep -q "passwall2" feeds.conf || echo "src-git passwall2 https://github.com/Openwrt-Passwall/openwrt-passwall2.git;main" >> feeds.conf

rm -rf package/luci-theme-argon package/luci-app-argon-config
git clone --depth 1 -b master https://github.com/jerrykuku/luci-theme-argon.git package/luci-theme-argon
git clone --depth 1 -b master https://github.com/jerrykuku/luci-app-argon-config.git package/luci-app-argon-config

./scripts/feeds update -a
./scripts/feeds install -a
./scripts/feeds install -a -p passwall_packages -f
./scripts/feeds install -a -p passwall2 -f

# 3. Stage clean CuRom rootfs overlay (zero __pycache__, strict LF, exact Unix perms)
echo "[3/6] Staging RT-AC68U_CuRom overlay into ${OPENWRT_DIR}/files..."
rm -rf "${OPENWRT_DIR}/files"
cp -a "${ROOT_DIR}/files" "${OPENWRT_DIR}/files"
find "${OPENWRT_DIR}/files" -name "__pycache__" -prune -exec rm -rf {} +
find "${OPENWRT_DIR}/files" -name "*.pyc" -delete

find "${OPENWRT_DIR}/files/etc" "${OPENWRT_DIR}/files/usr/bin" "${OPENWRT_DIR}/files/usr/lib" \
     "${OPENWRT_DIR}/files/www/arsinhub/cgi-bin" "${OPENWRT_DIR}/files/www/arcade/cgi-bin" \
     "${OPENWRT_DIR}/files/www/pxe/cgi-bin" "${OPENWRT_DIR}/files/opt/arsinlocalshare" \
  -type f \( -name "*.sh" -o -name "*.py" -o -name "*.conf" -o -name "*.template" -o -name "*.ipxe" -o -path "*/uci-defaults/*" -o -path "*/init.d/*" -o -path "*/hotplug.d/*" -o -name "arsin-ctl" -o -name "arsin-pxe-mount" -o -name "arsin-backup" \) \
  -exec sed -i 's/\r$//' {} +

chmod 0755 \
  "${OPENWRT_DIR}/files/etc/init.d/arsinlocalshare" \
  "${OPENWRT_DIR}/files/etc/init.d/arsin-safeboot" \
  "${OPENWRT_DIR}/files/etc/uci-defaults/zz-90-arsin-system" \
  "${OPENWRT_DIR}/files/etc/uci-defaults/zz-91-arsin-network-vpn" \
  "${OPENWRT_DIR}/files/etc/uci-defaults/zz-92-arsin-services" \
  "${OPENWRT_DIR}/files/etc/uci-defaults/zz-93-arsin-wifi" \
  "${OPENWRT_DIR}/files/etc/hotplug.d/block/90-arsin-usb" \
  "${OPENWRT_DIR}/files/usr/bin/arsin-ctl" \
  "${OPENWRT_DIR}/files/usr/bin/arsin-pxe-mount" \
  "${OPENWRT_DIR}/files/usr/bin/arsin-backup" \
  "${OPENWRT_DIR}/files/opt/arsinlocalshare/arsinlocalshare_daemon.py" \
  "${OPENWRT_DIR}/files/www/arsinhub/cgi-bin/status.sh" \
  "${OPENWRT_DIR}/files/www/arsinhub/cgi-bin/backup.sh" \
  "${OPENWRT_DIR}/files/www/arcade/cgi-bin/roms.sh" \
  "${OPENWRT_DIR}/files/www/pxe/cgi-bin/boot.ipxe" \
  "${OPENWRT_DIR}/files/www/pxe/cgi-bin/winpe-script.sh" \
  "${OPENWRT_DIR}/files/www/pxe/cgi-bin/status.sh"

# 4. Apply .config seed & verify critical Wi-Fi + VPN symbols
echo "[4/6] Applying config/wifi-b43next.seed and running make defconfig..."
cp -f "${ROOT_DIR}/config/wifi-b43next.seed" .config
make defconfig

for sym in \
  "CONFIG_TARGET_bcm53xx_generic_DEVICE_asus_rt-ac68u=y" \
  "CONFIG_PACKAGE_kmod-b43-next=y" \
  "CONFIG_PACKAGE_b43-firmware-784-ac=y" \
  "CONFIG_PACKAGE_wpad-basic-mbedtls=y" \
  "CONFIG_PACKAGE_luci-theme-argon=y" \
  "CONFIG_PACKAGE_luci-app-passwall2=y" \
  "CONFIG_PACKAGE_xray-core=y" \
  "CONFIG_PACKAGE_sing-box=y" \
  "CONFIG_PACKAGE_python3-light=y" \
  "CONFIG_PACKAGE_samba4-server=y" \
  "CONFIG_PACKAGE_samba4-utils=y" \
  "CONFIG_PACKAGE_nfs-kernel-server=y" \
  "CONFIG_PACKAGE_kmod-fs-nfsd=y" \
  "CONFIG_PACKAGE_kmod-loop=y" \
  "CONFIG_PACKAGE_kmod-fs-isofs=y" \
  "CONFIG_PACKAGE_kmod-fs-udf=y" \
  "CONFIG_PACKAGE_losetup=y" \
  "CONFIG_PACKAGE_mount-utils=y"; do
  if ! grep -q "^${sym}$" .config; then
    echo "FATAL: Required config symbol missing after defconfig: ${sym}" >&2
    exit 1
  fi
  echo "  [CFG OK] ${sym}"
done

# 5. Download sources & compile with all CPU cores
echo "[5/6] Downloading sources & compiling OpenWrt Linux 6.18 + b43-next (-j${JOBS})..."
make download -j"${JOBS}"
if ! make -j"${JOBS}"; then
  echo "Parallel build hit an error — retrying single-threaded with V=s to show exact failure..." >&2
  make -j1 V=s
fi

# 6. Locate, verify brick-safety & export TRX
echo "[6/6] Verifying TRX header, RT-AC68U product ID, and NAND safety..."
OUT_TRX="$(find bin/targets/bcm53xx/generic -maxdepth 1 -name '*asus_rt-ac68u*squashfs*.trx' | head -n 1)"
if [ -z "${OUT_TRX}" ] || [ ! -f "${OUT_TRX}" ]; then
  echo "FATAL: Built TRX not found!" >&2
  ls -la bin/targets/bcm53xx/generic/
  exit 1
fi

FINAL_TRX="${DIST_DIR}/RT-AC68U_CuRom-v${CUROM_VER}-b43next-Linux6.18-full.trx"
cp -f "${OUT_TRX}" "${FINAL_TRX}"
OUT_MF="$(find bin/targets/bcm53xx/generic -maxdepth 1 -name '*.manifest' | head -n 1 || true)"
[ -n "${OUT_MF}" ] && cp -f "${OUT_MF}" "${DIST_DIR}/manifest-v${CUROM_VER}.txt"

BYTES="$(stat -c%s "${FINAL_TRX}")"
MB="$(awk "BEGIN {printf \"%.2f\", ${BYTES}/1048576}")"
MAGIC="$(dd if="${FINAL_TRX}" bs=4 count=1 2>/dev/null | tr -cd '[:print:]')"
TRAILER="$(tail -c 64 "${FINAL_TRX}" | tr -cd '[:print:]')"

if [ "${MAGIC}" != "HDR0" ]; then
  echo "FATAL: Invalid TRX magic '${MAGIC}'" >&2; exit 1
fi
if ! echo "${TRAILER}" | grep -q "RT-AC68U"; then
  echo "FATAL: Missing RT-AC68U product ID trailer" >&2; exit 1
fi
if [ "${BYTES}" -ge 94371840 ]; then
  echo "FATAL: TRX (${MB} MB) exceeds 90 MB NAND safety ceiling!" >&2; exit 1
fi

pushd "${DIST_DIR}" >/dev/null
sha256sum "$(basename "${FINAL_TRX}")" > "sha256sums-v${CUROM_VER}.txt"
cat "sha256sums-v${CUROM_VER}.txt"
popd >/dev/null

echo "================================================================="
echo "  [SAFETY VERIFIED] $(basename "${FINAL_TRX}") (${MB} MB)"
echo "  Magic=${MAGIC} | ProductID=RT-AC68U | Dual-Band b43-next Wi-Fi!"
echo "================================================================="
