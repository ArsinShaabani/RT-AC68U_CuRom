#!/usr/bin/env bash
# RT-AC68U_CuRom — Reproducible OpenWrt 24.10.8 Custom Firmware Builder
# Usage: ./scripts/build.sh [full|lite32m|all]
set -euo pipefail

# Ensure clean Linux PATH (prevents WSL2 Windows PATH entries with spaces breaking OpenWrt find -execdir)
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

OPENWRT_VER="${OPENWRT_VER:-24.10.8}"
TARGET="bcm53xx"
SUBTARGET="generic"
PROFILE="asus_rt-ac68u"
ARCH="arm_cortex-a9"
VARIANT="${1:-all}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${ROOT_DIR}/build"
DIST_DIR="${ROOT_DIR}/dist"
IB_NAME="openwrt-imagebuilder-${OPENWRT_VER}-${TARGET}-${SUBTARGET}.Linux-x86_64"
IB_URL="https://downloads.openwrt.org/releases/${OPENWRT_VER}/targets/${TARGET}/${SUBTARGET}/${IB_NAME}.tar.zst"
IB_DIR="${BUILD_DIR}/${IB_NAME}"

mkdir -p "${BUILD_DIR}" "${DIST_DIR}"

echo "============================================================"
echo "  RT-AC68U_CuRom Builder — OpenWrt ${OPENWRT_VER} (${VARIANT})"
echo "============================================================"

# 1. Download & extract OpenWrt ImageBuilder
if [ ! -d "${IB_DIR}" ]; then
  echo "[1/5] Downloading OpenWrt ImageBuilder ${OPENWRT_VER}..."
  curl -fL --retry 3 -o "${BUILD_DIR}/${IB_NAME}.tar.zst" "${IB_URL}"
  tar --zstd -xf "${BUILD_DIR}/${IB_NAME}.tar.zst" -C "${BUILD_DIR}"
fi

# 2. Fetch PassWall2 (with Persian i18n + arm_cortex-a9 cores) & Argon Theme IPKs
CUSTOM_IPK_DIR="${BUILD_DIR}/custom_ipks"
mkdir -p "${CUSTOM_IPK_DIR}"

fetch_gh_release_assets() {
  local repo="$1"
  curl -fsSL -H "Accept: application/vnd.github+json" \
    ${GITHUB_TOKEN:+-H "Authorization: Bearer ${GITHUB_TOKEN}"} \
    "https://api.github.com/repos/${repo}/releases/latest"
}

if [ ! -f "${CUSTOM_IPK_DIR}/.fetched" ]; then
  echo "[2/5] Fetching PassWall2 + Persian UI + Xray/sing-box + Argon Theme IPKs..."
  PW2_JSON="$(fetch_gh_release_assets "Openwrt-Passwall/openwrt-passwall2")"

  PW2_APP_URL="$(echo "${PW2_JSON}" | jq -r '.assets[] | select(.name | test("^luci-app-passwall2_.*_all\\.ipk$")) | .browser_download_url' | head -n 1)"
  PW2_FA_URL="$(echo "${PW2_JSON}" | jq -r '.assets[] | select(.name | test("^luci-i18n-passwall2-fa_.*_all\\.ipk$")) | .browser_download_url' | head -n 1)"
  PW2_ZIP_URL="$(echo "${PW2_JSON}" | jq -r ".assets[] | select(.name == \"packages_ipk_${ARCH}.zip\") | .browser_download_url" | head -n 1)"

  echo "  -> PassWall2 UI: ${PW2_APP_URL}"
  curl -fL --retry 3 -o "${CUSTOM_IPK_DIR}/luci-app-passwall2.ipk" "${PW2_APP_URL}"
  if [ -n "${PW2_FA_URL}" ] && [ "${PW2_FA_URL}" != "null" ]; then
    echo "  -> PassWall2 Persian (fa): ${PW2_FA_URL}"
    curl -fL --retry 3 -o "${CUSTOM_IPK_DIR}/luci-i18n-passwall2-fa.ipk" "${PW2_FA_URL}"
  fi

  echo "  -> PassWall2 ${ARCH} packages zip: ${PW2_ZIP_URL}"
  curl -fL --retry 3 -o "${BUILD_DIR}/pw2_pkgs.zip" "${PW2_ZIP_URL}"
  mkdir -p "${BUILD_DIR}/pw2_unzipped"
  unzip -oq "${BUILD_DIR}/pw2_pkgs.zip" -d "${BUILD_DIR}/pw2_unzipped"

  # Copy essential PassWall2 dependency & core IPKs
  for pattern in "geoview_*.ipk" "v2ray-geoip_*.ipk" "v2ray-geosite_*.ipk" "chinadns-ng_*.ipk" "tcping_*.ipk" "xray-core_*.ipk" "sing-box_*.ipk"; do
    find "${BUILD_DIR}/pw2_unzipped" -name "${pattern}" -exec cp -f {} "${CUSTOM_IPK_DIR}/" \;
  done

  # Fetch Argon modern LuCI theme
  ARGON_JSON="$(fetch_gh_release_assets "jerrykuku/luci-theme-argon")"
  ARGON_THEME_URL="$(echo "${ARGON_JSON}" | jq -r '.assets[] | select(.name | test("^luci-theme-argon_.*_all\\.ipk$")) | .browser_download_url' | head -n 1)"
  ARGON_CFG_URL="$(echo "${ARGON_JSON}" | jq -r '.assets[] | select(.name | test("^luci-app-argon-config_.*_all\\.ipk$")) | .browser_download_url' | head -n 1)"
  if [ -n "${ARGON_THEME_URL}" ] && [ "${ARGON_THEME_URL}" != "null" ]; then
    echo "  -> Argon Theme: ${ARGON_THEME_URL}"
    curl -fL --retry 3 -o "${CUSTOM_IPK_DIR}/luci-theme-argon.ipk" "${ARGON_THEME_URL}"
  fi
  if [ -n "${ARGON_CFG_URL}" ] && [ "${ARGON_CFG_URL}" != "null" ]; then
    echo "  -> Argon Config: ${ARGON_CFG_URL}"
    curl -fL --retry 3 -o "${CUSTOM_IPK_DIR}/luci-app-argon-config.ipk" "${ARGON_CFG_URL}"
  fi

  touch "${CUSTOM_IPK_DIR}/.fetched"
