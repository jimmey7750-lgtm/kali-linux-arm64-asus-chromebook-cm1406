#!/usr/bin/env bash
# shellcheck shell=bash
#
# install/storage.sh — ChromeOS GPT layout for the external stick (ADAPTED FROM the
# reference installer's partitioning step). Layout:
#   partition 1: ChromeOS kernel  (type fe3a2a5d-...; label KERN-A; priority 15)
#   partition 2: data / ext4      (label KALI; the Kali root filesystem)
# This is the format the CM1406 firmware expects; we do NOT use a generic EFI partition.

KALI_PARTLABEL="KALI"

kt_stick_part1() { tarkin_part "$1" 1; }
kt_stick_part2() { tarkin_part "$1" 2; }

# kt_partition_stick <dev>
# Wipes and (re)creates the GPT + partitions. Idempotent enough for resume (caller
# checks STEP_partition first). Echoes nothing on success; returns 1 on failure.
kt_partition_stick() {
  local dev="$1"
  local total_sectors part2 expected2 size2 _

  total_sectors="$(blockdev --getsz "$dev")"
  # kernel p1: 64 MiB at sector 8192; root p2: rest (leave 1 MiB tail)
  (( total_sectors > 139264 + 4 * 2097152 )) || {
    echo "[-] $dev is too small; the system needs about 4 GiB (8 GiB+ recommended)." >&2; return 1; }

  echo "== Partitioning $dev (ChromeOS GPT: KERN-A + $KALI_PARTLABEL)..."
  cgpt create "$dev" || return 1
  cgpt boot -p "$dev" >/dev/null 2>&1 || true
  cgpt add -i 1 -t kernel -b 8192 -s 131072 -l KERN-A -S 1 -T 1 -P 15 "$dev" || return 1
  cgpt add -i 2 -t data -b 139264 -s $((total_sectors - 139264 - 2048)) -l "$KALI_PARTLABEL" "$dev" || return 1

  part2="$(kt_stick_part2 "$dev")"
  expected2=$((total_sectors - 139264 - 2048))
  for _ in 1 2 3 4 5; do
    kt_reread_partition_table "$dev" || true
    size2="$(blockdev --getsz "$part2" 2>/dev/null || echo 0)"
    (( size2 >= expected2 - 4096 )) && break
    sleep 2
  done
  (( size2 >= expected2 - 4096 )) || {
    echo "[-] Kernel still sees the OLD partition table on $part2 ($size2 vs ~$expected2)." >&2; return 1; }
  return 0
}

# kt_reread_partition_table <dev>
kt_reread_partition_table() {
  local dev="$1"
  sync
  blockdev --flushbufs "$dev" 2>/dev/null || true
  if command -v partx >/dev/null 2>&1 && partx -u "$dev" 2>/dev/null; then :;
  elif command -v partprobe >/dev/null 2>&1 && partprobe "$dev" 2>/dev/null; then :;
  else blockdev --rereadpt "$dev" 2>/dev/null || true
  fi
  udevadm settle --timeout=15 2>/dev/null || sleep 2
}

# kt_format_root <part2>
# Formats the data partition as ext4 with the KALI label.
kt_format_root() {
  local part2="$1"
  echo "== Formatting $part2 as ext4 (label $KALI_PARTLABEL)..."
  mkfs.ext4 -F -L "$KALI_PARTLABEL" "$part2" || return 1
  return 0
}

# kt_stick_partuuid <dev>  -> prints the PARTUUID of partition 2 (the root)
kt_stick_partuuid() { cgpt show -i 2 -u "$1" 2>/dev/null | tr '[:upper:]' '[:lower:]'; }
