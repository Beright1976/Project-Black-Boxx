# Contributing to Project Black Boxx

Contributions that improve hardware verification, driver coverage, forensics tooling, or documentation for the LOKMAT APPLLP 5 MAX (`C17S` / `MT6765`) are welcome.

## Engineering Standards

1. **Hardware Verification Required:** Every kernel config flag, patch, or script change must be verified on physical `C17S` hardware with `uname -a`, `lsmod`, and `/proc/config.gz` evidence.
2. **Immutable Hardware Safety Policy:** Pull requests must **never** alter `MT6357` PMIC, `MT6370` charger, battery OCV/resistance/temperature tables, fuel-gauge calibration, thermal trip points, or re-enable `fastboot flashing lock`.
3. **Clean Separation:** Keep all NetHunter / KernelSU-Next additions isolated in this repository; do not mix them into the clean reference `c17s-aosp10` kernel tree.
4. **No Private Keys or Host Paths:** Never commit private AVB/module signing keys (`.pem`, `.pk8`, `.x509.pem`) or hardcoded `/home/<user>` paths.
5. **Checksum Hygiene:** Refresh and verify `SHA256SUMS` before submitting any change.
