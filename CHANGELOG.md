# Changelog — Kali Tarkin

All notable changes to this project are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/).

Reference project pinned: **boot-arch-linux-on-CM1406-asus-without-using-ssh v1.60**
(commit `f2dbc48fd962ce05dd353cef05f3e1dcdf581af1`, MIT). The boot, signing, storage
and hardware-detection logic is adapted from that project; the root filesystem and
package manager are changed from Arch Linux ARM / `pacman` to Kali Linux ARM64 / `apt`.

## [1.0.0] — 2026-11-30

### Added
- Initial Kali Tarkin release.
- `install.sh` → `install/go.sh`: two-command installer with device selection, confirmation,
  resume of interrupted installs, and `--dry-run`/`--fresh`/`--resume`/`--minimal`/`--desktop`/
  `--no-desktop`/`--keymap`/`--wifi-ssid`/`--rootfs` options.
- `install/rootfs.sh`: build a real Kali ARM64 rootfs via `debootstrap` (preferred) **or**
  download a verified Kali ARM64 rootfs tarball, with mandatory SHA-256 (`SHA256SUMS`) and
  optional GPG signature verification. No URL is invented; the default tarball source is the
  official `kali.download` NetHunter ARM64 rootfs with co-located `SHA256SUMS`/`SHA256SUMS.gpg`.
- `install/kernel.sh`: extract the active ChromeOS kernel, re-sign it with the ChromeOS
  developer keys via `futility vbutil_kernel --repack`, verify the result and the size.
- `install/storage.sh`: ChromeOS GPT layout — kernel partition (type
  `fe3a2a5d-4f32-41a7-b725-accc3285a309`) + `data` partition labelled `KALI`, with the same
  priority/attempts/successful attributes used by the reference.
- `install/configure-kali.sh`: APT configuration, Kali metapackage install (minimal/desktop/
  security profiles), user creation, `sudo`, groups, fstab, networkd, wpa_supplicant, and the
  `linux-image-*` hold so `apt` never installs or replaces the ChromeOS kernel.
- `install/finalize.sh`: write + read-back-verify the signed kernel, stage first-boot.
- `scripts/lib/chromeos.sh`: faithful port of the reference `lib-chromeos.sh` (USB-boot flags,
  partition helpers, `tarkin_is_safe_usb_disk`, `tarkin_stick_blockers`, `tarkin_is_tarkin_stick`).
- `scripts/lib/{storage,boot,hardware,security,logging}.sh`: Kali-specific helpers layered on
  top of the ChromeOS library.
- `scripts/preflight-cm1406.sh`: read-only verification and diagnostic report (never writes).
- `scripts/identify-device.sh`, `detect-storage.sh`, `detect-hardware.sh`, `verify-kernel.sh`,
  `verify-rootfs.sh`, `configure-boot.sh`, `check-usb.sh`, `repair-boot.sh`, `repair-rootfs.sh`,
  `diagnostic.sh`, `update-kali.sh`.
- `rootfs/`: systemd units and `tarkin-*` runtime tools (wifi, diag, gpu-check, audio, display,
  touchpad, kbd-backlight, session, smooth, comfort-start, dns, dpms, lock, audio-test) adapted
  for Debian/Kali. Boot-check and boot-log services; first-boot setup.
- `config/*.yaml`: CM1406 profile, hardware, storage, packages and desktop configuration.
- `hardware/` and `desktop/`: wifi/audio/gpu/display/keyboard/touchpad adapters; XFCE, Hyprland
  and terminal installers (apt-based). The Mali-G57 GPU desktop path is **experimental**.
- `docs/`: INSTALL, BOOT, HARDWARE, GPU, WIFI, AUDIO, RECOVERY, TROUBLESHOOTING, SECURITY,
  DEVELOPMENT.
- `tests/`: Bats tests (preflight/boot/storage/rootfs/hardware) with mock support; ShellCheck
  + shfmt + Bats GitHub Actions workflows.

### Changed (relative to the reference)
- Root filesystem: Arch Linux ARM tarball → Kali Linux ARM64 (`debootstrap`/`apt`).
- Package manager: `pacman` → `apt` (and the kernel is held, never replaced).
- User: `alarm` → configurable Kali user (default `kali`), with the same safety rules.
- First-boot desktop installers re-implemented for Debian/Kali (APT) instead of `pacman`.

### Known limitations
- The Mali-G57 GPU Wayland desktop depends on the ChromeOS `libmali` and is **experimental**;
  a software-rendered terminal/desktop is the supported fallback.
- Headphone jack, microphones, touchscreen and suspend/resume are **experimental** and untested
  on real hardware at release time.
- The project must be run on the Chromebook itself (ChromeOS Developer Mode, VT2); it cannot be
  built on a generic x86 host because it repacks the **device's** ChromeOS kernel and modules.
