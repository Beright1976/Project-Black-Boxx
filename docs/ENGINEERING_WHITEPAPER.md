# Project Black Boxx — Engineering Whitepaper

## Abstract

**Project Black Boxx** transforms the **LOKMAT APPLLP 5 MAX** (`C17S` / `WP_C17S_PIX_TFT_D4`, MediaTek `MT6762V/WB` / `MT6765`, ARM64 8× Cortex-A53) from a clean, zero-bloat AOSP 10 reference build into a deterministic, source-reproducible **KernelSU-Next + Kali NetHunter** security research, forensics, and penetration-testing platform.

Every kernel feature, hook, compatibility fix, module ABI boundary, and userspace component in this package was engineered and verified directly on physical C17S hardware without altering the clean reference kernel repository (`c17s-aosp10`).

---

## 1. Architectural Decision: Why Linux `4.9.190` Is Retained

A deliberate engineering decision was made to keep the MediaTek ALPS Q0 Linux **`4.9.190`** kernel rather than attempting a major-version port to `4.19`/`5.x`/`6.x`. On `MT6765` / Android 10 (VNDK 29), the kernel ABI is tightly coupled to:

1. **PowerVR GE8320 GPU (`rgx.fw` + VNDK 29 EGL/PVR services)** — userspace blobs require the exact `4.9` PVR bridge ABI.
2. **Cellular Modem (`md1img` / CCCI / `ccmni0`–`ccmni20`)** — shared-memory ring and IPC contracts are bound to ALPS Q0 `4.9`.
3. **MediaTek Connsys (`wmt_drv`, `wlan_drv_gen4m`, `bt_drv`, `gps_drv`)** — out-of-tree modules depend on `4.9` internal headers and MediaTek platform hooks.
4. **Immutable Hardware Safety Envelope** — the `MT6357` PMIC, `MT6370` charger, battery OCV/resistance/temperature tables, fuel-gauge calibration, and thermal trip points are hardware-validated in `4.9.190` and must never be modified without bench-test evidence.

Retaining `4.9.190` delivers 100% hardware parity (display, touch, Wi-Fi, Bluetooth, GPS, cellular, cameras, audio, power management) while cleanly layering modern **KernelSU-Next** and **Kali NetHunter** capabilities on top.

---

## 2. KernelSU-Next (`v3.4.0-legacy`) Integration & Three Upstream Linux 4.9 Fixes

Because `CONFIG_KPROBES` is not enabled on this ARM64 `4.9` BSP, KernelSU-Next is integrated in **Manual Hook mode** (`CONFIG_KSU=y`, `CONFIG_KSU_MANUAL_HOOK=y`) across 6 deterministic call sites (`kernel/reboot.c`, `fs/exec.c`, `fs/open.c`, `fs/stat.c`, `fs/read_write.c`, `drivers/input/input.c`).

During live hardware bring-up on C17S, we diagnosed and fixed **three upstream bugs in `KernelSU-Next` `legacy`** (`e5f5ec998de88b9fc43c62cff8f7ae12d3f4800a`) that specifically break Linux `4.9` devices with SELinux and File-Based Encryption (FBE):

### Fix A: SELinux AVC Cache Thrash & Boot Stall (`drivers/kernelsu/selinux/rules.c`)
- **Symptom:** Severe boot slowdown (60+ seconds) accompanied by continuous `SELinux: avc: seqno 1 < latest_notif 2` kernel log flooding.
- **Root Cause:** In `drivers/kernelsu/selinux/rules.c` (`!KSU_COMPAT_USE_SELINUX_STATE` branch for kernels without `selinux_state`), `reset_avc_cache()` incremented a local `ksu_avc_seqno` counter to `2` and passed it to `avc_ss_reset(seqno)` without incrementing `security/selinux/ss/services.c`'s `latest_granting` (`1`). Every subsequent AVC lookup saw `seqno < latest_notif`, invalidating the AVC cache on every syscall and flooding `printk`.
- **Fix:** Pass `0` to `avc_ss_reset(0)` in the `!KSU_COMPAT_USE_SELINUX_STATE` branch, flushing the AVC cache cleanly without desynchronizing `latest_notif`.
- **Hardware Verification:** `dmesg | grep -c latest_notif` dropped from continuous flood to **`0`**, restoring fast clean boot.

