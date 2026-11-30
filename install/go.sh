#!/usr/bin/env bash
set -euo pipefail

# install/go.sh — interactive front-end of the Kali Tarkin installer.
# Discovers external USB disks, lets the user pick one explicitly (never auto-selects),
# re-checks safety, then hands over to install/install-usb.sh with CONFIRM_ERASE set.
# This is the "device selection" step of the two-command install (command 2).

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../scripts/lib/chromeos.sh
. "$REPO_ROOT/scripts/lib/chromeos.sh"
# shellcheck source=../scripts/lib/logging.sh
. "$REPO_ROOT/scripts/lib/logging.sh"
# shellcheck source=../scripts/lib/storage.sh
. "$REPO_ROOT/scripts/lib/storage.sh"

usage() {
  cat <<'USAGE'
KALI TARKIN — installer (ASUS Chromebook CM1406 / google,tarkin)

Usage:
  sudo bash install.sh [options] [/dev/sdX]

Options (forwarded to install/install-usb.sh):
  --dry-run                    plan only; nothing is downloaded, written or changed
  --resume                     continue an interrupted install on the SAME stick
  --fresh                      start over (discard saved progress)
  --no-desktop                 terminal only, no first-boot desktop setup
  --minimal | --desktop | --security   package profile (combinable)
  --wm xfce|hyprland           optional desktop the first boot sets up (experimental)
  --keymap, -k <layout>        keyboard layout (fr, us, de, ...)  (default: us)
  --wifi-ssid, -s <ssid>       Wi-Fi network; passphrase is prompted (never via argv)
  --rootfs, -a <file|url>      Kali ARM64 rootfs tarball (verified with SHA-256)
  --help, -h                   this help

Typical run (the two-command install):
  cd /var/tmp/kali-tarkin && sudo bash scripts/preflight-cm1406.sh
  sudo bash install.sh
USAGE
}

ARGS=()
EXPLICIT_DEV=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --fresh)
      rm -rf "${TARKIN_STATE_DIR:-/var/tmp/kali-tarkin-install}"
      echo "== --fresh: saved progress cleared."
      shift ;;
    /dev/*)
      [[ -z "$EXPLICIT_DEV" ]] || { echo "[-] Only one target device may be given." >&2; exit 1; }
      EXPLICIT_DEV="$1"; ARGS+=("$1"); shift ;;
    *) ARGS+=("$1"); shift ;;
  esac
done

[[ "$EUID" -eq 0 ]] || { echo "[-] Run this script as root:  sudo bash install.sh" >&2; exit 1; }
command -v rootdev >/dev/null 2>&1 || {
  echo "[-] rootdev is missing: this installer must run on the Chromebook itself (ChromeOS Developer Mode, VT2)." >&2
  exit 1
}

kt_banner installer
echo " Kali Linux ARM64 for the ASUS Chromebook CM1406 (google,tarkin)."
echo " ChromeOS on the internal eMMC is NEVER written. Only an external USB/SSD is used."
echo

mapfile -t DISKS < <(kt_discover_usb_disks)
if (( ${#DISKS[@]} == 0 )); then
  echo "[-] No external USB storage detected. Plug your stick/SSD in and run again." >&2
  exit 1
fi

echo "KALI TARKIN — STORAGE DISCOVERY"
n=0
for line in "${DISKS[@]}"; do
  IFS=$'\t' read -r dev vendor model size transport <<<"$line"
  n=$((n+1))
  size_gib=$(( size / 1073741824 ))
  # refuse anything that looks internal, but still show it as unusable
  state=""
  tarkin_is_safe_usb_disk "$dev" >/dev/null 2>&1 || state="  [refused: not a safe external target]"
  printf '  %d. %s %s — %s GiB  [%s]%s\n' "$n" "$vendor" "$model" "$size_gib" "$transport" "$state"
done
echo

SEL="${EXPLICIT_DEV}"
if [[ -z "$SEL" ]]; then
  if [[ ! -t 0 ]]; then
    echo "[-] Non-interactive run: pass the target device explicitly, e.g.  sudo bash install.sh /dev/sdX" >&2
    exit 1
  fi
  read -r -p "Select a disk by number (1-$n), or type the device path: " answer
  if [[ "$answer" =~ ^[0-9]+$ ]] && (( answer >= 1 && answer <= n )); then
    IFS=$'\t' read -r SEL _ <<<"${DISKS[$((answer-1))]}"
  else
    SEL="$answer"
  fi
fi

# Final safety re-check (multiple levels, as required): whole disk, USB path, not rootdev,
# not hosting any ChromeOS system folder.
if ! tarkin_is_safe_usb_disk "$SEL" 2>&1; then
  echo "[-] Refusing target: $SEL is not a safe external USB disk." >&2
  exit 1
fi
tarkin_is_tarkin_stick "$SEL" && echo "[i] This disk already looks like a Kali Tarkin stick."

echo
echo " Target: $SEL"
if [[ "${CONFIRM_ERASE:-}" != "$SEL" ]]; then
  [[ -t 0 ]] || { echo "[-] Non-interactive run: set CONFIRM_ERASE='$SEL' to confirm." >&2; exit 1; }
  echo " The whole disk above will be ERASED. ChromeOS on the internal eMMC is untouched."
  read -r -p " Type the device path '$SEL' to confirm: " confirm
  [[ "$confirm" == "$SEL" ]] || { echo "[-] Confirmation did not match; aborting." >&2; exit 1; }
fi

mkdir -p "${TARKIN_STATE_DIR:-/var/tmp/kali-tarkin-install}"
exec env CONFIRM_ERASE="$SEL" bash "$REPO_ROOT/install/install-usb.sh" "${ARGS[@]}" "$SEL"
