#!/usr/bin/env bash
set -euo pipefail
# scripts/configure-boot.sh — adjust the boot flags / kernel cmdline of a Kali Tarkin
# stick without touching ChromeOS. ADAPTED FROM the reference scripts/set-cmdline.sh
# and its crossystem flag handling; the reference's repack method is reused directly.
#
# Usage:
#   sudo bash scripts/configure-boot.sh --flags            # enable USB boot flags
#   sudo bash scripts/configure-boot.sh --cmdline MODE /dev/sdX1
#     MODE: normal | debug | probe | same   (same = keep stock cmdline)

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/chromeos.sh
. "$REPO_ROOT/scripts/lib/chromeos.sh"
# shellcheck source=lib/logging.sh
. "$REPO_ROOT/scripts/lib/logging.sh"
# shellcheck source=lib/boot.sh
. "$REPO_ROOT/scripts/lib/boot.sh"

MODE=""; PART=""
DO_FLAGS=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --flags) DO_FLAGS=1; shift ;;
    --cmdline) MODE="${2:?--cmdline needs a mode}"; PART="${3:?--cmdline needs a kernel partition}"; shift 3 ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "[-] Unknown argument: $1" >&2; exit 1 ;;
  esac
done

[[ "$EUID" -eq 0 ]] || { echo "[-] Run as root." >&2; exit 1; }
kt_banner "configure-boot"

if (( DO_FLAGS )); then
  echo "== Enabling developer USB boot flags..."
  tarkin_enable_usb_boot || { echo "[-] Could not enable USB boot flags." >&2; exit 1; }
  echo "   $(tarkin_usb_boot_state) dev_boot_signed_only=$(crossystem dev_boot_signed_only 2>/dev/null)"
fi

if [[ -n "$MODE" ]]; then
  [[ -b "$PART" ]] || { echo "[-] Not a block device: $PART" >&2; exit 1; }
  command -v futility >/dev/null 2>&1 || { echo "[-] futility missing." >&2; exit 1; }
  echo "== Re-signing the kernel on $PART with cmdline mode: $MODE"
  TMP="$(mktemp -d /var/tmp/kt-cb.XXXXXX)"; trap 'rm -rf "$TMP"' EXIT
  dev="${PART%[0-9]*}"
  stock_part="$(kt_active_chromeos_kernel_part 2>/dev/null || true)"
  [[ -n "$stock_part" && -b "$stock_part" ]] || { echo "[-] Cannot find the stock ChromeOS kernel partition." >&2; exit 1; }
  dd if="$stock_part" of="$TMP/stock.bin" bs=1M status=none
  if [[ "$MODE" == same ]]; then
    kt_kernel_repack "$TMP/stock.bin" "$TMP/kernel.bin" "-" 0
  else
    kt_build_cmdline "$MODE" > "$TMP/cmdline"
    kt_kernel_repack "$TMP/stock.bin" "$TMP/kernel.bin" "$TMP/cmdline" 0
  fi
  kt_kernel_size_ok "$TMP/kernel.bin" || { echo "[-] Signed kernel exceeds 64 MiB." >&2; exit 1; }
  kt_write_and_verify_kernel "$TMP/kernel.bin" "$PART"
  kt_set_kernel_attrs "$dev"
  echo " [OK] kernel on $PART re-signed ($MODE) and verified."
fi

(( DO_FLAGS )) || [[ -n "$MODE" ]] || { echo "Nothing to do: pass --flags and/or --cmdline MODE /dev/sdX1"; exit 1; }
echo "DONE"