fi

# 3. Prepare clean rootfs overlay with proper Unix permissions & LF endings
OVERLAY_DIR="${BUILD_DIR}/overlay_files"
rm -rf "${OVERLAY_DIR}"
cp -a "${ROOT_DIR}/files" "${OVERLAY_DIR}"

echo "[3/5] Normalizing line endings and executable permissions in overlay..."
find "${OVERLAY_DIR}/etc" "${OVERLAY_DIR}/usr/bin" "${OVERLAY_DIR}/www/arsinhub/cgi-bin" "${OVERLAY_DIR}/www/arcade/cgi-bin" "${OVERLAY_DIR}/opt/arsinlocalshare" \
  -type f \( -name "*.sh" -o -name "*.py" -o -name "*.conf" -o -path "*/uci-defaults/*" -o -path "*/init.d/*" -o -path "*/hotplug.d/*" -o -name "arsin-ctl" \) \
  -exec sed -i 's/\r$//' {} +

chmod 0755 \
  "${OVERLAY_DIR}/etc/init.d/arsinlocalshare" \
  "${OVERLAY_DIR}/etc/uci-defaults/90-arsin-system" \
  "${OVERLAY_DIR}/etc/uci-defaults/91-arsin-network-vpn" \
  "${OVERLAY_DIR}/etc/uci-defaults/92-arsin-services" \
  "${OVERLAY_DIR}/etc/hotplug.d/block/90-arsin-usb" \
  "${OVERLAY_DIR}/usr/bin/arsin-ctl" \
  "${OVERLAY_DIR}/opt/arsinlocalshare/arsinlocalshare_daemon.py" \
  "${OVERLAY_DIR}/www/arsinhub/cgi-bin/status.sh" \
  "${OVERLAY_DIR}/www/arcade/cgi-bin/roms.sh"

