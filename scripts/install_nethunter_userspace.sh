#!/usr/bin/env bash
# Deploy and verify KernelSU-Next Manager, official Kali NetHunter APKs,
# Kali ARM64 minimal chroot, persistent root profiles, and live USB ConfigFS
# gadget verification on a booted C17S running the Project Black Boxx kernel.
#
# Usage:
#   ./scripts/install_nethunter_userspace.sh [extra_root_pkg ...]
# Example:
#   ./scripts/install_nethunter_userspace.sh me.zhanghai.android.files
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
WORK_DIR="${WORK_DIR:-$(pwd)/nethunter_downloads}"
mkdir -p "${WORK_DIR}"

EXTRA_ROOT_PKGS=("$@")

# Bundled Project Black Boxx UAPI-6 KernelSU-Next Manager APK (matched to kernel KSU_NEXT_MANAGER_SIZE/HASH)
KSUN_APK_PATH="${REPO_ROOT}/prebuilt/userspace/KernelSU_Next_v3.4.2-405-gb810f4c6_33760-release.apk"
KSUN_SHA256="4c1ffba3a072d180ed1cadaaf42991b56aeb8959b0c373616cd1102c457b4ba8"

NH_REPO="https://store.nethunter.com/repo"
declare -A NH_APKS=(
  ["com.offsec.nethunter_2026100700.apk"]="8bd29db16a06f22c3ef341849bd13b73338d0be1f4f8a75bab5d50b0fbf52f10"
  ["com.offsec.nhterm_2026010400.apk"]="f190aa87e05c5a8473644cd1bed471d4427d2ba9d30b2e50c83a5eacaa3d54d5"
  ["com.offsec.nethunter.kex_11525001.apk"]="768dc86613f9a8b46b09ee37ba303806283497487dc029d79226bd0a09886b4f"
  ["com.offsec.nethunter.store_2019030201.apk"]="54661b4f326c65cd6037186dc7a503b2473a3b011ca0913244b13b056ac0c06e"
)

ROOTFS_URL="https://kali.download/nethunter-images/current/rootfs/kali-nethunter-rootfs-minimal-arm64.tar.xz"
ROOTFS_XZ="kali-nethunter-rootfs-minimal-arm64.tar.xz"
ROOTFS_SHA256="96aeced81a857a987715a14417af05c2934e3e19052d6151c398a1c215448b60"

echo "[1/6] Checking ADB device & enabling adb root..."
adb wait-for-device
adb root
adb wait-for-device

echo "[2/6] Verifying bundled UAPI-6 KernelSU-Next Manager & downloading NetHunter APKs / rootfs..."
if [[ ! -f "${KSUN_APK_PATH}" ]]; then
  echo "ERROR: Bundled KernelSU-Next Manager APK missing: ${KSUN_APK_PATH}" >&2
  exit 1
fi
echo "${KSUN_SHA256}  ${KSUN_APK_PATH}" | sha256sum -c -

for apk in "${!NH_APKS[@]}"; do
  if [[ ! -f "${WORK_DIR}/${apk}" ]]; then
    curl -fSL -o "${WORK_DIR}/${apk}" "${NH_REPO}/${apk}"
  fi
  echo "${NH_APKS[$apk]}  ${WORK_DIR}/${apk}" | sha256sum -c -
done

if [[ ! -f "${WORK_DIR}/${ROOTFS_XZ}" ]]; then
  curl -fSL -o "${WORK_DIR}/${ROOTFS_XZ}" "${ROOTFS_URL}"
fi
echo "${ROOTFS_SHA256}  ${WORK_DIR}/${ROOTFS_XZ}" | sha256sum -c -

echo "[3/6] Installing KernelSU-Next Manager & Kali NetHunter APKs..."
if ! adb install -r "${KSUN_APK_PATH}"; then
  echo "  Existing com.rifsxd.ksunext uses a different signing key; replacing APK (preserving /data/adb/ksu)..."
  adb uninstall com.rifsxd.ksunext || true
  adb install "${KSUN_APK_PATH}"
