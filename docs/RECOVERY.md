# RECOVERY.md — Recovery, repair and returning to ChromeOS

## Nothing here touches the internal eMMC

Every repair tool in this project operates on **external media only**. ChromeOS
partitions are never modified. If ChromeOS itself is broken, use the standard ChromeOS
recovery (USB recovery image from Google) — that is outside this project.

## Symptom → tool

| Symptom | Tool |
|---|---|
| Ctrl+U does nothing / flags lost | `sudo bash scripts/repair-boot.sh` |
| Stick kernel signature invalid | `sudo bash scripts/configure-boot.sh --cmdline normal /dev/sdX1` |
| Kali boots to emergency shell / wrong root | `sudo bash scripts/repair-rootfs.sh /dev/sdX` |
| General health check from ChromeOS | `sudo bash scripts/check-usb.sh /dev/sdX` |
| Full diagnostic for a bug report | `bash scripts/diagnostic.sh > diag.txt` |
| fstab PARTUUID mismatch | `repair-rootfs.sh` rewrites fstab from the real PARTUUID |
| First boot failed | `journalctl -u tarkin-firstboot`, then `sudo kali-tarkin-desktop` |

## Recovering from a failed install (ChromeOS side)

1. Boot ChromeOS normally (stick can stay connected).
2. Open VT2 (`Ctrl+Alt+↻`), log in, `sudo bash`.
3. `cd /var/tmp/kali-tarkin && sudo bash scripts/preflight-cm1406.sh`
4. If the state dir still exists, `sudo bash install.sh` offers `--resume`.
   Use `--fresh` to start over (clears `/var/tmp/kali-tarkin-install`).

## Returning to ChromeOS-only operation

```sh
# restore firmware flags to defaults (ChromeOS ignores the stick again)
sudo bash uninstall.sh --disable-boot

# optionally erase the stick entirely (typed confirmation required)
sudo bash uninstall.sh --wipe-kali-part /dev/sdX
```

ChromeOS internal partitions were never modified, so ChromeOS boots as before.

## Boot metadata quick reference

```sh
sudo bash scripts/verify-kernel.sh /dev/sdX1    # signature, size, CGPT attributes
cgpt show /dev/sdX                              # full GPT (read-only)
```

Expected: partition 1 type `fe3a2a5d-…`, label `KERN-A`, priority 15, successful 1;
partition 2 label `KALI`.

## Manual last-resort steps

If automatic repair cannot help:

1. Rebuild the stick on the Chromebook: `sudo bash install.sh --fresh`.
2. Check the Developer Mode screen really offers Ctrl+U (`crossystem` output in
   `repair-boot.sh`).
3. Never "fix" internal ChromeOS partitions — this project forbids it.
