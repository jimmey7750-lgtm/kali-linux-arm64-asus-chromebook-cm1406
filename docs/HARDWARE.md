# HARDWARE.md — CM1406 hardware support matrix

Target: **ASUS Chromebook CM1406** — board `google,tarkin`, MediaTek MT8189, ARM Mali-G57
MC2, 4/8 GiB LPDDR5X, eMMC (internal, never used), MT7925 Wi-Fi/BT combo.

Status legend (never overstate):

| Status | Meaning |
|---|---|
| **verified** | tested working on Kali Tarkin on real hardware |
| **works-on-reference** | documented working on the Arch reference project |
| **adapted-untested** | ported to Kali, not yet validated on the device |
| **experimental** | available but may fail; fallback documented |
| **non-functional** | known not to work |

## Support matrix

| Component | Driver/firmware | Status | Notes |
|---|---|---|---|
| External USB boot | ChromeOS firmware + signed kernel | works-on-reference | re-signed at install; verified each install |
| Internal display | DRM/KMS (ChromeOS kernel) | adapted-untested | software rendering fallback |
| Backlight | `/sys/class/backlight` | adapted-untested | `tarkin-display up/down/set` |
| Wi-Fi (MT7925) | `mt7925e` + `mediatek/mt7925` firmware | works-on-reference | firmware staged at install (`hardware/wifi/mt7925.sh`) |
| Bluetooth (MT7925) | `btusb`/`mt7925` | experimental | `bluetoothctl` pairing |
| Speakers | PipeWire + ALSA | adapted-untested | `tarkin-audio-test` |
| Headphone jack | ALSA/UCM | experimental | no ChromeOS UCM under Kali |
| Microphone | ALSA | experimental | |
| Keyboard | `atkbd`/`hid` + top-row keys | adapted-untested | `hardware/keyboard/chromeos-keys.sh` |
| Touchpad | libinput | adapted-untested | `hardware/touchpad/libinput-local.conf` |
| GPU Mali-G57 | `panthor` + staged `libmali` | experimental | see [GPU.md](GPU.md) |
| Hyprland | wlroots + libmali | experimental | falls back to XFCE on failure |
| XFCE | modesetting/software | adapted-untested | recommended desktop |
| Firefox | `firefox-esr` | adapted-untested | |
| Suspend/resume | systemd | experimental | may not wake correctly |
| Touchscreen | — | non-functional | not present/validated on CM1406 |

## Hardware inventory tools

```sh
bash scripts/identify-device.sh    # board verdict (SUPPORTED / NOT SUPPORTED)
bash scripts/detect-hardware.sh    # masked full report
bash scripts/detect-storage.sh     # external disks + blockers
bash scripts/diagnostic.sh         # everything, for bug reports (masked)
```

All reports mask MAC addresses, Wi-Fi passphrases and private IP addresses.

## Rules honoured here

- No compatibility claim without a real test (matrix above).
- No GPU promise without `tarkin-gpu-check` evidence.
- The internal eMMC is never touched by any hardware tool.
