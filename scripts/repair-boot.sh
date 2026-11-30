#!/usr/bin/env bash
set -euo pipefail
# scripts/repair-boot.sh — repair the *boot* side of an external Kali Tarkin stick:
# USB boot flags, CGPT kernel attributes, kernel signature. ADAPTED FROM the reference
# scripts/repair-boot.sh (same checks and fixes; manual steps printed when automatic
# repair is impossible). Never touches internal ChromeOS partitions.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/chromeos.sh
. "$REPO_ROOT/scripts/lib/chromeos.sh"
# shellcheck source=lib/logging.sh
. "$REPO_ROOT/scripts/lib/logging.sh"
# shellcheck source=lib/boot.sh
. "$REPO_ROOT/scripts/lib/boot.sh"

kt_banner "repair-boot"
FAILS=0
ok()  { echo " [OK]   $1"; }
fix() { echo " [FIX]  $1"; }
bad() { echo " [FAIL] $1" >&2; FAILS=$((FAILS+1)); }

[[ "$EUID" -eq 0 ]] || { echo "[-] Run as root." >&2; exit 1; }

# --- 1. firmware flags ---------------------------------------------------------
echo "== USB boot flags"
FLAGS="$(tarkin_usb_boot_flags || true)"
if [[ -z "$FLAGS" ]]; then
  bad "this firmware exposes no USB boot flag — cannot boot external media (manual: check firmware/developer mode)"
else
  if tarkin_enable_usb_boot; then fix "dev_boot flags set to 1, dev_boot_signed_only=0"; else bad "could not set the USB boot flags (try manually: crossystem dev_boot_external=1 dev_boot_signed_only=0)"; fi
  echo "   now: $(tarkin_usb_boot_state 2>/dev/null) signed_only=$(crossystem dev_boot_signed_only 2>/dev/null)"
fi

# --- 2. stick selection --------------------------------------------------------
DEV="${1:-}"
if [[ -z "$DEV" ]]; then
  for d in $(tarkin_usb_disks); do tarkin_is_tarkin_stick "$d" 2>/dev/null && { DEV="$d"; break; }; done
fi
if [[ -z "$DEV" ]]; then
  echo
  echo "No Kali Tarkin stick detected. Plug the stick in and run:"
  echo "    sudo bash scripts/repair-boot.sh /dev/sdX"
  exit $(( FAILS ? 1 : 0 ))
fi
[[ -b "$DEV" ]] || { bad "not a block device: $DEV"; exit 1; }
P1="$(tarkin_part "$DEV" 1)"
echo "== stick $DEV"

# --- 3. kernel partition attributes -------------------------------------------
echo "== kernel partition attributes"
if [[ -b "$P1" ]]; then
  ATTRS="$(cgpt show -i 1 "$DEV" 2>/dev/null || true)"
  if grep -q 'Priority: *15' <<<"$ATTRS" && grep -q 'Successful: *1' <<<"$ATTRS"; then
    ok "priority=15 successful=1"
  else
    if kt_set_kernel_attrs "$DEV"; then fix "set priority=15, attempts=1, successful=1"; else bad "cgpt add failed for $P1"; fi
  fi
  # signature
  TMP="$(mktemp -d /var/tmp/kt-rb.XXXXXX)"; trap 'rm -rf "$TMP"' EXIT
  dd if="$P1" of="$TMP/k.bin" bs=1M status=none
  if futility vbutil_kernel --verify "$TMP/k.bin" >/dev/null 2>&1; then
    ok "kernel signature verifies"
  else
    bad "kernel signature INVALID — re-sign it:"
    echo "       sudo bash scripts/configure-boot.sh --cmdline normal $P1"
    echo "       (re-signs from the stock ChromeOS kernel with the developer keys)"
  fi
  if kt_kernel_size_ok "$TMP/k.bin"; then ok "kernel within 64 MiB"; else bad "kernel blob exceeds 64 MiB"; fi
else
  bad "kernel partition $P1 missing (re-create the stick: sudo bash install.sh)"
fi

# --- 4. manual steps ------------------------------------------------------------
if (( FAILS )); then
  cat <<'MANUAL'

Manual steps, if the automatic fixes were not enough:
 1. Verify the developer mode screen shows Ctrl+U (OS verification OFF).
 2. If the stick was built on another machine, rebuild it on the Chromebook:
        sudo bash install.sh
 3. If the flags do not stick: run `sudo crossystem` and confirm the values,
    then power-cycle (flags are stored in NVRAM).
 4. Never "fix" the internal ChromeOS partitions — this script does not touch them.
MANUAL
fi

echo
if (( FAILS )); then echo "REPAIR-BOOT: $FAILS problem(s) remain." >&2; exit 1; fi
echo "REPAIR-BOOT: boot side OK."
exit 0
