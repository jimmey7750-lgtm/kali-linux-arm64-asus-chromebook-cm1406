#!/usr/bin/env bash
set -euo pipefail
# scripts/detect-storage.sh — list external USB disks that may be used as Kali targets.
# Read-only. Never prints the internal eMMC as a candidate; shows blockers per disk.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/chromeos.sh
. "$REPO_ROOT/scripts/lib/chromeos.sh"
# shellcheck source=lib/logging.sh
. "$REPO_ROOT/scripts/lib/logging.sh"
# shellcheck source=lib/storage.sh
. "$REPO_ROOT/scripts/lib/storage.sh"

kt_banner "storage discovery"
mapfile -t DISKS < <(kt_discover_usb_disks)
if (( ${#DISKS[@]} == 0 )); then
  echo "No external USB storage detected. Plug a USB stick or external SSD in and wait ~5s."
  exit 0
fi
n=0
for line in "${DISKS[@]}"; do
  IFS=$'\t' read -r dev vendor model size transport <<<"$line"
  n=$((n+1)); gib=$(( size / 1073741824 ))
  printf '%d. %s %s — %s GiB  [%s]  %s\n' "$n" "$vendor" "$model" "$gib" "$transport" "$dev"
  if tarkin_is_safe_usb_disk "$dev" 2>/dev/null; then
    printf '     partitions: %s\n' "$(lsblk -nro NAME,SIZE,FSTYPE,LABEL "$dev" 2>/dev/null | sed 's/^/       /' | tr '\n' ';' | sed 's/;$//')"
    blockers="$(tarkin_stick_blockers "$dev" 2>/dev/null || true)"
    if [[ -n "$blockers" ]]; then
      echo "     in use by:"
      printf '%s\n' "$blockers" | cut -f2- | sed 's/^/       - /'
    else
      echo "     state: free"
    fi
  else
    echo "     [refused as target] $(tarkin_is_safe_usb_disk "$dev" 2>&1 | head -n1)"
  fi
done
echo
echo "Internal ChromeOS disk (NEVER a target): $(rootdev -s -d 2>/dev/null || echo 'unknown (not on ChromeOS)')"
exit 0
