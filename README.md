# Kali Linux ARM64 on the ASUS Chromebook CM1406

Scripts and procedures to run Kali Linux ARM64 from a USB drive on the ASUS Chromebook CM1406, with a locked and reversible path to the internal drive.

| | |
|---|---|
| Board | `google,tarkin` |
| SoC | MediaTek MT8189 (Kompanio 540) |
| GPU | Mali-G57 MC2 |
| Wi-Fi | MediaTek MT7925 |
| Storage | eMMC (`mmcblk0`) |
| Target | Kali `kali-rolling` arm64, XFCE |

## Warning

This project modifies the boot process and requires Developer Mode, which erases all local ChromeOS data. Nothing destructive runs by default, but you use these scripts at your own risk. Back up your data and read [`docs/RECOVERY.md`](docs/RECOVERY.md) first.

## Status

The scripts are tested in an x86_64 sandbox: detection, preflight, configuration and refusal of destructive operations. Everything that needs the real hardware is marked `PARTIAL` or `BLOCKED` until verified on a CM1406. Treat the USB install as an experiment.

Internal installation is considered probable but not demonstrated. The firmware is never flashed. There is no mainline device tree for `tarkin`, so an alternative bootloader is not possible. See [`docs/FEASIBILITY.md`](docs/FEASIBILITY.md).

## Safety

- `audit` mode writes nothing.
- Dangerous operations print their plan first (dry run) and only act with `--execute`.
- Writing to a USB drive requires a typed confirmation.
- `usb` mode refuses the internal eMMC.
- `internal` mode refuses to run until nine conditions are met (`scripts/verify.sh check-internal-gate`).

## Requirements

- CM1406 not managed by a school or company.
- Developer Mode enabled.
- Linux (Crostini) on ChromeOS, with about 20 GB of disk and 10 to 12 GB free for the build.
- Access to the VT2 console.
- A USB drive of 16 GB or more (it will be erased).
- A second USB drive of 8 GB or more for the ChromeOS recovery image.
- A working Wi-Fi connection.

## Installation

Flow: back up, enable Developer Mode, set up Linux, audit, build the rootfs, prepare the USB drive in VT2, boot.

### 0. Back up

Enabling Developer Mode wipes local data. On another computer, create a recovery USB with the Chromebook Recovery Utility (model ASUS Chromebook CM14, CM1406). Charge the device to at least 50%.

### 1. Enable Developer Mode

1. Turn the device off, then hold Esc + Refresh + Power.
2. Press Ctrl + D, then Enter. The device erases local data and reboots.
3. At each boot, press Ctrl + D on the "OS verification is OFF" screen, or wait about 30 seconds.
4. Complete the ChromeOS setup.

### 2. Set up Linux and get the project

Enable Linux in Settings, About ChromeOS, Developers, with at least 20 GB. In the Terminal app:

```bash
sudo apt update
sudo apt install -y git
git clone https://github.com/jimmey7750-lgtm/kali-linux-arm64-asus-chromebook-cm1406.git
cd kali-linux-arm64-asus-chromebook-cm1406
```

### 3. Audit

```bash
bash install.sh audit
```

This identifies the environment, board, partitions and kernel, then runs the preflight checks. Only reports in `output/` are written. Some data can only be collected from VT2, and the script prints the commands to run there.

### 4. Collect data in VT2

1. Press Ctrl + Alt + Refresh (or Ctrl + Alt + F2) to open VT2 and log in as `chronos`.
2. Run the command block printed by `hardware-report.sh`.
3. Once the board is confirmed as `google,tarkin`, record it:

```bash
bash scripts/verify.sh attest board
```

4. Return to ChromeOS with Ctrl + Alt + F1.

VT2 has no `git` or `python3`, so the project is built in Crostini and copied over.

### 5. Build the rootfs (in Linux)

```bash
sudo apt install -y debootstrap curl gpg
sudo bash install.sh preparation
```

This builds a `kali-rolling` arm64 rootfs in `build/rootfs/` with APT, locale, timezone, AZERTY keyboard, a `kali` user with `sudo`, NetworkManager and XFCE. The `root` account is locked. To change language, timezone, keyboard or user name, edit `config/device.conf` before this step.

Share the Downloads folder with Linux (Files app, right-click Downloads, Share with Linux), then export the rootfs:

```bash
sudo tar -cJf /mnt/chromeos/MyFiles/Downloads/kali-rootfs-cm1406.tar.xz -C build rootfs
```

Also download the project as a ZIP from GitHub (Code, Download ZIP) into Downloads.

### 6. Prepare the USB drive (in VT2)

Plug in the USB drive, open VT2 and run:

```bash
sudo -i
cd /var/tmp
unzip /home/chronos/user/MyFiles/Downloads/kali-linux-arm64-asus-chromebook-cm1406-main.zip
cd kali-linux-arm64-asus-chromebook-cm1406-main

bash scripts/configure-boot.sh --usb
bash scripts/configure-boot.sh --usb --execute

mkdir -p build/rootfs
tar -xJf /home/chronos/user/MyFiles/Downloads/kali-rootfs-cm1406.tar.xz -C build/rootfs --strip-components=1
```

Identify the USB drive. It must not be `mmcblk0`:

```bash
lsblk -o NAME,SIZE,MODEL,TRAN
```

### 7. Write Kali to the USB drive

