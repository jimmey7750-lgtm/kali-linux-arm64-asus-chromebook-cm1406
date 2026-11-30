# SECURITY.md — Security model of the installer

(The project-wide policy lives in [`../SECURITY.md`](../SECURITY.md); this document
explains how the *installer* enforces it.)

## Guarantees

1. **Internal storage is never written.**
   `scripts/lib/chromeos.sh::tarkin_is_safe_usb_disk` is checked:
   - at device selection (`install/go.sh`),
   - again at the start of `install/install-usb.sh`,
   - and **before every destructive step** (partition, format, kernel write) —
     multiple independent levels, not a single check.

   Rejections: `*mmcblk*` (eMMC), non-whole disks, non-USB sysfs paths, the `rootdev`
   disk, and any disk mounting `/`, `/usr/local`, `/home`, `/var` or
   `/mnt/stateful_partition` (checked against `/proc/1/mountinfo`).

2. **Typed confirmation for erasure.** The user must type the exact device path
   (e.g. `/dev/sdX`). There is no auto-selection of disks, ever.

3. **No private keys in the repo or in transit.** ChromeOS developer signing keys are
   read from `/usr/share/vboot/devkeys` on the device during install. They are never
   committed, logged or uploaded.

4. **Every download is verified.**
   - Kali rootfs: SHA-256 against the official `SHA256SUMS`, plus GPG verification of
     `SHA256SUMS.gpg` when a keyring is available.
   - HTTPS only by default (`kt_require_https`); plain HTTP requires the explicit
     `KT_ALLOW_INSECURE_HTTP=1` and is loudly logged.
   - Path-traversal-safe extraction (`kt_safe_untar` rejects absolute/`..` members).

5. **APT verification is never disabled.** The installer contains no
   `AllowInsecureRepositories`, no `[trusted=yes]`, no keyring removal.
   `kt_assert_apt_secure` refuses to proceed if such settings appear.

6. **Kernel integrity.** The re-signed kernel is verified (`futility vbutil_kernel
   --verify`), size-checked (≤ 64 MiB), written, **read back byte-for-byte** and
   verified again. A failure stops the install.

7. **No SSH, no listeners.** The install runs in VT2; sshd is explicitly not enabled
   (`kt_enable_kali_services` removes ssh wants).

8. **Resume safety.** Resume refuses a stick whose PARTUUID differs from the recorded
   one — an interrupted install cannot silently continue onto another disk.

9. **Secrets hygiene.** Wi-Fi passphrases are read hidden (echoed as `*`), never via
   argv, stored mode-600 on the stick, and wiped from the shell environment
   afterwards. Reports mask MACs/IPs (`kt_mask_secrets`).

## Threats accepted

- Developer Mode lowers physical security (anyone with the device can boot other media).
- The created `kali` user has sudo (root is locked).
- The experimental GPU path loads a proprietary `libmali` blob from the device itself.
