#!/usr/bin/env bash
# Stage the Project Black Boxx prebuilt NetHunter + KernelSU-Next kernel package
# into a clean LOKMAT APPLLP 5 MAX (C17S) AOSP 10 build tree.
#
# Usage:
#   ./scripts/stage_prebuilt_into_aosp10.sh /path/to/aosp10
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
AOSP10_DIR="${1:-}"

if [[ -z "${AOSP10_DIR}" || ! -d "${AOSP10_DIR}/device/lokmat/c17s" ]]; then
  echo "Usage: $0 /path/to/aosp10"
  echo "Error: <aosp10>/device/lokmat/c17s not found."
  exit 1
fi

DEV_DIR="${AOSP10_DIR}/device/lokmat/c17s"
KERN_DST="${DEV_DIR}/prebuilts/kernel"
UEVENT_DST="${DEV_DIR}/rootdir/etc/ueventd.mt6765.rc"

echo "[1/4] Verifying Project Black Boxx package integrity..."
(cd "${REPO_ROOT}" && sha256sum -c SHA256SUMS --quiet)
echo "      SHA256SUMS OK."

echo "[2/4] Staging Image.gz-dtb, dtb.img, dtbo.img, and 5 signed connectivity .ko modules..."
mkdir -p "${KERN_DST}/modules"
cp -f "${REPO_ROOT}/prebuilt/kernel/Image.gz-dtb" "${KERN_DST}/Image.gz-dtb"
cp -f "${REPO_ROOT}/prebuilt/kernel/dtb.img" "${KERN_DST}/dtb.img"
cp -f "${REPO_ROOT}/prebuilt/kernel/dtbo.img" "${KERN_DST}/dtbo.img"
cp -f "${REPO_ROOT}/prebuilt/kernel/modules/"*.ko "${KERN_DST}/modules/"

echo "[3/4] Refreshing ${KERN_DST}/SHA256SUMS..."
(
  cd "${KERN_DST}"
  sha256sum Image.gz-dtb dtb.img dtbo.img modules/*.ko > SHA256SUMS
  sha256sum -c SHA256SUMS
)

echo "[4/4] Staging NetHunter ueventd.mt6765.rc..."
cp -f "${REPO_ROOT}/prebuilt/rootdir/ueventd.mt6765.rc" "${UEVENT_DST}"

cat <<EOF

Staging complete. Next steps:

1. Build matching boot, vendor, super, and vbmeta images in ${AOSP10_DIR}:
   cd "${AOSP10_DIR}"
   source build/envsetup.sh
   lunch aosp_c17s-userdebug
   m -j4 bootimage vendorimage superimage vbmetaimage

2. Flash via fastboot (NEVER use 'fastboot boot' for full Android 10 boot.img on MT6765 LK):
   adb reboot bootloader
   fastboot flash boot out/target/product/c17s/boot.img
   fastboot flash super out/target/product/c17s/super.img
   fastboot flash vbmeta out/target/product/c17s/vbmeta.img
   fastboot flash vbmeta_system out/target/product/c17s/vbmeta_system.img
   fastboot flash vbmeta_vendor out/target/product/c17s/vbmeta_vendor.img
   fastboot reboot

3. Once Android boots, run:
   ./scripts/install_nethunter_userspace.sh
EOF