### Fix B: Linux 4.9 `kernel_read()` / `kernel_write()` Signature Mismatch (`apk_sign.c`, `throne_tracker.c`, `allowlist.c`, `ksud_integration.c`, `preinit.c`)
- **Symptom:** Official `KernelSU_Next_v3.4.2_33355-release.apk` (whose V2 signing certificate matched `EXPECTED_MANAGER_SIZE=0x3e6` and `EXPECTED_MANAGER_HASH=79e590113c4c4c0c222978e413a5faa801666957b1212a328e46c00c69821bf7` byte-for-byte) was rejected with `is_manager: 0`.
- **Root Cause:** Five files in `drivers/kernelsu/` called raw `kernel_read(fp, buf, size, &pos)` / `kernel_write(fp, buf, size, &pos)` (the Linux 4.14+ signature) instead of `ksu_kernel_read_compat()` / `ksu_kernel_write_compat()`. On Linux `4.9.190`, `kernel_read()` takes `(struct file *, loff_t offset, char *addr, unsigned long count)`. Because `drivers/kernelsu/Kbuild` passes `-Wno-int-conversion`, Clang silently cast kernel pointers to negative `loff_t` offsets, causing `kernel_read()` to return `-EINVAL` at runtime.
- **Fix:** Replaced all raw `kernel_read()` / `kernel_write()` calls across all 5 files with `ksu_kernel_read_compat()` / `ksu_kernel_write_compat()`.
- **Hardware Verification:** `dmesg` confirmed `sha256: 79e59011... expected: 79e59011...` and `is_manager: 1`.

### Fix C: FBE `-ENOKEY` (`-126`) on Persistent `/data/adb/ksu/.allowlist` (`drivers/kernelsu/hook/lsm_hooks.c`)
- **Symptom:** `ksud profile set` granted live root in RAM, but `/data/adb/ksu/.allowlist` remained 0 bytes on disk with `KernelSU: save_allow_list create file failed: -126` (`-ENOKEY`).
- **Root Cause:** `do_persistent_allow_list()` executes via `task_work` in PID 1 (`init`) and calls `override_creds(ksu_cred)` before `filp_open(KERNEL_SU_ALLOWLIST, ...)`. Although `lsm_hooks.c` captured `init_session_keyring` at boot (`t = 4.38s`), it never attached that keyring to `ksu_cred->session_keyring`. Replacing `init`'s credentials with `ksu_cred` stripped the FBE Device-Encrypted (DE) key required by `ext4` fscrypt on Linux `4.9`.
- **Fix:** In `ksu_key_permission()` (`drivers/kernelsu/hook/lsm_hooks.c`), once `cred->session_keyring` is non-NULL on `init`, attach `ksu_cred->session_keyring = key_get(init_session_keyring)`.
- **Hardware Verification:** `/data/adb/ksu/.allowlist` wrote **2,360 bytes** cleanly to FBE-encrypted `/data` with zero `-ENOKEY` errors, persisting root profiles across cold reboots.

All three fixes are consolidated in `patches/0002-kernelsu-next-linux-4.9-fixes.patch`.

---

## 3. `CONFIG_MODVERSIONS` ABI Shift & Signed MediaTek Connectivity Modules

Enabling KernelSU-Next adds `atomic_t filter_count` to `struct seccomp` inside `task_struct`. Because `CONFIG_MODVERSIONS=y` is enabled, exported kernel symbol CRCs change; attempting to load the original clean-build `.ko` modules fails with `Exec format error`.

All 5 MediaTek out-of-tree connectivity modules must therefore be compiled against the NetHunter kernel's exact `Module.symvers`:

