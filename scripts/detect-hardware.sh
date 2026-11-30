#!/usr/bin/env bash
set -euo pipefail
# scripts/detect-hardware.sh — full hardware report of the CM1406 (masked: no MACs,
# no Wi-Fi passphrases, no private network details). Read-only.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/chromeos.sh
. "$REPO_ROOT/scripts/lib/chromeos.sh"
# shellcheck source=lib/logging.sh
. "$REPO_ROOT/scripts/lib/logging.sh"
# shellcheck source=lib/hardware.sh
. "$REPO_ROOT/scripts/lib/hardware.sh"

kt_banner "hardware report"
echo "(network identifiers and secrets are masked)"
kt_detect_hardware_report | kt_mask_secrets
echo "== external storage =="
lsblk -d -o NAME,SIZE,TRAN,MODEL 2>/dev/null | sed 's/^/  /'
echo "== DRM =="
for c in /sys/class/drm/card*/device/uevent; do
  [[ -r "$c" ]] || continue
  echo "  $(dirname "$c" | xargs basename): $(grep -E 'DRIVER|PCI_ID' "$c" 2>/dev/null | tr '\n' ' ')"
done
echo "== power =="
[[ -d /sys/class/power_supply ]] && for p in /sys/class/power_supply/*; do
  [[ -e "$p/type" ]] && echo "  $(basename "$p"): $(cat "$p/type" 2>/dev/null) present=$(cat "$p/present" 2>/dev/null || echo '?')"
done
exit 0
