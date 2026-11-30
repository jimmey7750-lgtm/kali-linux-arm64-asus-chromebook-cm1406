# WIFI.md — Wi-Fi on the CM1406 (MediaTek MT7925)

Status: **works-on-reference** (documented on the Arch reference project), adapted for
Kali.

## Stack

| Layer | Component |
|---|---|
| Kernel module | `mt7925e` (ChromeOS kernel, reused) |
| Firmware | `/usr/lib/firmware/updates/mediatek/mt7925/*` |
| Supplicant | `wpa_supplicant` (minimal) / `NetworkManager` (desktop) |
| Tooling | `tarkin-wifi`, `iw`, `nmcli` |

## Firmware

The installer stages the three MT7925 blobs:

```
WIFI_MT7925_PATCH_MCU_1_1_hdr.bin
WIFI_RAM_CODE_MT7925_1_1.bin
BT_RAM_CODE_MT7925_1_1_hdr.bin
```

They are copied from the ChromeOS firmware tree when present, otherwise fetched from
the official `linux-firmware` repository over HTTPS (see `hardware/wifi/mt7925.sh`).
The preflight warns if none are found.

## Connecting

```sh
sudo tarkin-wifi --scan              # list networks
sudo tarkin-wifi "My Network"        # connect (passphrase prompted, never stored in argv)
sudo tarkin-wifi --status            # current state
```

During install, the saved ChromeOS Wi-Fi profile is reused automatically when available
(`/var/cache/shill/default.profile`), so most installs need no Wi-Fi input at all.

## First boot

First boot needs a network to finish the package installation. If it fails:

```sh
sudo tarkin-wifi "My Network"        # connect manually
sudo journalctl -u tarkin-firstboot  # see why it stopped
```

The attempt counter is capped (5); after that, run `sudo kali-tarkin-desktop` manually.

## Diagnostics

```sh
ip link                              # wlan0 present?
dmesg | grep -i mt7925               # firmware loaded?
tarkin-dns test                      # DNS resolution
tarkin-diag                          # full status
```

## Known limitations

- 6 GHz / Wi-Fi 7 features depend on the ChromeOS kernel's MT7925 support — untested.
- Bluetooth shares the MT7925 combo: see `bluetoothctl` (status: experimental).