Without `--execute`, the script only prints the plan.

```bash
bash install.sh usb --target /dev/sdX
bash install.sh usb --target /dev/sdX --execute
```

Replace `/dev/sdX` with your device. The drive is erased. Copying takes 5 to 20 minutes.

### 8. Boot Kali

1. Leave the USB drive plugged in and reboot.
2. On the "OS verification is OFF" screen, press Ctrl + U (not Ctrl + D).
3. Log in as `kali` with the password you chose.

Check the hardware:

```bash
ip a
nmcli device wifi connect "SSID" password "PASSWORD"
ls /dev/dri /dev/mali0
cat /proc/asound/cards
```

If everything works, create the marker required by internal mode:

```bash
echo 'kali-cm1406 usb boot test' | sudo tee /.kali-cm1406-usb-boot
```

Then, from ChromeOS VT2 in the project folder:

```bash
bash scripts/verify.sh attest usb-test
```

Kali updates with `sudo apt update && sudo apt full-upgrade`.

### 9. Internal installation (locked, optional)

Blocked until all of these are met: board identity, partition map, boot chain understood, internal boot demonstrated, USB test passed, verified backups, recovery USB ready, documented recovery plan, and your explicit authorization.

```bash
sudo bash scripts/verify.sh check-internal-gate
sudo bash install.sh internal
sudo bash scripts/install-internal.sh
sudo bash scripts/install-internal.sh --execute
```

Follow [`docs/BOOT.md`](docs/BOOT.md) and [`docs/INSTALL.md`](docs/INSTALL.md), including the `tries=1` boot test, before running `--execute`.

## Modes of `install.sh`

| Mode | Effect |
|---|---|
| `audit` (default) | Read-only checks and reports |
| `preparation` | Builds the rootfs in `build/`, touches no partition |
| `usb` | Erases the chosen USB drive and installs Kali; never touches the eMMC |
| `internal` | Locked until the nine conditions are met |

`sudo bash uninstall.sh --disable-boot [--wipe-kali-part DEV]` returns to ChromeOS.

## Going back to ChromeOS

- Unplug the USB drive and reboot, or press Ctrl + D at the Developer Mode screen.
- `sudo bash uninstall.sh --disable-boot` sets the priority of an internal `KERN-KALI` partition to 0 if one exists, and sets `dev_boot_signed_only=1`, which also blocks booting from USB.
- If the Kali kernel does not boot, the firmware falls back to the ChromeOS kernel after one try.
- If ChromeOS is broken, boot the recovery USB (Esc + Refresh + Power). This re-images the whole disk, but the firmware stays intact.

See [`docs/RECOVERY.md`](docs/RECOVERY.md).

## Known limitations

- The kernel is the ChromeOS one, repacked.
- No suspend and no hardware video decoding.
- Software rendering only; accelerated GPU is planned.
- Wi-Fi monitor mode and packet injection on the MT7925 are unverified.

## Troubleshooting

- USB drive does not boot: press Ctrl + U, and check that the kernel was written with `configure-boot.sh --usb --execute`.
- Blank screen after boot: return to ChromeOS and read `sudo tail -n 80 /sys/fs/pstore/console-ramoops-0` after a warm reset.
- No Wi-Fi: check that `/lib/firmware/mediatek/mt7925/` exists.
- `install.sh usb` refuses the target: expected for `mmcblk0`. Use the USB device shown by `lsblk`.
- Not enough space during build: increase the Linux disk size in Settings.

## Layout

```
install.sh        entry point: audit | preparation | usb | internal
uninstall.sh      return to ChromeOS
config/           device.conf
scripts/          audit, boot and recovery scripts
tests/            test suites and runner
docs/             technical documentation (in French)
logs/ build/ output/ .state/   generated, git-ignored
```

## Documentation

| File | Contents |
|---|---|
| [`docs/FEASIBILITY.md`](docs/FEASIBILITY.md) | Feasibility per route |
| [`docs/HARDWARE.md`](docs/HARDWARE.md) | Hardware identity |
| [`docs/BOOT.md`](docs/BOOT.md) | Boot chain and repacked kernel |
| [`docs/INSTALL.md`](docs/INSTALL.md) | Phase-by-phase procedure |
| [`docs/COMPATIBILITY.md`](docs/COMPATIBILITY.md) | What works and what does not |
| [`docs/RECOVERY.md`](docs/RECOVERY.md) | Recovery procedures |
| [`docs/REPO-ANALYSIS.md`](docs/REPO-ANALYSIS.md) | Analysis of the reference repository |

## Tests

```bash
bash tests/run-tests.sh
```

The suites cover environment detection, preflight, configuration, refusal of destructive operations and regressions. Last run in an x86_64 sandbox: 5 PASS, 0 FAIL.

## Contributing

Open an issue with the reports from `output/` (remove personal data) and the output of `crossystem hwid` and `lsblk` from VT2. Run `bash tests/run-tests.sh` before opening a pull request.

## Credits

The boot method (devkeys repack, flags set to 0, Ctrl + U, audio UCM, touchpad quirks) comes from:

- [codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh](https://github.com/codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh) (MIT)
- [zoan37/lenovo-slim3-chromebook-omarchy](https://github.com/zoan37/lenovo-slim3-chromebook-omarchy)

Kali Linux is a trademark of OffSec. This project is not affiliated with OffSec, ASUS or Google.
