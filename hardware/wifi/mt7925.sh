#!/bin/bash
# hardware/wifi/mt7925.sh — MediaTek MT7925 Wi-Fi bring-up for the CM1406.
# Called at install time (firmware staging) and at runtime (module load).
# Source of truth for the MT7925 handling; the Kali stick copies this file to
# /usr/local/libexec/tarkin/hardware/wifi/mt7925.sh.
set -u

FIRMWARE_BLOBS=(WIFI_MT7925_PATCH_MCU_1_1_hdr.bin WIFI_RAM_CODE_MT7925_1_1.bin BT_RAM_CODE_MT7925_1_1_hdr.bin)
FIRMWARE_BASE="https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/mediatek/mt7925"

# mt7925_ensure_firmware <root>  — stage missing blobs under <root>/usr/lib/firmware/updates
mt7925_ensure_firmware() {
  local root="${1:-/}"
  local dir="$root/usr/lib/firmware/updates/mediatek/mt7925" b
  mkdir -p "$dir"
  for b in "${FIRMWARE_BLOBS[@]}"; do
    if [[ ! -s "$dir/$b" ]]; then
      # already in ChromeOS firmware? copy from there first
      if [[ -s "/lib/firmware/mediatek/mt7925/$b" ]]; then
        cp -a "/lib/firmware/mediatek/mt7925/$b" "$dir/" && continue
      fi
      echo "[mt7925] fetching $b from linux-firmware..."
      curl -fsSL --max-time 90 "$FIRMWARE_BASE/$b" -o "$dir/$b" \
        || { rm -f "$dir/$b"; echo "[mt7925] WARN: could not fetch $b (Wi-Fi may not work)" >&2; }
    fi
  done
}

# mt7925_load_module  — load the driver on a running system
mt7925_load_module() {
  ip link set wlan0 up 2>/dev/null && return 0
  modprobe mt7925e 2>/dev/null || modprobe mt7925 2>/dev/null || true
  sleep 1
  ip link show wlan0 >/dev/null 2>&1
}

# Allow direct execution for debugging
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  case "${1:-status}" in
    firmware) mt7925_ensure_firmware "${2:-/}" ;;
    load)     mt7925_load_module && echo "wlan0 up" || { echo "wlan0 missing" >&2; exit 1; } ;;
    status)   ls /sys/class/net/wlan0 >/dev/null 2>&1 && echo "wlan0 present" || echo "wlan0 absent"
              find /lib/firmware /usr/lib/firmware -iname '*mt7925*' 2>/dev/null | head -n 5 ;;
    *) echo "usage: mt7925.sh [firmware [root]|load|status]" >&2; exit 1 ;;
  esac
fi
