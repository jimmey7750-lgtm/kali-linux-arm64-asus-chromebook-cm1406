# BOOT.md — The ChromeOS external-boot mechanism

Kali Tarkin **reuses the boot architecture of the reference project**
[boot-arch-linux-on-CM1406-asus-without-using-ssh](https://github.com/codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh)
(v1.60, commit `f2dbc48`) — no new bootloader is introduced.

## Boot chain

```
ChromeOS firmware (depthcharge)
  └─ Ctrl+U at the "OS verification is OFF" screen  (Developer Mode)
       └─ /dev/sdX1  — ChromeOS GPT "kernel" partition (type fe3a2a5d-…, label KERN-A)
            └─ ChromeOS kernel, re-signed with the developer keys (futility vbutil_kernel)
                 └─ cmdline: root=PARTUUID=%U/PARTNROFF=1  → finds /dev/sdX2 (label KALI)
                      └─ systemd on the Kali ARM64 rootfs
```

## Why this design

- The firmware only boots kernels signed with keys it trusts. The reference project's
  approach re-signs the **stock ChromeOS kernel** (already trusted) with the developer
  keys available in ChromeOS — no arbitrary kernel, no bootloader replacement.
- The kernel and its modules/firmware are copied **from the running ChromeOS**, so
  `uname -r`, `/lib/modules` and `/lib/firmware` always match (no module mixing).
- `root=PARTUUID=%U/PARTNROFF=1` lets the kernel locate the root partition
  immediately after the kernel partition regardless of `sdX`/`nvmeXnX` naming.

## GPT layout of the stick

| # | Type | Label | Size | Attributes |
|---|------|-------|------|------------|
| 1 | ChromeOS kernel (`fe3a2a5d-4f32-41a7-b725-accc3285a309`) | `KERN-A` | 64 MiB | priority 15, attempts 1, successful 1 |
| 2 | data (ext4) | `KALI` | rest | — |

## Firmware flags

Set by the installer (and by `scripts/configure-boot.sh --flags`):

```sh
crossystem dev_boot_external=1   # or dev_boot_usb=1, depending on firmware
crossystem dev_boot_signed_only=0
```

Restored to defaults with `sudo bash uninstall.sh --disable-boot`.

## Cmdline (normal mode)

```
console= loglevel=7 init=/sbin/init root=PARTUUID=%U/PARTNROFF=1 rootwait rw noinitrd
net.ifnames=0 lsm=capability,landlock,yama,bpf cpuidle.governor=teo irqchip.gicv3_pseudo_nmi=1
```

Modes `debug` / `probe` / `same` are available via
`sudo bash scripts/configure-boot.sh --cmdline MODE /dev/sdX1` (adapted from the
reference `set-cmdline.sh`).

## Verification

```sh
sudo bash scripts/verify-kernel.sh /dev/sdX1   # signature + size + CGPT attributes
sudo bash scripts/check-usb.sh                 # full stick health check
```

The kernel image is re-read from the stick after writing and verified byte-for-byte
plus re-checked with `futility vbutil_kernel --verify`. If any check fails, the
installer stops and does not claim success.
