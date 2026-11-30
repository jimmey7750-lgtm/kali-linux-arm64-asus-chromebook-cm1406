# INSTALL.md — Installing Kali Tarkin on the ASUS CM1406

Kali Tarkin installs **Kali Linux ARM64 on an external USB stick or SSD**. ChromeOS on the
internal eMMC is never written. The dual boot is: ChromeOS (internal) ↔ Kali (external,
Ctrl+U).

## Prerequisites

- ASUS Chromebook **CM1406** (`google,tarkin`) — checked automatically.
- ChromeOS **Developer Mode** enabled (the `Ctrl+U` external boot screen must appear).
- A USB 3.0 stick (32 GiB+, 64 GiB recommended) or an external USB SSD (SATA or NVMe
  enclosure). ~6 GiB free in `/var/tmp` for the rootfs download.
- Internet access during install (for the Kali rootfs/packages; Wi-Fi is configured
  from your saved ChromeOS network automatically, or prompted).

## The two commands

```sh
# 1. Download/extract the project to /var/tmp/kali-tarkin, connect the stick, then:
cd /var/tmp/kali-tarkin && sudo bash scripts/preflight-cm1406.sh

# 2. If the preflight passes:
sudo bash install.sh
```

`preflight-cm1406.sh` is **read-only** — it never erases anything. It verifies the board,
Developer Mode, tools, signing keys, kernel/modules, external storage (capacity, in-use
state, refusal of the internal eMMC), network and project files, then prints a report.

`install.sh` then walks through 12 steps with a progress display:

```
KALI TARKIN INSTALLER

[01/12] Repack ChromeOS kernel ........... OK
[02/12] Enable USB boot .................. OK
[03/12] Select external storage .......... OK
[04/12] Verify target .................... OK
[05/12] Prepare GPT ...................... OK
[06/12] Configure root filesystem ........ OK
[07/12] Install Kali Linux ............... OK
[08/12] Configure kernel .................. OK
[09/12] Configure APT .................... OK
[10/12] Configure hardware ............... OK
[11/12] Verify system .................... OK
[12/12] Finalise ........................ OK
```

The installer asks you to **type the device path** (e.g. `/dev/sdX`) before anything is
erased, and creates a user (`kali` by default) with a password you choose — no default
passwords. Root login is locked; SSH stays disabled.

## Options

```sh
sudo bash install.sh --help          # all options
sudo bash install.sh --dry-run       # plan only, nothing is written
sudo bash install.sh --resume        # continue an interrupted install (same stick)
sudo bash install.sh --fresh         # discard saved progress
sudo bash install.sh --no-desktop    # terminal-only profile
sudo bash install.sh --minimal       # minimal package profile
sudo bash install.sh --desktop       # desktop profile (default)
sudo bash install.sh --security      # + Kali security tools
sudo bash install.sh --keymap fr     # keyboard layout
sudo bash install.sh --wifi-ssid "MyNetwork"   # passphrase is prompted, never via argv
sudo bash install.sh --rootfs /path/to/kalifs-arm64-minimal.tar.xz  # offline rootfs
```

## Interrupted install

Progress is stored in `/var/tmp/kali-tarkin-install/state`. If the Chromebook reboots or
the network drops, run the same command again: completed steps are skipped, the rootfs
download resumes, and the installer **refuses to continue on a different stick**
(PARTUUID mismatch → hard stop).

## What the installer writes

| Target | What |
|---|---|
| `/dev/sdX1` | ChromeOS-signed kernel (repacked with the developer keys) |
| `/dev/sdX2` | ext4 Kali rootfs (label `KALI`) |
| `/var/tmp/...` | state + downloads |
| crossystem flags | `dev_boot_external/usb=1`, `dev_boot_signed_only=0` |

It never writes to `/dev/mmcblk*`, never touches ChromeOS partitions, and never disables
any cryptographic verification.

## First boot

1. Power off, keep the stick connected, power on.
2. At the "OS verification is OFF" screen press **Ctrl+U**.
3. First boot finalises packages/desktop (needs Wi-Fi), then reboots once.
4. Log in as `kali`. Run `tarkin-diag` any time for a status report.

## After install

- Wi-Fi: `sudo tarkin-wifi "Network Name"`
- Updates: `sudo update-kali` (the kernel is held; boot layer untouched)
- Desktop change: `sudo kali-tarkin-desktop xfce|hyprland|terminal`
- Health check from ChromeOS: `sudo bash scripts/check-usb.sh`
