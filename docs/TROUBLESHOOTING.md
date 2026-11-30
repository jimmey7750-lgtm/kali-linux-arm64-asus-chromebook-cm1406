# TROUBLESHOOTING — Kali Tarkin

## Installer problems

### "This is not a google,tarkin board"
The project targets only the ASUS CM1406. Nothing was written. Do not force it on other
machines (`FORCE_BOARD=1` exists for development only).

### "Target is not a whole disk" / "not identified as a USB device"
Pass the whole disk (`/dev/sdX`), not a partition (`/dev/sdX1`). NVMe-in-USB enclosures
appear as `/dev/nvme0n1` only if exposed over USB — sysfs must show the USB path.

### "…is in use by…" during install
Close programs using the stick (Crosh/Crostini mounts, file managers), eject it, plug it
back in, rerun `sudo bash install.sh` (it resumes).

### Package install failed (network)
The installer keeps going but warns and exits non-zero at the end. Fix the network, then
rerun `sudo bash install.sh` — it resumes at the package step only.

### Wrong keyboard layout
`sudo bash install.sh --keymap fr` on a fresh install, or on an installed stick:
`sudo dpkg-reconfigure keyboard-configuration`.

## Boot problems

### Ctrl+U does nothing
1. Confirm Developer Mode (`crossystem mainfw_type` should say `developer`).
2. `sudo bash scripts/repair-boot.sh` — restores flags and attributes.
3. Flags are in NVRAM: power-cycle after setting them.

### Black screen for >3 minutes
Power off, boot ChromeOS, then:
```sh
sudo bash scripts/check-usb.sh          # health check
sudo bash scripts/verify-kernel.sh /dev/sdX1
sudo bash scripts/repair-rootfs.sh /dev/sdX
```
Common cause: interrupted install (rerun `install.sh --resume`) or a corrupted ext4
(rebuild: `install.sh --fresh`).

### "Cannot find root file system"
fstab/PARTUUID mismatch → `sudo bash scripts/repair-rootfs.sh /dev/sdX` rewrites fstab
from the real partition UUID.

## Inside Kali

### No Wi-Fi
```sh
sudo tarkin-wifi --scan
sudo tarkin-wifi "Network"
dmesg | grep -i mt7925        # firmware errors?
```

### No desktop / wrong session
```sh
sudo kali-tarkin-desktop          # choose: xfce | hyprland | terminal
tarkin-session                    # start the configured session
```

### Slow / no GPU
```sh
tarkin-gpu-check
```
If acceleration is not verified you are on software rendering — expected fallback,
see [GPU.md](GPU.md).

### First boot failed
```sh
sudo journalctl -u tarkin-firstboot
cat /var/lib/kali-tarkin/firstboot.reason
sudo kali-tarkin-desktop          # retry manually
```

### apt wants to install a kernel
It cannot: `linux-image-*` is pinned to priority -1 in
`/etc/apt/preferences.d/99-kali-tarkin-no-kernel`. If that file is missing,
`update-kali` refuses to run — restore it with `scripts/repair-rootfs.sh`.

## Collecting a report

```sh
bash scripts/diagnostic.sh > diag.txt     # from ChromeOS or Kali, masked
```
