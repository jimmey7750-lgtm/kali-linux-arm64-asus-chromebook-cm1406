# kali-cm1406 — Native Kali Linux ARM64 on ASUS Chromebook CM1406

**A research and development project to run Kali Linux ARM64 as an independent operating system on the ASUS Chromebook CM1406 (MediaTek Kompanio 540 / MT8189).**

> **Core principle: succeed safely, or make no changes.**
>
> No destructive operation is performed by default. Internal installation remains locked until all nine security conditions have been independently verified. Chromebook firmware is never flashed or replaced.

---

## Project status

<badge color="warning">EXPERIMENTAL — HARDWARE VALIDATION REQUIRED</badge>

This project investigates the feasibility of running Kali Linux ARM64 on the ASUS Chromebook CM1406.

The intended approach is to reuse the existing ChromeOS boot infrastructure while providing an independent Kali Linux root filesystem.

The USB boot path is the first validation target. Internal eMMC installation is a separate, restricted development phase and is not considered proven.

## Target hardware

| Component | Target identification |
|---|---|
| Device | ASUS Chromebook CM1406 |
| Platform | Google Tarkin |
| SoC | MediaTek MT8189 |
| Marketing name | Kompanio 540 |
| Architecture | ARM64 / AArch64 |
| GPU | ARM Mali-G57 MC2 |
| Wi-Fi | MediaTek MT7925 |
| Storage | Internal eMMC |
| Operating system | Kali Linux ARM64 |

Actual hardware identifiers and component revisions must be confirmed on the target device.

## Feasibility assessment

| Approach | Current assessment |
|---|---|
| A — Kali root filesystem on USB, using the existing ChromeOS kernel | Initial development and validation target |
| B — Kali on internal eMMC while preserving ChromeOS | Unproven; requires independent boot and recovery validation |
| C — Alternative bootloader or complete firmware replacement | Out of scope |

The reference project demonstrates relevant boot techniques on the CM1406. However, a successful USB boot does not prove that internal boot will work.

**No internal installation should be attempted until the required boot, recovery, partition and security tests have passed.**

## Safety architecture

Safety is the primary design requirement.

- No firmware flashing.
- No automatic partitioning of internal storage.
- No automatic modification of ChromeOS partitions.
- No internal installation by default.
- Explicit target-device identification before destructive operations.
- Backup and SHA-256 verification before any authorized internal write.
- Separate simulation and execution stages.
- Typed confirmation for destructive operations.
- Recovery documentation and validation before internal installation.

The internal installation gate is implemented through:

```bash
sudo bash scripts/verify.sh check-internal-gate
```

The gate must reject installation if any required condition is missing or unverified.

## Installation modes

| Mode | Purpose | Expected behavior |
|---|---|---|
| `audit` | Hardware and environment inspection | Read-only |
| `preparation` | Build Kali ARM64 root filesystem | Writes only to project build directory |
| `usb` | Prepare an external USB installation | Destructive to the explicitly selected USB device only |
| `internal` | Experimental internal installation | Locked until all security checks pass |

### 1. Audit

The audit collects information about the host and target environment without modifying system configuration.

```bash
bash install.sh audit
```

### 2. Root filesystem preparation

Prepare a Kali Linux ARM64 root filesystem in the project build directory.

```bash
sudo apt install debootstrap curl gpg
bash install.sh preparation
```

The preparation process is intended to configure:

- Kali Rolling ARM64.
- French locale.
- AZERTY keyboard.
- Europe/Paris timezone.
- XFCE desktop environment.
- A regular user with sudo access.

### 3. USB boot validation

USB installation is intended to be the first real-device boot test.

```bash
sudo bash scripts/configure-boot.sh --usb
sudo bash install.sh usb --target /dev/sdX --execute
```

**WARNING:** The selected USB device will be erased. Verify its identity and capacity before proceeding. The internal eMMC must never be selected as the USB target.

### 4. Internal installation

Internal installation is experimental and locked by default.

```bash
sudo bash scripts/verify.sh check-internal-gate
```

A successful gate check is necessary but does not, by itself, establish that internal installation is safe. Hardware-specific validation and explicit authorization are also required.

## Known limitations

The following limitations are expected during early development:

- The existing ChromeOS kernel is intended to be reused.
- Hardware graphics acceleration is not guaranteed.
- Initial desktop operation may require software rendering.
- Hardware video decoding is not guaranteed.
- Suspend and resume support are not guaranteed.
- Wi-Fi, Bluetooth, audio, touchpad and other peripherals require individual validation.
- Developer Mode may be required for USB boot.
- Managed devices may prohibit Developer Mode.

## Project structure

```text
kali-cm1406/
├── README.md
├── install.sh
├── uninstall.sh
├── config/
│   └── device.conf
├── scripts/
│   ├── lib.sh
│   ├── audit.sh
│   ├── detect-hardware.sh
│   ├── verify.sh
│   └── ...
├── tests/
│   ├── run-tests.sh
│   └── ...
├── docs/
│   ├── FEASIBILITY.md
│   ├── HARDWARE.md
│   ├── BOOT.md
│   ├── COMPATIBILITY.md
│   ├── INSTALL.md
│   ├── RECOVERY.md
│   └── REPO-ANALYSIS.md
├── build/
├── logs/
├── output/
└── .state/
```

The actual repository structure may evolve during development.

## Documentation

| Document | Description |
|---|---|
| `docs/FEASIBILITY.md` | Technical feasibility and risks |
| `docs/HARDWARE.md` | Hardware identification and evidence |
| `docs/BOOT.md` | Boot process and validation |
| `docs/COMPATIBILITY.md` | Kernel, GPU, Wi-Fi and peripheral support |
| `docs/INSTALL.md` | Installation procedures |
| `docs/RECOVERY.md` | Recovery and rollback procedures |
| `docs/REPO-ANALYSIS.md` | Analysis of upstream reference projects |

## Evidence and testing policy

All technical claims must be classified according to their verification status:

- **CONFIRMED** — directly tested on the target hardware.
- **PROBABLE** — supported by credible technical evidence but not yet tested.
- **UNVERIFIED** — not yet independently checked.
- **BLOCKED** — cannot currently be implemented or validated.
- **UNSUPPORTED** — known not to work in the current configuration.

Tests performed in a development environment must not be presented as hardware validation.

## References and acknowledgements

This project builds on research and boot techniques documented in:

- [codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh](https://github.com/codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh)
- [zoan37/lenovo-slim3-chromebook-omarchy](https://github.com/zoan37/lenovo-slim3-chromebook-omarchy)

These projects are references for investigation. Their functionality must not automatically be assumed to work with Kali Linux.

## License

This project is released under the MIT License. See [LICENSE](LICENSE).

---

**Disclaimer:** This is an experimental community project. It is not affiliated with ASUS, Google, Kali Linux or MediaTek. Use at your own risk. Always maintain a verified recovery path before modifying boot configuration or storage.
