# Project Black Boxx — LOKMAT APPLLP 5 MAX (`C17S` / `MT6765`)

**Hardware-verified Kali NetHunter & KernelSU-Next security research, forensics, and penetration-testing kernel package for the LOKMAT APPLLP 5 MAX (`C17S` / `WP_C17S_PIX_TFT_D4`, MediaTek `MT6762V/WB` / `MT6765`, Linux `4.9.190+`, AOSP 10).**

This repository is a **standalone, complete add-on package** built strictly on top of the clean reference AOSP 10 kernel and device tree (`Beright1976/android-kernel-lokmat-mt6765`, branch `c17s-aosp10`, commit `cfc51813e`). The clean kernel repository remains completely untouched; everything required to upgrade a clean C17S AOSP 10 build into a full **KernelSU-Next + Kali NetHunter** platform lives here as one self-contained package.

---

## Package Contents

```text
Project-Black-Boxx/
├── prebuilt/
│   ├── kernel/
│   │   ├── Image.gz-dtb                  # Complete Linux 4.9.190+ KernelSU-Next + NetHunter kernel
│   │   ├── dtb.img                       # Matching C17S DTB
│   │   ├── dtbo.img                      # Matching C17S DTBO
│   │   └── modules/                      # ABI-matched, debug-stripped, RSA-4096 signed MediaTek .ko modules
│   │       ├── bt_drv.ko
│   │       ├── gps_drv.ko
│   │       ├── wlan_drv_gen4m.ko
│   │       ├── wmt_chrdev_wifi.ko
│   │       └── wmt_drv.ko
│   ├── rootdir/
│   │   └── ueventd.mt6765.rc             # NetHunter device node permissions (/dev/hidg*, ttyUSB*, ttyACM*, vhci, rfcomm*)
│   └── userspace/
│       └── KernelSU_Next_v3.4.2-405-gb810f4c6_33760-release.apk  # UAPI-6 Manager APK + arm64 ksud matched to kernel signature
├── configs/
│   ├── kernelsu.fragment                 # KernelSU-Next manual-hook Kconfig fragment
│   └── nethunter.fragment                # Kali NetHunter USB gadget, Wi-Fi, SDR, BT, UART, CAN, forensics fragment
├── patches/
│   ├── 0001-c17s-kernelsu-next-nethunter-hooks.patch   # Kernel manual hooks, Clang 9 ath9k & dt-bindings fixes
│   ├── 0002-kernelsu-next-linux-4.9-fixes.patch        # 3 upstream Linux 4.9 KernelSU-Next fixes (AVC, VFS, FBE keyring)
│   ├── 0003-mtk-gen4m-wext-fix.patch                   # MediaTek gen4m WEXT kalIoctl 8-arg fix
│   └── 0004-c17s-ksu-manager-uapi6-signature.patch     # KernelSU-Next v33760 / UAPI-6 Project Black Boxx Manager signature
├── scripts/
│   ├── stage_prebuilt_into_aosp10.sh     # One-step staging into clean AOSP 10 tree
│   └── install_nethunter_userspace.sh    # Automated APK, Kali ARM64 chroot, ksud profile, & live USB ConfigFS verification
├── docs/
│   └── ENGINEERING_WHITEPAPER.md         # Full architectural & debugging whitepaper
├── LICENSE                               # GPL-2.0-only
├── NOTICE                                # Component license & attribution map
├── CONTRIBUTING.md
└── SHA256SUMS                            # Cryptographic manifest of all repo files
```

---

## Hardware-Verified Capabilities

All features below are built directly into the kernel (`=y`) and verified live on physical C17S hardware (`MT6762V/WB`, 8× Cortex-A53, 6 GB RAM, 128 GB eMMC):

