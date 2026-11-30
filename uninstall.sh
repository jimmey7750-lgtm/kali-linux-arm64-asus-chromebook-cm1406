#!/usr/bin/env bash
set -euo pipefail
# uninstall.sh — remove Kali Tarkin's footprint:
#   * restore the ChromeOS USB-boot flags to their defaults (crossystem), and
#   * optionally ERASE a Kali Tarkin stick (typed confirmation required).
# ChromeOS internal partitions are NEVER modified by this script.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/chromeos.sh
. "$REPO_ROOT/scripts/lib/chromeos.sh"
# shellcheck source=scripts/lib/logging.sh
. "$REPO_ROOT/scripts/lib/logging.sh"

usage() {
  cat <<'EOF'
Usage: sudo bash uninstall.sh [--disable-boot] [--wipe-kali-part /dev/sdX] [--yes]

  --disable-boot        set crossystem dev_boot_external/usb back to 0 and
                        dev_boot_signed_only back to 1 (default state)
  --wipe-kali-part DEV  ERASE the given Kali Tarkin stick (typed confirmation)
  --yes                 skip the typed confirmation for --wipe-kali-part
                        (still requires CONFIRM_ERASE=DEV in the environment)

Nothing here touches the internal eMMC or ChromeOS partitions.
EOF
}

DO_FLAGS=0; WIPE=""; YES=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --disable-boot) DO_FLAGS=1; shift ;;
    --wipe-kali-part) WIPE="${2:?need device}"; shift 2 ;;
    --yes) YES=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "[-] Unknown argument: $1" >&2; usage; exit 1 ;;
  esac
done
[[ "$EUID" -eq 0 ]] || { echo "[-] Run as root." >&2; exit 1; }
(( DO_FLAGS )) || [[ -n "$WIPE" ]] || { usage; exit 1; }

if (( DO_FLAGS )); then
  echo "== Restoring USB boot flags to defaults..."
  for n in $(tarkin_usb_boot_flags); do crossystem "$n=0" >/dev/null 2>&1 || true; done
  crossystem dev_boot_signed_only=1 >/dev/null 2>&1 || true
  echo "   now: $(tarkin_usb_boot_state 2>/dev/null) signed_only=$(crossystem dev_boot_signed_only 2>/dev/null)"
  echo "   (ChromeOS will no longer offer Ctrl+U; re-enable with: sudo bash scripts/configure-boot.sh --flags)"
fi

if [[ -n "$WIPE" ]]; then
  tarkin_is_safe_usb_disk "$WIPE" 2>&1 || { echo "[-] Refusing to wipe $WIPE: not a safe external USB disk." >&2; exit 1; }
  echo
  echo "ATTENTION : LE SUPPORT SUIVANT VA ETRE ENTIEREMENT EFFACE."
  echo "  Périphérique : $WIPE"
  echo "  Capacité     : $(lsblk -dno SIZE "$WIPE" 2>/dev/null)"
  if (( ! YES )) || [[ "${CONFIRM_ERASE:-}" != "$WIPE" ]]; then
    [[ -t 0 ]] || { echo "[-] Non-interactive: set CONFIRM_ERASE='$WIPE' and pass --yes." >&2; exit 1; }
    read -r -p " Tapez '$WIPE' pour confirmer : " ans
    [[ "$ans" == "$WIPE" ]] || { echo "[-] Confirmation mismatch; nothing was erased." >&2; exit 1; }
  fi
  wipefs -a "$WIPE" 2>/dev/null || true
  dd if=/dev/zero of="$WIPE" bs=1M count=8 conv=fsync status=none || true
  sync
  echo " [OK] $WIPE erased."
fi

echo "DONE"