# 4. Package lists
BASE_PACKAGES=(
  # Core LuCI & Modern Argon Theme
  luci luci-ssl uhttpd uhttpd-mod-ubus luci-compat luci-lua-runtime
  luci-theme-argon luci-app-argon-config
  # Replace dnsmasq with dnsmasq-full (required for nftset/ipset/PassWall2/AdBlock)
  -dnsmasq dnsmasq-full
  # VPN & Unfiltered Internet (PassWall2 + Xray + WireGuard + OpenVPN)
  kmod-nft-tproxy kmod-nft-socket kmod-tun kmod-wireguard
  luci-app-passwall2 luci-i18n-passwall2-fa
  xray-core chinadns-ng geoview v2ray-geoip v2ray-geosite tcping
  wireguard-tools luci-proto-wireguard
  openvpn-openssl luci-app-openvpn
  # Python3 stdlib runtime for ArsinLocalShare v2.2 Router Edition
  python3-light python3-base python3-urllib python3-email python3-codecs
  python3-openssl python3-logging python3-uuid python3-decimal python3-ctypes
  # LAN File Sharing & Media Protocols (SMB4, FTP, DLNA, SFTP)
  samba4-server luci-app-samba4
  vsftpd
  minidlna luci-app-minidlna
  openssh-sftp-server
  # Power-User Extras (Aria2+AriaNg, TTYD, AdBlock, WoL, SQM, Bandwidth, UPnP, DDNS)
  aria2 luci-app-aria2 ariang
  ttyd luci-app-ttyd
  adblock luci-app-adblock
  etherwake luci-app-wol
  luci-app-sqm
  nlbwmon luci-app-nlbwmon
  luci-app-upnp
  ddns-scripts luci-app-ddns
  # USB 3.0 / 2.0 Storage, Filesystems & ZRAM Compressed Swap
  block-mount blkid swap-utils hd-idle zram-swap kmod-zram
  kmod-usb2 kmod-usb3 kmod-usb-storage kmod-usb-storage-uas kmod-usb-storage-extras
  kmod-fs-ext4 kmod-fs-exfat kmod-fs-ntfs3 kmod-fs-vfat
  kmod-nls-utf8 kmod-nls-cp437 kmod-nls-iso8859-1
  # USB Wi-Fi Dongles & 4G/5G Phone/Modem USB Tethering
  wpad-basic-mbedtls
  kmod-usb-net-rndis kmod-usb-net-cdc-ether kmod-usb-net-qmi-wwan
  kmod-mt7601u kmod-mt76x2u kmod-rt2800-usb kmod-ath9k-htc kmod-rtl8xxxu
  # Utilities
  curl ca-bundle ca-certificates unzip jq nano htop procps-ng-pgrep
)

build_variant() {
  local mode="$1"
  local pkg_list=("${BASE_PACKAGES[@]}")

  # Stage custom IPKs into ImageBuilder/packages
  rm -f "${IB_DIR}/packages/"*.ipk
  cp -f "${CUSTOM_IPK_DIR}/"*.ipk "${IB_DIR}/packages/"

  if [ "${mode}" = "full" ]; then
    pkg_list+=(sing-box)
    echo "[4/5] Building FULL variant (Xray + sing-box + PassWall2 + All Services)..."
  elif [ "${mode}" = "lite32m" ]; then
    # Remove sing-box IPK from staging to keep TRX lighter for CFE recovery flashing
    rm -f "${IB_DIR}/packages/sing-box_"*.ipk
    echo "[4/5] Building LITE variant (Xray + PassWall2 + All Services, without sing-box)..."
  else
    echo "Unknown variant: ${mode}" >&2
    exit 1
  fi

  pushd "${IB_DIR}" >/dev/null
  make image \
    PROFILE="${PROFILE}" \
    PACKAGES="${pkg_list[*]}" \
    FILES="${OVERLAY_DIR}" \
    EXTRA_IMAGE_NAME="curom-${mode}"
  popd >/dev/null

  local out_trx
  out_trx="$(find "${IB_DIR}/bin/targets/${TARGET}/${SUBTARGET}" -maxdepth 1 -name "*curom-${mode}*${PROFILE}*.trx" | head -n 1)"
  if [ -z "${out_trx}" ] || [ ! -f "${out_trx}" ]; then
    echo "ERROR: Built TRX image not found for variant ${mode}!" >&2
    ls -la "${IB_DIR}/bin/targets/${TARGET}/${SUBTARGET}"
    exit 1
  fi

  local final_name="RT-AC68U_CuRom-v1.0.0-OpenWrt-${OPENWRT_VER}-${mode}.trx"
  cp -f "${out_trx}" "${DIST_DIR}/${final_name}"
  local manifest_file
  manifest_file="$(find "${IB_DIR}/bin/targets/${TARGET}/${SUBTARGET}" -maxdepth 1 -name "*curom-${mode}*.manifest" | head -n 1 || true)"
  [ -n "${manifest_file}" ] && cp -f "${manifest_file}" "${DIST_DIR}/manifest-${mode}.txt"

  local bytes mb
  bytes="$(stat -c%s "${DIST_DIR}/${final_name}")"
  mb="$(awk "BEGIN {printf \"%.2f\", ${bytes}/1048576}")"
  echo "  => SUCCESS: ${final_name} (${mb} MB / ${bytes} bytes)"
}

if [ "${VARIANT}" = "all" ]; then
  build_variant "full"
  build_variant "lite32m"
else
  build_variant "${VARIANT}"
fi

echo "[5/5] Generating SHA256 checksums..."
pushd "${DIST_DIR}" >/dev/null
sha256sum *.trx > sha256sums.txt
cat sha256sums.txt
ls -lh
popd >/dev/null

echo "============================================================"
echo "  Build completed successfully! Artifacts in: ${DIST_DIR}"
echo "============================================================"