| Domain | Enabled Capabilities |
| :--- | :--- |
| **Root & Privilege Control** | **KernelSU-Next (`v3.4.2-c17s-uapi6`, `33760`, UAPI 6, manual hooks)** — kernel-space `su` (`u:r:ksu:s0`), bundled Project Black Boxx signed UAPI-6 Manager APK, persistent FBE `/data/adb/ksu/.allowlist`, `ksud` + `busybox` |
| **USB ConfigFS Gadgets (`musb-hdrc`)** | `hid` (BadUSB keyboard/mouse, `/dev/hidg*`), `mass_storage` (DriveDroid/ISO), `rndis`, `ecm`, `ecm_subset`, `eem`, `acm`, `serial`, `hidraw`, `uhid`, `hiddev` |
| **External USB Wi-Fi & Injection** | `mac80211`, `cfg80211`, `WEXT`, `ath9k_htc`, `carl9170`, `mt7601u`, `rt2800usb`, `rtl8187`, `rtl8xxxu`, `zd1211rw` |
| **Software-Defined Radio (SDR)** | `MEDIA_SDR_SUPPORT`, `DVB_RTL2832_SDR` (RTL-SDR), `USB_HACKRF`, `USB_AIRSPY`, `USB_MSI2500` |
| **Bluetooth & HCI** | `BT`, `RFCOMM_TTY`, `BNEP`, `HIDP`, `HCIBTUSB`, `HCIUART_H4`, `HCIVHCI` (`/dev/vhci` live) |
| **USB UART / Serial / Ethernet / CAN** | `USB_ACM`, `FTDI_SIO`, `CP210X`, `CH341`, `PL2303`, `OPTION`, `RTL8152`, `AX8817X`, `AX88179_178A`, `CDCETHER`, `CDC_NCM`, `SMSC95XX`, `CAN_RAW`, `CAN_BCM`, `CAN_GW`, `CAN_SLCAN`, `CAN_GS_USB` |
| **Networking & Forensics** | `NF_TABLES`, `BRIDGE`, `VLAN_8021Q`, `MACVLAN`, `VETH`, `TUN`, `PACKET_DIAG`, `ISO9660`, `UDF`, `NTFS`, `VFAT`, `SQUASHFS`, `BLK_DEV_LOOP`, `DM_CRYPT` |
| **MediaTek Connectivity Stack** | All 5 out-of-tree connectivity modules (`wmt_drv`, `wmt_chrdev_wifi`, `wlan_drv_gen4m`, `bt_drv`, `gps_drv`) recompiled against the exact `Module.symvers` ABI, debug-stripped, and RSA-4096 signed |

---

## Quick Start: Installing the Complete Package

### Prerequisites
- A working clean AOSP 10 build tree for C17S (`aosp_c17s-userdebug`) with your own local AVB signing keys.
- Clean **Lokmat-5-Max-mt6765-TWRP** recovery installed (recommended).
- `adb` and `fastboot` on your host workstation.

> [!CAUTION]
> **Immutable Hardware Safety Policy:** Never modify the C17S `MT6357` PMIC, `MT6370` charger, battery OCV/resistance/temperature tables, fuel-gauge calibration, or thermal trip points without bench-test evidence. Never run `fastboot flashing lock` on C17S (`sbcen_lock=3` brick risk).
>
> **MT6765 LK Fastboot Warning:** Do **not** use `fastboot boot boot.img` for full Android 10 boot images on MT6765 LK — `cmd_boot` skips AVB `vbmeta` cmdline and `dtbo` overlay setup required by first-stage `init`. Always flash matching `boot`, `super`, and `vbmeta*` partitions with `fastboot flash`.

### Step 1: Verify & Stage the Complete Kernel Package into AOSP 10

```bash
git clone https://github.com/Beright1976/Project-Black-Boxx.git
cd Project-Black-Boxx
./scripts/stage_prebuilt_into_aosp10.sh /path/to/aosp10
```

This verifies `SHA256SUMS`, stages `Image.gz-dtb`, `dtb.img`, `dtbo.img`, all 5 ABI-matched signed `.ko` modules, and `ueventd.mt6765.rc` into `device/lokmat/c17s/`.

### Step 2: Build Matching Images & Flash via Fastboot

Because KernelSU-Next modifies `struct seccomp` (shifting `CONFIG_MODVERSIONS` symbol CRCs), `boot.img` and `vendor` (inside `super.img`) **must** be flashed together alongside their regenerated `vbmeta` descriptors:

```bash
cd /path/to/aosp10
source build/envsetup.sh
lunch aosp_c17s-userdebug
m -j4 bootimage vendorimage superimage vbmetaimage

adb reboot bootloader
fastboot flash boot out/target/product/c17s/boot.img
fastboot flash super out/target/product/c17s/super.img
fastboot flash vbmeta out/target/product/c17s/vbmeta.img
fastboot flash vbmeta_system out/target/product/c17s/vbmeta_system.img
fastboot flash vbmeta_vendor out/target/product/c17s/vbmeta_vendor.img
fastboot reboot
```