| Module | Build Context | Stripped Size |
| :--- | :--- | ---: |
| `wmt_drv.ko` | `connectivity/common` (`MTK_PLATFORM=mt6765`, `MTK_COMBO_CHIP=CONNAC`) | 2.2 MiB |
| `wmt_chrdev_wifi.ko` | `connectivity/wlan/adaptor` (`MTK_ANDROID_WMT=y`) | 63 KiB |
| `wlan_drv_gen4m.ko` | `connectivity/wlan/core/gen4m` (`WLAN_CHIP_ID=6765`, `CONFIG_MTK_COMBO_WIFI_HIF=axi`, `MODULE_NAME=wlan_drv_gen4m`) | 5.4 MiB |
| `bt_drv.ko` | `connectivity/bt/mt66xx/wmt` | 56 KiB |
| `gps_drv.ko` | `connectivity/gps` | 74 KiB |

### Critical Build Rules
1. **WEXT Compatibility (`patches/0003-mtk-gen4m-wext-fix.patch`):** Enabling `CONFIG_CFG80211_WEXT=y` for NetHunter exposes a latent 1-line bug in `gen4m/os/linux/gl_wext_priv.c:5511` where `kalIoctl()` was called with an extra 9th argument (`ucBssIndex`). Removing the stray argument compiles cleanly.
2. **Strip Before Sign:** Each `.ko` **must** be stripped with `aarch64-linux-android-strip --strip-debug` **before** running `scripts/sign-file sha512` (stripping after signing truncates the appended PKCS#7 RSA-4096 signature and causes module verification failure).
3. **Clang 9 `ath9k` & `f_ncm` Fixes:**
   - `drivers/net/wireless/ath/ath9k/eeprom.c:146` and `eeprom.h:98`: fixed Clang 9 `-Wpointer-bool-conversion` and `-Wconstant-conversion` (`FREQ2FBIN`).
   - `CONFIG_USB_CONFIGFS_NCM` is intentionally omitted because MediaTek's `4.9` `struct gether` lacks `no_skb_reserve`; `RNDIS`, `ECM`, `ECM_SUBSET`, and `EEM` provide full USB Ethernet gadget coverage.

---

## 4. USB ConfigFS Gadget Architecture (`musb-hdrc`)

The C17S uses the MediaTek `musb-hdrc` USB controller managed via Android ConfigFS at `/config/usb_gadget/g1`. With `configs/nethunter.fragment` and `prebuilt/rootdir/ueventd.mt6765.rc`, all NetHunter gadget functions register cleanly alongside `ffs.adb`:

- `hid` (`/dev/hidg*`, `0660 root:shell`) — HID keyboard/mouse emulation
- `mass_storage` (`lun.0/file`) — ISO/image USB mass storage emulation
- `ecm` / `rndis` — USB Ethernet gadget networking (Linux/macOS & Windows)
- `acm` — USB CDC-ACM serial gadget

---

## 5. Live Hardware Verification Summary

Every claim in this repository was verified on physical C17S hardware (`MTK0002507311459380`):

- **Kernel:** `Linux localhost 4.9.190+ #6 SMP PREEMPT aarch64`
- **Signed Modules (`lsmod`):** `wmt_drv`, `wmt_chrdev_wifi`, `wlan_drv_gen4m`, `bt_drv`, `gps_drv` — all 5 loaded cleanly (`wlan0 UP`).
- **SELinux AVC Health:** `dmesg | grep -c latest_notif` = **`0`**.
- **KernelSU-Next:** `is_manager: 1` (`sha256: 79e59011...`), `/data/adb/ksu/.allowlist` = **2,360 bytes** persisted on FBE `/data`, live `su -c id` → `uid=0(root) context=u:r:ksu:s0` for granted apps, invisible to ungranted UIDs.
- **Kali ARM64 Chroot:** `Kali GNU/Linux Rolling (2026.3)` live at `/data/local/nhsystem/kali-arm64` (`apt`, `python3`, `ip`, `nft` verified).
- **USB ConfigFS Gadgets:** `hid`, `mass_storage`, `ecm`, `rndis`, `acm` dynamically created, configured, and torn down under `/config/usb_gadget/g1/functions/` with zero ADB interruption.
