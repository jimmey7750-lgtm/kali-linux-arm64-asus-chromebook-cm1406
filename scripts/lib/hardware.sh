#!/usr/bin/env bash
# shellcheck shell=bash
#
# scripts/lib/hardware.sh — CM1406 hardware identification and reporting.
# Adapted to report the same facts the reference preflight reported, plus the
# extra fields the Kali Tarkin diagnostic requires.

# kt_check_compatible  -> 0 if /proc/device-tree/compatible lists google,tarkin
# (TARKIN_PROC lets the mocked tests point at a fake device-tree)
kt_check_compatible() {
  local compat dt="${TARKIN_PROC:-/proc}/device-tree"
  compat="$(tr '\0' ' ' 2>/dev/null < "$dt/compatible" || true)"
  [[ "$compat" == *google,tarkin* ]]
}

kt_board_compatible() { tr '\0' '\n' 2>/dev/null < "${TARKIN_PROC:-/proc}/device-tree/compatible" | sed '/^$/d'; }
kt_board_model()      { tr '\0' ' ' 2>/dev/null < "${TARKIN_PROC:-/proc}/device-tree/model" | sed 's/ *$//'; }
kt_kernel_version()   { uname -r; }
kt_cpu_arch()         { uname -m; }

kt_ram_mib() {
  local kb
  kb="$(awk '/^MemTotal:/{print $2}' /proc/meminfo 2>/dev/null || echo 0)"
  echo $(( kb / 1024 ))
}

kt_chromeos_version() {
  local f="/etc/lsb-release"
  [[ -r "$f" ]] || { echo "unknown (not ChromeOS host)"; return 0; }
  awk -F= '/^CHROMEOS_RELEASE_VERSION=/{print $2}' "$f"
}

kt_gpu_info() {
  # Mali-G57 MC2 on the CM1406. Report DRM devices and any Mali string in the tree.
  local s
  s="$(ls /sys/class/drm 2>/dev/null | tr '\n' ' ')"
  if grep -qi 'mali' /proc/device-tree/compatible 2>/dev/null; then
    echo "ARM Mali-G57 MC2 (from device-tree); DRM: ${s:-none}"
  else
    echo "DRM devices: ${s:-none}"
  fi
}

kt_wifi_info() {
  local ifs n
  ifs=""
  for n in /sys/class/net/wlan* /sys/class/net/wl*; do
    [[ -e "$n" ]] || continue
    ifs+="$(basename "$n") "
  done
  if compgen -G '/sys/class/net/*/device' > /dev/null 2>&1 \
     && grep -qi mt7925 /sys/class/net/*/device/uevent 2>/dev/null; then
    echo "MediaTek MT7925 (${ifs:-wlan0})"
  elif [[ -n "$ifs" ]]; then
    echo "Wi-Fi interface(s): ${ifs}"
  else
    echo "no wlan interface seen"
  fi
}

kt_bt_info() {
  if command -v btmgmt >/dev/null 2>&1; then
    echo "btmgmt available"
  elif compgen -G '/sys/class/bluetooth/*' > /dev/null 2>&1; then
    echo "Bluetooth controller present: $(ls /sys/class/bluetooth 2>/dev/null | tr '\n' ' ')"
  else
    echo "no Bluetooth controller seen"
  fi
}

kt_audio_info() {
  if [[ -r /proc/asound/cards ]]; then
    awk '{$1=$1};1' /proc/asound/cards | sed '/^$/d' | head -n 20 | tr '\n' ';'
    echo
  else
    echo "no /proc/asound/cards"
  fi
}

kt_input_info() {
  local kb tp
  kb="$(grep -c -i 'keyboard' /proc/bus/input/devices 2>/dev/null || echo 0)"
  tp="$(grep -c -i 'touchpad\|trackpad' /proc/bus/input/devices 2>/dev/null || echo 0)"
  echo "keyboard entries: $kb, touchpad entries: $tp"
}

# kt_detect_hardware_report  — prints a masked hardware report to STDOUT.
kt_detect_hardware_report() {
  echo "== board compatible =="
  kt_board_compatible
  echo "== model ==";            kt_board_model
  echo "== kernel ==";           kt_kernel_version
  echo "== arch ==";             kt_cpu_arch
  echo "== ChromeOS ==";        kt_chromeos_version
  echo "== RAM (MiB) ==";       kt_ram_mib
  echo "== GPU ==";             kt_gpu_info
  echo "== Wi-Fi ==";           kt_wifi_info
  echo "== Bluetooth ==";       kt_bt_info
  echo "== Audio ==";           kt_audio_info
  echo "== Input ==";           kt_input_info
}

# kt_hardware_supported  -> 0 when this is a google,tarkin board (the only supported one)
kt_hardware_supported() { kt_check_compatible; }