*(Note: `m vbmetaimage` automatically builds `vbmeta.img`, `vbmeta_system.img`, and `vbmeta_vendor.img` in AOSP 10.)*

### Step 3: Deploy KernelSU-Next Manager, Kali NetHunter APKs & Kali ARM64 Chroot

Once Android boots and USB debugging is active, run the automated deployment and live hardware verification script:

```bash
cd Project-Black-Boxx
./scripts/install_nethunter_userspace.sh
```

To also pre-grant persistent KernelSU-Next root to additional apps (for example, Material Files):

```bash
./scripts/install_nethunter_userspace.sh me.zhanghai.android.files
```

This script automatically:
1. Verifies the bundled **Project Black Boxx UAPI-6 KernelSU-Next Manager (`v3.4.2-405-gb810f4c6`, `33760`)**, and downloads & SHA-256 verifies all 4 official **Kali NetHunter APKs** (`NetHunter 2026.3`, `NetHunter Terminal`, `KeX`, `NetHunter Store`) and **`kali-nethunter-rootfs-minimal-arm64.tar.xz`**.
2. Installs all APKs and grants storage permissions.
3. Installs `/data/adb/ksud` and `/data/adb/ksu/bin/busybox`, and writes persistent KernelSU-Next root profiles to `/data/adb/ksu/.allowlist`.
4. Extracts the Kali ARM64 rootfs to `/data/local/nhsystem/kali-arm64` (symlinked at `/data/local/nhsystem/kalifs`).
5. Runs a live hardware verification pass (`uname -a`, `lsmod`, `/data/adb/ksu/.allowlist`, USB ConfigFS `hid`/`mass_storage`/`ecm`/`rndis`/`acm` registration, and live `chroot` execution).

---

## Rebuilding From Source

If you want to rebuild the entire kernel and all 5 MediaTek connectivity modules from source rather than using `prebuilt/kernel/`:

1. Start from the clean reference kernel (`Beright1976/android-kernel-lokmat-mt6765`, branch `c17s-aosp10` @ `cfc51813e`) on a separate working branch.
2. Clone `KernelSU-Next` (`legacy` branch @ `e5f5ec998de88b9fc43c62cff8f7ae12d3f4800a`), copy `kernel/` into `drivers/kernelsu/` and `uapi/` into `drivers/kernelsu/include/uapi/`.
3. Apply the patches in order:
   - `patches/0001-c17s-kernelsu-next-nethunter-hooks.patch`
   - `patches/0002-kernelsu-next-linux-4.9-fixes.patch`
   - `patches/0003-mtk-gen4m-wext-fix.patch` (applied to MediaTek `connectivity/wlan/core/gen4m`)
   - `patches/0004-c17s-ksu-manager-uapi6-signature.patch` (sets `KSU_VERSION_OVERRIDE=33760` and matches the bundled UAPI-6 Manager APK signing certificate)
4. Merge `configs/kernelsu.fragment` and `configs/nethunter.fragment` onto the C17S defconfig using `scripts/kconfig/merge_config.sh`.
5. Compile with AOSP 10 Clang (`clang-r353983c`) + GCC 4.9 (`aarch64-linux-android-4.9`) passing `HOSTCFLAGS="-fcommon"` on GCC 10+ hosts.
6. Recompile all 5 MediaTek connectivity modules against the resulting `Module.symvers`, run `aarch64-linux-android-strip --strip-debug` **before** signing, and sign each `.ko` with `scripts/sign-file sha512` using your local module signing key.

See [docs/ENGINEERING_WHITEPAPER.md](docs/ENGINEERING_WHITEPAPER.md) for the complete technical walkthrough, exact module build variables, and root-cause analysis of all Linux `4.9.190` integration fixes.

---

## Related Reference Repositories

- **Clean AOSP 10 Kernel (`c17s-aosp10`):** `https://github.com/Beright1976/android-kernel-lokmat-mt6765`
- **Clean Hardware-Verified TWRP Recovery:** `https://github.com/Beright1976/Lokmat-5-Max-mt6765-TWRP`

---

## Security & Legal Notice

Project Black Boxx is an open-source security research, digital forensics, and authorized penetration-testing platform. Use only on systems and networks you own or have explicit written authorization to test. Software Keymaster/Gatekeeper on this AOSP 10 build is explicitly software-backed and makes no TEE/StrongBox hardware-attestation claims.
