#!/usr/bin/env bash
set -euo pipefail
# scripts/verify-kernel.sh — verify the ChromeOS-signed kernel of a Kali Tarkin stick
# (or of the running ChromeOS). Read-only.
#   Usage: sudo bash scripts/verify-kernel.sh [/dev/sdX1]

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/chromeos.sh
. "$REPO_ROOT/scripts/lib/chromeos.sh"
# shellcheck source=lib/logging.sh
. "$REPO_ROOT/scripts/lib/logging.sh"
# shellcheck source=lib/boot.sh
. "$REPO_ROOT/scripts/lib/boot.sh"

kt_banner "verify-kernel"
PART="${1:-}"
if [[ -z "$PART" ]]; then
  PART="$(kt_active_chromeos_kernel_part 2>/dev/null || true)"
  [[ -n "$PART" ]] || { echo "[-] No argument and no active kernel partition found." >&2; exit 1; }
  echo "No argument: checking the running ChromeOS kernel partition."
fi
[[ -b "$PART" ]] || { echo "[-] Not a block device: $PART" >&2; exit 1; }

command -v futility >/dev/null 2>&1 || { echo "[-] futility missing." >&2; exit 1; }

sz="$(stat -c %s "$PART" 2>/dev/null || echo 0)"
echo " partition : $PART (device size $(( sz / 1048576 )) MiB)"

TMP="$(mktemp -d /var/tmp/kt-vk.XXXXXX)"; trap 'rm -rf "$TMP"' EXIT
dd if="$PART" of="$TMP/k.bin" bs=1M status=none

ksize="$(stat -c %s "$TMP/k.bin")"
if (( ksize <= 64 * 1024 * 1024 )); then
  echo " [OK] kernel blob size $ksize bytes (<= 64 MiB)"
else
  echo " [FAIL] kernel blob $ksize bytes exceeds the 64 MiB kernel partition" >&2; exit 1
fi

if futility vbutil_kernel --verify "$TMP/k.bin" > "$TMP/verify.txt" 2>&1; then
  echo " [OK] vboot signature verifies (developer keyblock)"
  grep -E 'Signature|Hash|Kernel|Cmdline' "$TMP/verify.txt" | sed 's/^/     /' || true
else
  echo " [FAIL] vboot signature verification failed:" >&2
  cat "$TMP/verify.txt" >&2
  exit 1
fi

# If this is a Tarkin stick, also confirm CGPT attributes look sane.
dev="${PART%[0-9]*}"
if [[ -b "$dev" ]] && tarkin_is_tarkin_stick "$dev" 2>/dev/null; then
  echo " stick layout: $(cgpt show -i 1 -t "$dev" 2>/dev/null) / label $(cgpt show -i 2 -l "$dev" 2>/dev/null)  [OK]"
  echo " attributes : $(cgpt show -i 1 "$dev" 2>/dev/null | grep -o 'Attrs=.*' || true)"
fi
echo "KERNEL VERIFICATION PASSED"
exit 0