fi
for apk in "${!NH_APKS[@]}"; do
  adb install -r "${WORK_DIR}/${apk}"
done

adb shell "pm grant com.offsec.nethunter android.permission.READ_EXTERNAL_STORAGE 2>/dev/null || true"
adb shell "pm grant com.offsec.nethunter android.permission.WRITE_EXTERNAL_STORAGE 2>/dev/null || true"
adb shell "pm grant com.offsec.nhterm android.permission.READ_EXTERNAL_STORAGE 2>/dev/null || true"
adb shell "pm grant com.offsec.nhterm android.permission.WRITE_EXTERNAL_STORAGE 2>/dev/null || true"

echo "[4/6] Installing ksud and granting persistent KernelSU-Next root profiles..."
adb shell '
  set -e
  KSUD=$(ls /data/app/com.rifsxd.ksunext-*/lib/arm64/libksud.so)
  "$KSUD" install
'

ROOT_PKGS=("com.offsec.nethunter" "com.offsec.nhterm" "${EXTRA_ROOT_PKGS[@]}")
for pkg in "${ROOT_PKGS[@]}"; do
  uid="$(adb shell "awk -v p='${pkg}' '\$1==p {print \$2; exit}' /data/system/packages.list" | tr -d '\r\n')"
  if [[ -z "${uid}" ]]; then
    echo "  WARN: package ${pkg} not found in packages.list; skipping."
    continue
  fi
  echo "  Granting persistent KernelSU-Next root to ${pkg} (UID ${uid})..."
  adb shell "/data/adb/ksud profile set -" <<EOF
{
  "key": "${pkg}",
  "uid": ${uid},
  "allow_su": true,
  "root": {
    "use_default": true,
    "uid": 0,
    "gid": 0,
    "groups": [],
    "capabilities": [],
    "selinux_domain": "u:r:su:s0",
    "namespace": "inherited",
    "flags": []
  }
}
EOF
done

echo "[5/6] Deploying Kali ARM64 minimal chroot to /data/local/nhsystem/kali-arm64..."
TMP_GZ="${WORK_DIR}/kali-arm64.tar.gz"
xzcat "${WORK_DIR}/${ROOTFS_XZ}" | gzip -1 > "${TMP_GZ}"
adb shell "mkdir -p /data/local/nhsystem"
adb push "${TMP_GZ}" /data/local/nhsystem/kali-arm64.tar.gz
rm -f "${TMP_GZ}"
adb shell "cd /data/local/nhsystem && rm -rf kali-arm64 && tar -xzf kali-arm64.tar.gz && rm -f kali-arm64.tar.gz && ln -sfn kali-arm64 /data/local/nhsystem/kalifs"

echo "[6/6] Running live hardware verification (modules, allowlist, USB ConfigFS, chroot)..."
adb shell '
  set -e
  uname -a
  lsmod
  ls -la /data/adb/ksu/.allowlist
  for fn in hid.nh_test mass_storage.nh_test ecm.nh_test rndis.nh_test acm.nh_test; do
    mkdir -p /config/usb_gadget/g1/functions/$fn
    rmdir /config/usb_gadget/g1/functions/$fn
  done
  K=/data/local/nhsystem/kali-arm64
  mount -t proc proc $K/proc
  mount -t sysfs sysfs $K/sys
  mount -o bind /dev $K/dev
  mkdir -p $K/dev/pts
  mount -t devpts devpts $K/dev/pts
  chroot $K /usr/bin/env -i HOME=/root PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin /bin/bash -c "grep PRETTY_NAME /etc/os-release; uname -m; id"
  umount $K/dev/pts $K/dev $K/sys $K/proc
  echo "PROJECT_BLACK_BOXX_VERIFY_OK"
'
