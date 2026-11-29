# Kali Linux ARM64 on the ASUS Chromebook CM1406

Technical study, audit scripts, a multi-mode installer and recovery procedures to run **native Kali Linux ARM64** on the **ASUS Chromebook CM1406**.

| | |
|---|---|
| **Board** | `google,tarkin` |
| **SoC** | MediaTek MT8189 (Kompanio 540) |
| **GPU** | Mali-G57 MC2 |
| **Wi-Fi** | MediaTek MT7925 (PCIe) |
| **Storage** | eMMC (`mmcblk0`) |
| **Target** | Kali Linux `kali-rolling` arm64, XFCE desktop |

> **Top priority: succeed cleanly, or break nothing.**

> ⚠️ **Warning.** This project touches the device's boot process and requires **Developer Mode**, which **erases all local ChromeOS data**. No destructive operation runs by default, but you use these scripts **at your own risk**. Back up your data first and read [`docs/RECOVERY.md`](docs/RECOVERY.md) before you start.

> ℹ️ **Project status.** The scripts are tested in an x86_64 sandbox (detection, preflight, config, refusal of destructive operations). Everything that needs the real hardware is still marked `PARTIAL` or `BLOCKED` until it has been verified on a CM1406. Treat the USB test as an experiment and report your results (see [Contributing](#contributing)).

---

## Table of contents

- [Feasibility verdict](#feasibility-verdict)
- [Safety guarantees](#safety-guarantees)
- [Requirements](#requirements)
- [Installation guide (step by step)](#installation-guide-step-by-step)
- [`install.sh` modes](#installsh-modes)
- [Repository layout](#repository-layout)
- [Documentation](#documentation)
- [Tests](#tests)
- [Known limitations](#known-limitations)
- [Going back to ChromeOS](#going-back-to-chromeos)
- [Troubleshooting](#troubleshooting)
- [Contributing](#contributing)
- [Credits](#credits)

---

## Feasibility verdict

Full details in [`docs/FEASIBILITY.md`](docs/FEASIBILITY.md).

| Route | Verdict |
|---|---|
| **A: Kali on eMMC, ChromeOS boot kept** (ChromeOS kernel repacked with devkeys + independent rootfs) | **PROBABLE (strong).** The mechanism is demonstrated on this CM1406 over USB by the reference repository. Internal boot still has to be demonstrated with a risk-free test (`tries=1`). |
| **B: alternative ARM64 bootloader** | **BLOCKED** (no `tarkin` device tree in mainline Linux) |
| **C: firmware replacement** | **IMPOSSIBLE / FORBIDDEN.** The firmware is never flashed. MrChromebox does not apply (ARM MediaTek). |

Every claim in the project carries an explicit status: `CONFIRMED`, `PROBABLE`, `UNVERIFIED`, `BLOCKED` or `IMPOSSIBLE`. Anything that needs the real hardware is never reported as a success by deduction.

## Safety guarantees

- **Read-only by default**: `audit` mode writes nothing.
- **Dry-run by default**: dangerous operations print their plan before acting.
- **Typed confirmation** before anything is written to a USB drive.
- **The eMMC is refused** by `usb` mode.
- **Internal mode is locked**: `install.sh internal` refuses to run until **9 safety conditions** are met (`scripts/verify.sh check-internal-gate`), then asks for a separate human confirmation.
- **Checksums verified** for the tarball when `--tarball` is used. The Kali archive key is fetched over TLS.

## Requirements

- ASUS Chromebook **CM1406** (board `google,tarkin`), **not managed** by a school or company (managed devices can forbid Developer Mode).
- **Developer Mode** enabled (covered in the guide below).
- **Crostini** (Linux on ChromeOS, Debian 13 arm64), used for the audit and for building the rootfs.
- Access to the **VT2** terminal of ChromeOS for the steps that touch the disk.
- A **USB drive of 16 GB or more** (it will be erased) and ideally a **second USB drive (8 GB+)** for the official ChromeOS recovery image.
- About **10 to 12 GB of free space** in the Linux container to build the rootfs.
- A working Wi-Fi connection.

---

## Installation guide (step by step)

This guide installs Kali **on a USB drive**, which never touches the internal eMMC. That is the recommended and tested path. Installing to the internal drive is **locked** and only covered briefly in [Step 9](#step-9--internal-installation-locked-optional).

The whole flow:

```
Back up → Developer Mode → Linux (Crostini) → Audit → Build rootfs → Prepare USB (VT2) → Boot Kali
```

### Step 0: Prepare and back up

1. **Back up anything you want to keep.** Enabling Developer Mode wipes the local ChromeOS data (the "powerwash").
2. **Create a ChromeOS recovery USB** on another computer: install the *Chromebook Recovery Utility* Chrome extension, choose the model **ASUS Chromebook CM14 (CM1406)** and use a USB drive of 8 GB or more. Keep it safe: it is your way back to a factory state (see [Going back to ChromeOS](#going-back-to-chromeos)).
3. Charge the Chromebook (at least 50%) and plug it in.

### Step 1: Enable Developer Mode

1. Turn the Chromebook off.
2. Hold **Esc + Refresh + Power**. The recovery screen appears.
3. Press **Ctrl + D**, then **Enter** to confirm. The device **erases local data** and reboots into Developer Mode.
4. At every boot you will see a screen saying "OS verification is OFF". This is normal. Press **Ctrl + D** to continue, or wait about 30 seconds.
5. Finish the ChromeOS first-run setup and sign in.

### Step 2: Install Linux (Crostini) and get the project

1. In ChromeOS: **Settings → About ChromeOS → Developers → Linux development environment → Set up**. Give it **at least 20 GB** of disk space.
2. Open the **Terminal** app, then:

```bash
sudo apt update
sudo apt install -y git
git clone https://github.com/jimmey7750-lgtm/kali-linux-arm64-asus-chromebook-cm1406.git
cd kali-linux-arm64-asus-chromebook-cm1406
```

### Step 3: Run the audit (read-only)

```bash
bash install.sh audit
```

This identifies the environment, board, partitions and kernel, then runs the preflight checks. **Nothing is written** apart from reports in `output/`. Read the verdict at the end. Some data can only be collected from VT2; the script prints the exact commands to run there.

### Step 4: Collect the data that needs VT2

1. Press **Ctrl + Alt + Refresh** to open the **VT2** text console (this is the key sequence used in [`docs/INSTALL.md`](docs/INSTALL.md); it corresponds to `Ctrl + Alt + F2`, so try that if nothing happens).
2. Log in as `chronos`. If a password is required, follow the on-screen instructions or the ChromeOS developer documentation to set one.
3. Run the VT2 command block printed by `hardware-report.sh` during the audit.
4. Once you have confirmed that the board is `google,tarkin`, record it:

```bash
bash scripts/verify.sh attest board
```

5. Go back to ChromeOS with **Ctrl + Alt + F1** (the Back key on the top row).

> VT2 has no `git` and no `python3`. That is why the project is built in Crostini and copied over (Step 6).

### Step 5: Build the Kali rootfs (in Crostini)

```bash
sudo apt install -y debootstrap curl gpg
sudo bash install.sh preparation
```

This downloads Kali (checksums verified), builds a `kali-rolling` arm64 rootfs in `build/rootfs/` and configures APT, locale (`fr_FR.UTF-8`), timezone (`Europe/Paris`), AZERTY keyboard, a `kali` user with `sudo`, NetworkManager and the XFCE desktop. It takes a while and needs about 10 to 12 GB. You may be asked to choose a password for the `kali` user. The `root` account is locked; use `sudo`.

> To change language, timezone, keyboard or user name, edit `config/device.conf` **before** running this step.

Then export the rootfs so VT2 can read it. First share the **Downloads** folder with Linux (in the Files app: right-click *Downloads* → **Share with Linux**), then:

```bash
sudo tar -cJf /mnt/chromeos/MyFiles/Downloads/kali-rootfs-cm1406.tar.xz -C build rootfs
```

Also download the project as a ZIP so VT2 can use it: on GitHub, click **Code → Download ZIP**. It lands in *Downloads*.

### Step 6: Prepare the USB drive (in VT2)

1. Plug in the **USB drive** you are ready to erase.
2. Open **VT2** (Ctrl + Alt + Refresh, as in Step 4) and run:

```bash
sudo -i                                   # or prefix each command with sudo
cd /var/tmp
unzip /home/chronos/user/MyFiles/Downloads/kali-linux-arm64-asus-chromebook-cm1406-main.zip
cd kali-linux-arm64-asus-chromebook-cm1406-main

# Create the signed kernel (dry-run first, then for real)
bash scripts/configure-boot.sh --usb
bash scripts/configure-boot.sh --usb --execute

# Put the rootfs in place
mkdir -p build/rootfs
tar -xJf /home/chronos/user/MyFiles/Downloads/kali-rootfs-cm1406.tar.xz -C build/rootfs --strip-components=1
```

3. **Identify your USB drive carefully.** It must **not** be `mmcblk0` (the internal drive, which the installer refuses anyway):

```bash
lsblk -o NAME,SIZE,MODEL,TRAN
```

The USB drive is usually `/dev/sda`. Check the size and the model before going further.

### Step 7: Write Kali to the USB drive

Without `--execute` the script only prints the plan. Read it first:

```bash
bash install.sh usb --target /dev/sdX
```

If everything looks right (right device, right size), execute it. You will have to type a confirmation, and **the drive is erased**:

```bash
bash install.sh usb --target /dev/sdX --execute
```

Replace `/dev/sdX` with your actual device. Copying the rootfs takes about 5 to 20 minutes depending on the drive.

### Step 8: Boot Kali

1. Leave the USB drive plugged in and reboot.
2. On the "OS verification is OFF" screen, press **Ctrl + U** (not Ctrl + D) to boot from USB.
3. Log in as `kali` (or the user you configured) with the password you chose.

Then check that the hardware works:

```bash
ip a                                  # Wi-Fi (MT7925), usually wlan0
nmcli device wifi connect "SSID" password "PASSWORD"
ls /dev/dri /dev/mali0                # GPU
cat /proc/asound/cards                # audio card: mt8189_rt5650
```

Test the keyboard, touchpad, display and sound. If it all works, create the marker the internal mode requires, then go back to ChromeOS (reboot without the USB, or **Ctrl + D**) and attest the test from VT2:

```bash
# On Kali
echo 'kali-cm1406 usb boot test' | sudo tee /.kali-cm1406-usb-boot

# Later, in ChromeOS VT2, from the project folder
bash scripts/verify.sh attest usb-test
```

**That is a complete, working USB installation.** Kali updates normally with `sudo apt update && sudo apt full-upgrade`.

### Step 9: Internal installation (locked, optional)

Installing Kali on the internal eMMC is **blocked** until all of these conditions are met: board identity confirmed, partition map confirmed, boot chain understood, **internal boot demonstrated**, USB test passed, verified backups (sha256), a ChromeOS recovery USB ready, a documented recovery plan, and your explicit authorization. Check the state with:

```bash
sudo bash scripts/verify.sh check-internal-gate
```

Only once it passes:

```bash
sudo bash install.sh internal                  # refuses (exit code 2) while conditions are missing
sudo bash scripts/install-internal.sh          # shows the plan (dry-run)
sudo bash scripts/install-internal.sh --execute
```

The full procedure, including the risk-free `tries=1` internal boot test, is in [`docs/BOOT.md`](docs/BOOT.md) and [`docs/INSTALL.md`](docs/INSTALL.md). **Do not skip it.**

---

## `install.sh` modes

| Mode | Level | What it does | What it does not do |
|---|---|---|---|
| `audit` *(default)* | read-only | Identifies environment, board, partitions, kernel; runs preflight and produces verdicts | No writes |
| `preparation` | writes to `build/` only | Downloads (checksums verified), builds a `kali-rolling` arm64 rootfs, configures APT, locale, sudo and XFCE | Touches no partition |
| `usb` | erases the **chosen** USB drive | GPT + repacked kernel + Kali rootfs + checks | Never touches the eMMC |
| `internal` | **LOCKED** | Refuses until the 9 conditions are met, then a separate typed confirmation | No writes while locked |

Other command: `sudo bash uninstall.sh --disable-boot [--wipe-kali-part DEV]` to return to ChromeOS cleanly.

## Repository layout

```
.
├── install.sh              # Entry point: audit | preparation | usb | internal
├── uninstall.sh            # Clean return to ChromeOS (GPT priorities, flags)
├── config/
│   └── device.conf         # Device values + evidence labels
├── scripts/                # lib.sh + audit, boot and recovery scripts
├── tests/                  # 4 suites + runner
├── docs/                   # Technical documentation
├── logs/  build/  output/  # Logs, artifacts and reports (git-ignored)
└── .state/                 # Attestations and internal-mode lock (git-ignored)
```

## Documentation

> The in-depth documents in `docs/` are written in French.

| File | Contents |
|---|---|
| [`docs/FEASIBILITY.md`](docs/FEASIBILITY.md) | Verdict per route (A / B / C) and reasoning |
| [`docs/HARDWARE.md`](docs/HARDWARE.md) | Board hardware identity, with evidence status |
| [`docs/BOOT.md`](docs/BOOT.md) | Boot chain, Developer Mode, repacked kernel |
| [`docs/INSTALL.md`](docs/INSTALL.md) | Usage modes and phase-by-phase procedure |
| [`docs/COMPATIBILITY.md`](docs/COMPATIBILITY.md) | What works and what does not |
| [`docs/RECOVERY.md`](docs/RECOVERY.md) | Recovery procedures and return to ChromeOS |
| [`docs/REPO-ANALYSIS.md`](docs/REPO-ANALYSIS.md) | Analysis of the reference repository |
| [`docs/EXAMPLE-*.txt`](docs/) | Example outputs (sandbox) |

## Tests

```bash
bash tests/run-tests.sh
```

The four suites cover environment detection, preflight, configuration and the **refusal of destructive operations**.

State on 2026-11-29, in an x86_64 sandbox (no real hardware):

- `bash -n`: 21/21 scripts valid
- `tests/run-tests.sh`: **4/4 PASS**
- `install.sh audit`: executed end to end

## Known limitations

- The kernel is the ChromeOS one (repacked, never replaced).
- No suspend.
- No hardware video decoding.
- Accelerated GPU (libmali / KBase) is planned for phase 2. The first version uses software rendering.
- Wi-Fi **monitor mode and packet injection** on the MT7925 are **unverified**. Do not rely on them for audits until you have tested them.
- The first boot shows "OS verification is OFF" (normal in Developer Mode).
- A school- or company-managed Chromebook may forbid Developer Mode.

## Going back to ChromeOS

The project is designed to be reversible.

- **Quick:** unplug the USB drive and reboot, or press **Ctrl + D** at the Developer Mode screen.
- **Make ChromeOS the default again:** with the USB install there is nothing to disable, just unplug the drive. `sudo bash uninstall.sh --disable-boot` sets the priority of an internal `KERN-KALI` partition to 0 when one exists and sets `dev_boot_signed_only=1`, which also blocks booting Kali from USB.
- **Kali kernel does not boot:** it is written with `-S 0 -T 1`, so the firmware tries it once, then **falls back automatically to the ChromeOS kernel**.
- **ChromeOS itself is broken:** use the recovery USB from Step 0. Hold **Esc + Refresh + Power**, insert the drive and follow the prompts. **This re-images the whole disk** (Kali and ChromeOS data are lost), but the firmware is never reflashed and stays functional.

Details for every level are in [`docs/RECOVERY.md`](docs/RECOVERY.md).

## Troubleshooting

| Problem | What to try |
|---|---|
| `git: command not found` | `sudo apt install -y git` (in Crostini) |
| Developer Mode option is missing | The device is probably managed by an organization |
| USB drive does not boot | Press **Ctrl + U** (not Ctrl + D); check that the kernel was written with `configure-boot.sh --usb --execute` |
| Blank screen or freeze after boot | Reboot, go back to ChromeOS, then read `sudo tail -n 80 /sys/fs/pstore/console-ramoops-0` (do a **warm reset**; a long Power press clears it) |
| No Wi-Fi | `ip a`, then `nmcli device wifi connect "SSID"`; check that `/lib/firmware/mediatek/mt7925/` exists |
| `install.sh usb` refuses the target | Normal if you passed `mmcblk0`. Use the USB device from `lsblk` |
| Not enough space while building | Grow the Linux disk: Settings → About ChromeOS → Developers → Linux → Disk size |

## Contributing

Feedback is very welcome, especially **results on real CM1406 hardware**:

1. Run `bash install.sh audit` and open an *issue* with the reports from `output/` (remove personal data first).
2. Share the output of `crossystem hwid` and `lsblk` from VT2. These are still **UNVERIFIED** for other units.
3. For code changes, run `bash tests/run-tests.sh` before opening a *pull request*.

## Credits

The boot method (devkeys repack, flags set to 0, `Ctrl+U`, audio UCM, touchpad quirks) is documented by:

- [codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh](https://github.com/codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh) (MIT licence)
- [zoan37/lenovo-slim3-chromebook-omarchy](https://github.com/zoan37/lenovo-slim3-chromebook-omarchy)

This project reinterprets those mechanisms for **Kali / Debian ARM64**, with stronger safeguards and a locked internal mode.

Kali Linux is a trademark of OffSec. This project is not affiliated with OffSec, ASUS or Google.

Méthode de boot (devkeys repack, flags 0, Ctrl+U, UCM audio, quirks touchpad) documentée
par [codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh](https://github.com/codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh)
(MIT) et son fond [zoan37/lenovo-slim3-chromebook-omarchy](https://github.com/zoan37/lenovo-slim3-chromebook-omarchy).
Ce projet réinterprète ces mécanismes pour **Kali/Debian ARM64** avec des garde-fous
renforcés et un mode interne verrouillé.
