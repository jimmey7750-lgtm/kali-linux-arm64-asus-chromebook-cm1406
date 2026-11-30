#!/usr/bin/env bash
# shellcheck shell=bash
#
# scripts/lib/storage.sh — external storage discovery for Kali Tarkin.
# USB sticks and external USB SSDs only. The internal eMMC is never a candidate.

# kt_discover_usb_disks
#   Prints one line per candidate disk:  dev <TAB> vendor <TAB> model <TAB> size_bytes <TAB> transport
#   Uses sysfs USB symlink + lsblk; never returns the internal eMMC.
kt_discover_usb_disks() {
  local d name vendor model size transport
  for d in /sys/block/sd*; do
    [[ -e "$d" ]] || continue
    [[ "$(readlink -f "$d")" == *"/usb"* ]] || continue
    name="$(basename "$d")"
    dev="/dev/$name"
    vendor="$(cat "$d/device/vendor" 2>/dev/null | tr -s ' ')"
    model="$(lsblk -dno MODEL "$dev" 2>/dev/null | tr -s ' ')"
    size="$(lsblk -b -dno SIZE "$dev" 2>/dev/null)"
    transport="$(lsblk -dno TRAN "$dev" 2>/dev/null | tr -s ' ')"
    [[ -z "$size" ]] && size=0
    printf '%s\t%s\t%s\t%s\t%s\n' "$dev" "${vendor:-?}" "${model:-?}" "$size" "${transport:-usb}"
  done
}

kt_disk_capacity_gib() {
  local bytes
  bytes="$(lsblk -b -dno SIZE "$1" 2>/dev/null || echo 0)"
  (( bytes )) || bytes=0
  echo $(( bytes / 1073741824 ))
}

# kt_storage_discovery  — human-friendly listing used by the installer prompt.
kt_storage_discovery() {
  local n=0 dev vendor model size_gib transport
  echo "KALI TARKIN — STORAGE DISCOVERY"
  local have=0
  while IFS=$'\t' read -r dev vendor model size transport; do
    have=1
    n=$((n+1))
    size_gib=$(( ${size:-0} / 1073741824 ))
    local kind="USB"
    case "$transport" in
      usb) kind="USB";;
      *)   kind="${transport:-USB}";;
    esac
    printf '  %d. %s %s — %s GiB  [%s]\n' "$n" "${vendor:-}" "${model:-}" "$size_gib" "$kind"
  done < <(kt_discover_usb_disks)
  if (( ! have )); then
    echo "  (no external USB storage detected — plug a stick or SSD and wait 5s)"
  fi
}

# kt_pick_disk_by_index <index>  -> dev path or empty
kt_pick_disk_by_index() {
  local i=0
  while IFS=$'\t' read -r dev _; do
    i=$((i+1))
    [[ "$i" == "$1" ]] && { printf '%s' "$dev"; return 0; }
  done < <(kt_discover_usb_disks)
  return 1
}

# kt_is_usb_disk <dev>  — true if the whole disk is exposed via USB
kt_is_usb_disk() {
  local name="${1##*/}" sys="${TARKIN_SYS:-/sys}"
  [[ -e "$sys/block/$name" ]] || return 1
  [[ "$(readlink -f "$sys/block/$name")" == *"/usb"* ]]
}
