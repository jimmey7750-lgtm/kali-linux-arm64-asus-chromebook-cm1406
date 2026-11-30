#!/usr/bin/env bash
set -euo pipefail

# install/install-usb.sh — Kali Tarkin stick builder (ADAPTED FROM the reference
# install/install-usb.sh). Differences: Kali ARM64 rootfs (debootstrap or verified
# tarball) instead of Arch; APT/dpkg instead of pacman; user 'kali' instead of
# 'alarm'; boot/storage/kernel-signing logic unchanged.
#
# Normally launched by:  sudo bash install.sh  (see install/go.sh for device selection).

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARKIN_VERSION="$(cat "$REPO_ROOT/VERSION" 2>/dev/null || echo unknown)"

DEV=""
ROOTFS_FILE="${KT_ROOTFS_FILE:-}"
ROOTFS_URL="${KT_ROOTFS_URL:-}"
KEYMAP_ARG=""
[[ -n "${KEYMAP:-}" ]] && KEYMAP_ARG="$KEYMAP"
KEYMAP=""
WIFI_SSID="${WIFI_SSID:-}"
WIFI_PASS="${WIFI_PASS:-}"
WIFI_COUNTRY="${WIFI_COUNTRY:-FR}"
MNT="/usr/local/kali-root"
WORK="/var/tmp"
STATE_DIR="${TARKIN_STATE_DIR:-/var/tmp/kali-tarkin-install}"
STATE="$STATE_DIR/state"
DL_DIR="$STATE_DIR/download"
LOG="$WORK/kali-install.log"
KERNEL_TMP_DIR=""
RESUME=0
RESUMING=0
DESKTOP=1
WM_ARG="${TARKIN_WM:-}"
WM=""
DRY_RUN=0
RESUMABLE=0
KALI_USER="${KALI_USER:-kali}"
PASS_MIN=8

# shellcheck source=../scripts/lib/chromeos.sh
. "$REPO_ROOT/scripts/lib/chromeos.sh"
# shellcheck source=../scripts/lib/logging.sh
. "$REPO_ROOT/scripts/lib/logging.sh"
# shellcheck source=../scripts/lib/security.sh
. "$REPO_ROOT/scripts/lib/security.sh"
# shellcheck source=../scripts/lib/storage.sh
. "$REPO_ROOT/scripts/lib/storage.sh"
# shellcheck source=../scripts/lib/boot.sh
. "$REPO_ROOT/scripts/lib/boot.sh"
# shellcheck source=../scripts/lib/hardware.sh
. "$REPO_ROOT/scripts/lib/hardware.sh"
# shellcheck source=rootfs.sh
. "$REPO_ROOT/install/rootfs.sh"
# shellcheck source=kernel.sh
. "$REPO_ROOT/install/kernel.sh"
# shellcheck source=configure-kali.sh
. "$REPO_ROOT/install/configure-kali.sh"
# shellcheck source=finalize.sh
. "$REPO_ROOT/install/finalize.sh"

# --- state helpers ----------------------------------------------------------
state_get() { [[ -f "$STATE" ]] || return 0; awk -v k="$1" 'index($0, k "=") == 1 { v = substr($0, length(k) + 2) } END { if (v != "") print v }' "$STATE"; }
state_set() { mkdir -p "$STATE_DIR"; local tmp="$STATE.tmp"; if [[ -f "$STATE" ]]; then awk -v k="$1" 'index($0, k "=") != 1' "$STATE" > "$tmp"; else : > "$tmp"; fi; printf '%s=%s\n' "$1" "$2" >> "$tmp"; mv -f "$tmp" "$STATE"; sync "$STATE" 2>/dev/null || sync; }
state_del() { [[ -f "$STATE" ]] || return 0; local k tmp="$STATE.tmp"; cp "$STATE" "$tmp"; for k in "$@"; do awk -v k="$k" 'index($0, k "=") != 1' "$tmp" > "$tmp.2" && mv -f "$tmp.2" "$tmp"; done; mv -f "$tmp" "$STATE"; }
step_done() { [[ "$(state_get "STEP_$1")" == "done" ]]; }
mark_done() { state_set "STEP_$1" "done"; echo "   [step '$1' recorded as done]"; }
STICK_STEPS=(STEP_partition STEP_extract STEP_packages STEP_password STEP_wifi STEP_complete MODULES_KVER STICK_PARTUUID KEYMAP)
FS_STEPS=(STEP_extract STEP_packages STEP_password STEP_wifi STEP_complete MODULES_KVER)

die() { kt_err "$*" >&2; exit 1; }
# (CURL_OPTS is defined by install/rootfs.sh when sourced)

# --- cleanup / traps --------------------------------------------------------
cleanup() {
  local rc=$?
  for d in tmp dev sys proc; do mountpoint -q "$MNT/$d" 2>/dev/null && umount "$MNT/$d" 2>/dev/null || true; done
  mountpoint -q "$MNT" 2>/dev/null && umount "$MNT" 2>/dev/null || true
  rmdir "$MNT" 2>/dev/null || true
  [[ -z "$KERNEL_TMP_DIR" ]] || rm -rf "$KERNEL_TMP_DIR"
  if (( rc != 0 && RESUMABLE )); then
    cat >&2 <<EOF

[-] The install stopped before the end (exit code $rc). What is already done is kept.
    Fix the problem, keep the same stick plugged in, then run the same command again:
        sudo bash install.sh
    It offers to resume where it stopped. Full log: $LOG
EOF
  fi
}
trap cleanup EXIT
trap 'echo "[-] Error on line $LINENO (exit $?): $BASH_COMMAND" >&2' ERR

# --- password policy --------------------------------------------------------
password_problem() {
  local p="$1" lower="${1,,}"
  (( ${#p} >= PASS_MIN )) || { echo "Too short: use at least $PASS_MIN characters."; return 0; }
  case "$lower" in *kali*|root*|password*|motdepasse*|12345678*|azerty*|qwerty*|toor*) echo "This password is (or contains) a default/common one."; return 0 ;; esac
  [[ "$p" =~ ^[[:print:]]+$ ]] || { echo "Use plain printable characters only."; return 0; }
  [[ "$p" == *:* ]] && { echo "The password must not contain a colon (:)."; return 0; }
  return 1
}
read_hidden() {
  local c LC_ALL=C HIDDEN_REPLY=""
  # shellcheck disable=SC2034  # consumed by read below
  drain_tty() { local discarded; [[ -t 0 ]] || return 0; while IFS= read -r -s -t 0.2 -n 4096 discarded; do :; done 2>/dev/null || true; }
  drain_tty; printf '%s' "$1" >&2
  while :; do
    c=""; IFS= read -r -s -n 1 c || break
    case "$c" in
      ""|$'\r'|$'\n') break ;;
      $'\x7f'|$'\b') [[ -n "$HIDDEN_REPLY" ]] && { HIDDEN_REPLY="${HIDDEN_REPLY%?}"; printf '\b \b' >&2; } ;;
      *) HIDDEN_REPLY+="$c"; printf '*' >&2 ;;
    esac
  done
  printf '\n' >&2
}
read_password() {
  local p1 p2 why tries
  if [[ -n "${TARKIN_PASSWORD_FILE:-}" ]]; then
    [[ -f "$TARKIN_PASSWORD_FILE" && -r "$TARKIN_PASSWORD_FILE" ]] || die "TARKIN_PASSWORD_FILE: cannot read $TARKIN_PASSWORD_FILE"
    IFS= read -r p1 < "$TARKIN_PASSWORD_FILE" || true; p1="${p1%$'\r'}"
    password_problem "$p1" && die "TARKIN_PASSWORD_FILE: $why"
    KALI_PASS="$p1"; echo "== Password for $KALI_USER read from TARKIN_PASSWORD_FILE."; return 0
  fi
  [[ -t 0 ]] || die "A password for '$KALI_USER' is required and this run is not interactive. Set TARKIN_PASSWORD_FILE=/path/to/file."
  echo; echo "== Choose the password of the user '$KALI_USER' (used for sudo on the stick). It is required."
  echo "   At least $PASS_MIN characters, not 'kali'."
  for tries in 1 2 3 4 5; do
    read_hidden "Password for $KALI_USER (each key shows as *): "; p1="$HIDDEN_REPLY"
    password_problem "$p1" && { echo "[!] $why"; continue; }
    read_hidden "Same password again: "; p2="$HIDDEN_REPLY"
    [[ "$p1" == "$p2" ]] || { echo "[!] The two entries differ. Try again."; continue; }
    KALI_PASS="$p1"; HIDDEN_REPLY=""; return 0
  done
  die "No valid password after $tries tries. Nothing was written to the stick."
}

# --- stick blockers ---------------------------------------------------------
busy_list() { tarkin_stick_blockers "$DEV" 2>/dev/null || true; }
show_busy() { printf '%s\n' "$1" | cut -f2- | sed 's/^/      - /'; }
stop_busy() { { echo "[-] $DEV is in use, so it was not $2. What uses it:"; show_busy "$1"; echo "    Close the programs listed, eject the stick, then retry."; } >&2; exit 1; }
settle() { udevadm settle --timeout=15 2>/dev/null || sleep 2; }
unmount_all() {
  local p _
  for p in "$DEV"?*; do [[ -b "$p" ]] || continue
    for _ in 1 2 3; do findmnt -rn -S "$p" >/dev/null 2>&1 || break; umount "$p" 2>/dev/null || { command -v udisksctl >/dev/null 2>&1 && udisksctl unmount -b "$p" >/dev/null 2>&1; } || sleep 1; done
  done
  return 0
}
release_stick() {
  local b="" _
  for _ in 1 2 3 4 5; do unmount_all; settle; b="$(busy_list)"; [[ -n "$b" ]] || return 0; sleep 2; done
  stop_busy "$b" "$1" "$2"
}

# --- argument parsing -------------------------------------------------------
while [[ $# -gt 0 ]]; do
  case "$1" in
    --rootfs|-a) ROOTFS_FILE="${2:?missing value for $1}"; shift 2 ;;
    --rootfs-url) ROOTFS_URL="${2:?missing value for $1}"; KALI_ROOTFS_URL="$ROOTFS_URL"; shift 2 ;;
    --keymap|-k) KEYMAP_ARG="${2:?missing value for $1}"; shift 2 ;;
    --wifi-ssid|-s) WIFI_SSID="${2:?missing value for $1}"; shift 2 ;;
    --wifi-pass|-w) die "Do not pass Wi-Fi passwords on the command line; the installer prompts for it." ;;
    --resume) RESUME=1; shift ;;
    --no-desktop) DESKTOP=0; shift ;;
    --minimal) KALI_PROFILE="minimal"; shift ;;
    --desktop) KALI_PROFILE="${KALI_PROFILE:-desktop}"; shift ;;
    --security) KALI_PROFILE="${KALI_PROFILE:-} security"; shift ;;
    --wm) WM_ARG="${2:?missing value for $1}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help)
      cat <<'USAGE'
Usage: sudo env CONFIRM_ERASE=/dev/sdX bash install/install-usb.sh [options] /dev/sdX
       (normally started by:  sudo bash install.sh)
Options:
  --rootfs, -a <file|http(s)-url>  Kali ARM64 rootfs tarball (verified with .sha256 if present)
  --rootfs-url <url>               Override the default Kali ARM64 rootfs URL
  --keymap, -k <layout>           Keyboard layout (xkb name: fr, us, de, ...). Default: us
  --wifi-ssid, -s <ssid>          Wi-Fi network; passphrase prompted. Default: saved ChromeOS net
  --no-desktop                    Terminal only; no first-boot desktop setup
  --minimal | --desktop | --security   Package profile (may be combined)
  --wm xfce|hyprland              Optional desktop the first boot sets up (experimental)
  --resume                        Continue an interrupted install on the same stick
  --dry-run                       Plan only; download, write and change nothing
Environment:
  CONFIRM_ERASE=/dev/sdX  required, must equal the target device
  TARKIN_PASSWORD_FILE=F  non-interactive password (first line, root-only file)
  WIFI_COUNTRY=FR          two-letter regulatory domain
  KALI_USER=kali           created user name
  FORCE_BOARD=1            skip the google,tarkin board check
  TARKIN_STATE_DIR=D      where progress + download are kept (default /var/tmp/kali-tarkin-install)
USAGE
      exit 0 ;;
    -*) die "Unknown option: $1" ;;
    *) [[ -z "$DEV" ]] || die "Unknown argument: $1"; DEV="$1"; shift ;;
  esac
done

# normalise profile
KALI_PROFILE="$(echo "${KALI_PROFILE:-desktop}" | tr ' ' '\n' | awk '!seen[$0]++' | paste -sd, -)"
[[ "$KALI_PROFILE" == *security* ]] && KALI_PROFILE="$(echo "$KALI_PROFILE" | sed 's/security//;s/,,/,/;s/^,//;s/,$//') security"
[[ -z "$KALI_PROFILE" ]] && KALI_PROFILE="desktop"

[[ -n "$DEV" ]]       || die "Usage: sudo $0 [options] /dev/sdX"
[[ "$EUID" -eq 0 ]]   || die "Run this script as root (VT2)."
[[ -b "$DEV" ]]       || die "Target is not a block device: $DEV"

echo "=== Kali Tarkin v$TARKIN_VERSION - target: ASUS Chromebook CM1406 (Google Tarkin, MT8189) ==="
(( DRY_RUN )) && echo "=== DRY RUN: nothing is downloaded, written or changed ==="
echo
echo "KALI TARKIN INSTALLER"

# [01/12] Chromebook verification --------------------------------------------
if ! (( DRY_RUN )); then kt_progress 1 12 "Vérification du Chromebook" "EN COURS"; fi
command -v rootdev >/dev/null 2>&1 || die "rootdev not found: run this on the Chromebook, in ChromeOS Developer Mode."

if [[ "${FORCE_BOARD:-0}" != 1 ]]; then
  kt_check_compatible || die "This is not a google,tarkin board. Set FORCE_BOARD=1 to override."
fi

for c in cgpt futility blockdev mkfs.ext4 sha256sum blkid dd findmnt mountpoint chroot unshare awk od crossystem curl; do
  command -v "$c" >/dev/null 2>&1 || die "Required command is missing: $c"
done
KB="/usr/share/vboot/devkeys/kernel.keyblock"; SK="/usr/share/vboot/devkeys/kernel_data_key.vbprivk"
[[ -f "$KB" && -f "$SK" ]] || die "ChromeOS developer signing keys are missing ($KB, $SK)."
if ! (( DRY_RUN )); then kt_progress 1 12 "Vérification du Chromebook" "OK"; fi

# [02/12] hardware identification ---------------------------------------------
if ! (( DRY_RUN )); then kt_progress 2 12 "Identification du matériel" "EN COURS"; fi
running_disk="$(rootdev -s -d)"; running_root="$(rootdev -s)"; root_num="${running_root##*[!0-9]}"
[[ "$root_num" == 3 || "$root_num" == 5 ]] || die "Unexpected ChromeOS root partition: $running_root (expected p3 or p5)."
kern_num=$((root_num - 1))
part_kern="$(tarkin_part "$running_disk" "$kern_num")"
[[ -b "$part_kern" ]] || die "Active ChromeOS kernel partition not found: $part_kern"

KVER="$(uname -r)"
[[ -d "/lib/modules/$KVER" ]] || die "ChromeOS kernel modules not found in /lib/modules/$KVER."
[[ -d /lib/firmware ]]        || die "ChromeOS firmware directory /lib/firmware not found."
if ! (( DRY_RUN )); then kt_progress 2 12 "Identification du matériel" "OK"; fi

# [03/12] external storage detection ------------------------------------------
if ! (( DRY_RUN )); then kt_progress 3 12 "Détection du stockage externe" "EN COURS"; fi
name="${DEV##*/}"
[[ "$DEV" == *mmcblk* ]] && die "$DEV looks like internal eMMC. This installer only targets USB drives."
[[ -d "/sys/block/$name" ]] || die "$DEV is not a whole disk. Pass the device (e.g. /dev/sda), not a partition."
[[ "$(readlink -f "/sys/class/block/$name")" == *"/usb"* ]] || die "$DEV is not identified as a USB device by sysfs."
[[ "$(rootdev -s -d 2>/dev/null || true)" != "$DEV" ]] || die "$DEV is the disk ChromeOS is running from."
safe_why="$(tarkin_is_safe_usb_disk "$DEV" 2>&1)" || die "Refusing $DEV: $safe_why"
if ! (( DRY_RUN )); then
  kt_progress 3 12 "Détection du stockage externe" "OK"
  echo "   target: $DEV ($(lsblk -dno SIZE "$DEV" 2>/dev/null) bytes)"
fi

part1="$(kt_stick_part1 "$DEV")"; part2="$(kt_stick_part2 "$DEV")"

saved_uuid="$(state_get STICK_PARTUUID | tr '[:upper:]' '[:lower:]')"
cur_uuid="$(cgpt show -i 2 -u "$DEV" 2>/dev/null | tr '[:upper:]' '[:lower:]' || true)"
if (( RESUME )); then
  [[ -n "$saved_uuid" ]] || die "--resume: there is no interrupted install to resume."
  [[ "$(state_get STEP_complete)" != "done" ]] || die "--resume: the last install finished. Run without --resume."
  [[ "$cur_uuid" == "$saved_uuid" ]] && tarkin_is_tarkin_stick "$DEV" \
    || die "--resume: $DEV is not the stick of the interrupted install. Plug that stick in, or run without --resume."
  RESUMING=1
fi

if (( RESUMING )); then saved_keymap="$(state_get KEYMAP)"; KEYMAP="${KEYMAP_ARG:-${saved_keymap:-us}}"; else KEYMAP="${KEYMAP_ARG:-us}"; fi
[[ "$KEYMAP" =~ ^[a-z0-9_+-]{2,20}$ ]] || die "--keymap must be an xkb layout name such as fr or us."

if (( RESUMING )) && [[ -z "$WM_ARG" ]]; then WM="$(state_get WM)"; fi
WM="${WM_ARG:-${WM:-none}}"
case "$WM" in xfce|hyprland|none) ;; *) die "--wm must be xfce or hyprland (got: $WM)." ;; esac
(( DESKTOP )) || [[ "$WM" == none ]] || die "--wm $WM needs the desktop; it cannot be combined with --no-desktop."

if (( RESUMING )); then
  echo "== Resuming the interrupted install on $DEV. Already done:"; for s in partition extract packages password wifi; do step_done "$s" && echo "     - $s"; done
  [[ "$(state_get MODULES_KVER)" == "$KVER" ]] && echo "     - kernel modules and firmware ($KVER)"
fi

# --- acquire rootfs ---------------------------------------------------------
if [[ -n "$ROOTFS_FILE" ]]; then KT_ROOTFS_FILE="$ROOTFS_FILE"; fi
kt_acquire_kali_rootfs "$DL_DIR" "$STATE_DIR" || die "Could not acquire the Kali ARM64 rootfs."

if (( DRY_RUN )); then
  echo; echo "== Plan for $DEV (dry run):"
  if ! (( RESUMING )); then
    echo "   do    turn USB boot on (dev_boot_external/usb=1, dev_boot_signed_only=0)"
    echo "   do    partition $DEV (ChromeOS GPT: KERN-A + $KALI_PARTLABEL) - ERASES the stick"
    echo "   do    format $part2 as ext4 and extract the Kali ARM64 rootfs"
  else
    echo "   skip  partition/extract (done earlier)"
  fi
  if [[ "$KALI_DEBOOTSTRAP" == 1 ]]; then echo "   do    debootstrap kali-rolling/arm64 into $part2 (APT, with signature checks)"; else echo "   do    extract verified Kali tarball: ${KALI_ARCHIVE:-$KALI_ROOTFS_URL}"; fi
  echo "   do    copy ChromeOS kernel modules + firmware ($KVER)"
  step_done packages && echo "   skip  packages (done earlier)" || echo "   do    install Kali packages via APT (profile: $KALI_PROFILE)"
  step_done password && echo "   skip  password (done earlier)" || echo "   do    set the password of $KALI_USER, lock root"
  [[ -n "$WIFI_SSID" ]] && echo "   do    Wi-Fi for '$WIFI_SSID'" || echo "   skip  Wi-Fi (none configured)"
  (( DESKTOP )) && echo "   do    stage first-boot setup (APT packages, audio, optional GPU desktop)" || echo "   skip  first-boot desktop setup (--no-desktop)"
  echo "   do    write and verify the signed kernel on $part1"
  echo "== Dry run finished; nothing was changed."
  RESUMABLE=0; exit 0
fi

if ! step_done password; then read_password; fi

# [04/12] target verification + typed confirmation ----------------------------
kt_progress 4 12 "Vérification du support" "EN COURS"
echo "Target USB device : $DEV"
echo "Stock kernel      : $part_kern ($KVER)"
if (( RESUMING )); then echo "Resuming          : finished steps are skipped."; else echo "WARNING: all data on $DEV will be erased."; fi
if [[ "${CONFIRM_ERASE:-}" != "$DEV" ]]; then
  [[ -t 0 ]] || die "Non-interactive run refused. Set CONFIRM_ERASE='$DEV' to confirm."
  read -r -p "Type '$DEV' to continue: " confirmation
  [[ "$confirmation" == "$DEV" ]] || die "Confirmation did not match; aborting."
fi
kt_progress 4 12 "Vérification du support" "OK"

exec > >(tee -a "$LOG") 2>&1
echo "[i] $(date -u +%FT%TZ) v$TARKIN_VERSION $( (( RESUMING )) && echo resume || echo fresh) install on $DEV. Full log: $LOG"
RESUMABLE=1
if ! (( RESUMING )); then state_del "${STICK_STEPS[@]}"; fi
state_set KEYMAP "$KEYMAP"; state_set WM "$WM"

echo "== Unmounting existing partitions on $DEV..."
release_stick "partitioned or formatted" "Nothing was written to it."

# --- [05/12] GPT preparation ------------------------------------------------
if (( RESUMING )) && step_done partition; then
  kt_progress 5 12 "Préparation GPT" "OK"
  echo "== [resume] Partition table of $DEV already written; kept."; cgpt show "$DEV"
else
  kt_progress 5 12 "Préparation GPT" "EN COURS"
  echo "== Partitioning $DEV (ChromeOS GPT: KERN-A + $KALI_PARTLABEL)..."
  state_del "${FS_STEPS[@]}" STEP_partition STICK_PARTUUID
  kt_partition_stick "$DEV" || die "Partitioning failed."
  state_set STICK_PARTUUID "$(kt_stick_partuuid "$DEV")"
  mark_done partition
  kt_progress 5 12 "Préparation GPT" "OK"
fi
[[ -b "$part1" && -b "$part2" ]] || die "Partition device nodes $part1 / $part2 are missing."

# --- [06/12] boot configuration: USB flags + signed kernel ------------------
kt_progress 6 12 "Configuration du démarrage" "EN COURS"
if ! step_done kernel; then
  echo "== Repacking the stock ChromeOS kernel with the developer keys..."
  KERNEL_TMP_DIR="$(mktemp -d "$WORK/kali-kernel.XXXXXX")"
  kt_prepare_kernel "$KERNEL_TMP_DIR" "$part_kern" normal || die "Kernel repack failed."
  mark_done kernel
fi
echo "== Enabling developer-mode USB boot..."
tarkin_enable_usb_boot || die "crossystem did not enable USB boot of developer-signed kernels."
echo "   $(tarkin_usb_boot_state) dev_boot_signed_only=$(crossystem dev_boot_signed_only)"
kt_progress 6 12 "Configuration du démarrage" "OK"

# --- [07/12] install the Kali rootfs ---------------------------------------
STICK_MARK_DIR="$MNT/var/lib/kali-tarkin"; STICK_MARK="$STICK_MARK_DIR/install-extracted"
kt_progress 7 12 "Installation Kali Linux" "EN COURS"
if (( RESUMING )) && step_done extract; then
  echo "== [resume] Root filesystem already present; mounting it."
  release_stick "mounted" "The extracted files on it are kept."
  mkdir -p "$MNT"; mount "$part2" "$MNT"
  [[ -f "$STICK_MARK" ]] || die "Progress says rootfs extracted, but $part2 has no marker. Start over without resuming."
else
  echo "== Formatting $part2 as ext4 (label $KALI_PARTLABEL)..."
  state_del "${FS_STEPS[@]}"
  release_stick "formatted" "The partition table is written; run the same command again to resume."
  kt_format_root "$part2" || die "mkfs.ext4 refused $part2."
  mkdir -p "$MNT"; mount "$part2" "$MNT"
  avail_kb="$(df -Pk "$MNT" | awk 'NR==2 {print $4}')"
  (( avail_kb >= 3 * 1048576 )) || die "Only $((avail_kb / 1024)) MiB free on the new root filesystem (need 3 GiB)."
  echo "== Installing the Kali ARM64 rootfs into $MNT ..."
  if [[ "$KALI_DEBOOTSTRAP" == 1 ]]; then
    kt_debootstrap_kali "$MNT" "$KALI_MIRROR" "$KALI_SUITE" || die "debootstrap failed."
  else
    kt_extract_kali_rootfs "$MNT" || die "Rootfs extraction failed."
  fi
  mkdir -p "$STICK_MARK_DIR"; date -u +%FT%TZ > "$STICK_MARK"; sync
  mark_done extract
fi
ROOT_PARTUUID="$(blkid -s PARTUUID -o value "$part2")"
[[ -n "$ROOT_PARTUUID" ]] || die "Could not read PARTUUID for $part2."
kt_progress 7 12 "Installation Kali Linux" "OK"

# --- [08/12] kernel modules + firmware -------------------------------------
kt_progress 8 12 "Configuration du kernel" "EN COURS"
if [[ "$(state_get MODULES_KVER)" == "$KVER" ]]; then
  echo "== [resume] ChromeOS kernel modules ($KVER) and firmware already copied."
else
  kt_copy_modules_firmware "$MNT" "$KVER" || die "Could not copy kernel modules/firmware."
  kt_ensure_mt7925_firmware "$MNT" || true
  state_set MODULES_KVER "$KVER"
fi
kt_progress 8 12 "Configuration du kernel" "OK"

# --- [09/12] APT + packages ------------------------------------------------
kt_progress 9 12 "Configuration APT" "EN COURS"
PKG_OK=1
if step_done packages; then
  echo "== [resume] Packages already installed on the stick."
elif [[ "${ALLOW_NO_PKGS:-0}" == 1 ]]; then
  echo "[i] ALLOW_NO_PKGS=1: skipping the package install (no terminal/network tools on the stick)."
else
  echo "== Configuring APT and installing Kali packages (isolated chroot, network needed)..."
  kt_kali_apt_sources "$MNT"
  kt_kali_apt_tune "$MNT"
  # work around resolv in chroot
  local_resolv=0; if [[ -e "$MNT/etc/resolv.conf" || -L "$MNT/etc/resolv.conf" ]]; then mv -f "$MNT/etc/resolv.conf" "$MNT/etc/resolv.conf.orig"; local_resolv=1; fi
  cp /etc/resolv.conf "$MNT/etc/resolv.conf" 2>/dev/null || true
  printf 'nameserver 1.1.1.1\nnameserver 9.9.9.9\n' >> "$MNT/etc/resolv.conf"
  if ! kt_install_kali_packages "$MNT"; then PKG_OK=0; echo "[!] Package install failed." >&2; fi
  rm -f "$MNT/etc/resolv.conf"
  (( local_resolv == 0 )) || rm -f "$MNT/etc/resolv.conf.orig"
  ln -sfn /run/systemd/resolve/stub-resolv.conf "$MNT/etc/resolv.conf" 2>/dev/null || true
  (( PKG_OK )) && mark_done packages
fi
[[ -x "$MNT/usr/bin/sudo" ]] || PKG_OK=0
kt_progress 9 12 "Configuration APT" "$([[ $PKG_OK -eq 1 ]] && echo OK || echo ECHEC)"

# --- [10/12] hardware configuration: user, network, services ----------------
kt_progress 10 12 "Configuration du matériel" "EN COURS"
if (( RESUMING )) && step_done password; then
  echo "== [resume] Password for $KALI_USER: set by the interrupted run, kept."
else
  kt_create_kali_user "$MNT" "$KALI_USER" "${KALI_PASS:-kali}" || die "Could not create user $KALI_USER."
  KALI_PASS=""
  mark_done password
  echo "   Password set for $KALI_USER; root login locked."
fi

# --- STEP 8: fstab / hostname / locale / network / services ----------------
kt_kali_fstab "$MNT" "$ROOT_PARTUUID"
kt_kali_hostname "$MNT" "kali-cm1406"
kt_kali_locale_keymap "$MNT" "$KEYMAP"

# Wi-Fi (reuse saved ChromeOS network when none given)
if (( RESUMING )) && step_done wifi; then
  echo "== [resume] Wi-Fi: configured by the interrupted run, kept."
elif [[ -z "$WIFI_SSID" && "${ALLOW_NO_WIFI:-0}" != 1 && -f /var/cache/shill/default.profile ]]; then
  prof=/var/cache/shill/default.profile
  shill_field() { awk -v want="$1" ' /^\[/ { if (found) exit; sec=($0 ~ /\[wifi_/); name=""; pass="" } sec && /^Name=/ { name=substr($0,6); found=1 } sec && /^WiFi\.Passphrase=/ { pass=substr($0,17) } END { if (found) print (want=="name"?name:pass) }' "$prof"; }
  WIFI_SSID="$(shill_field name)"; psk="$(shill_field pass)"
  case "$psk" in rot47:*) psk="$(printf '%s' "${psk#rot47:}" | tr '!-~' 'P-~!-O')" ;; esac
  WIFI_PASS="$psk"
fi
if [[ -n "$WIFI_SSID" && -z "$WIFI_PASS" ]] && [[ -t 0 ]] && (( ! DRY_RUN )); then
  read_hidden "Wi-Fi passphrase for '$WIFI_SSID' (each key shows as *): "; WIFI_PASS="$HIDDEN_REPLY"; HIDDEN_REPLY=""
fi
if [[ -n "$WIFI_SSID" ]]; then
  kt_kali_network "$MNT" "$WIFI_SSID" "$WIFI_PASS" "$WIFI_COUNTRY"
  mark_done wifi
fi
WIFI_PASS=""

# --- rootfs assets ----------------------------------------------------------
echo "== Installing Tarkin runtime assets (systemd units + tarkin-* tools)..."
kt_install_rootfs_assets "$MNT" "$REPO_ROOT" "$KEYMAP" || die "Rootfs asset install failed."

# --- services + firstboot ---------------------------------------------------
kt_enable_kali_services "$MNT" "$DESKTOP"
if (( DESKTOP )) && (( PKG_OK )); then
  kt_stage_firstboot "$MNT" 1 "$WM"
  echo "== First-boot setup staged."
else
  rm -f "$MNT/var/lib/kali-tarkin/firstboot.pending" "$MNT/etc/systemd/system/multi-user.target.wants/tarkin-firstboot.service"
  (( DESKTOP )) && echo "[!] First-boot setup NOT staged (packages missing). After booting: sudo kali-tarkin-desktop" >&2
fi
sync
kt_progress 10 12 "Configuration du matériel" "OK"

# --- [11/12] write + verify the signed kernel ------------------------------
kt_progress 11 12 "Vérification du système" "EN COURS"
if [[ -z "$KERNEL_TMP_DIR" ]]; then KERNEL_TMP_DIR="$(mktemp -d "$WORK/kali-kernel.XXXXXX")"; kt_prepare_kernel "$KERNEL_TMP_DIR" "$part_kern" normal || die "Kernel repack failed."; fi
kt_finalize_write_kernel "$DEV" "$part1" "$KERNEL_TMP_DIR/kernel.bin" || die "Kernel write/verify failed."
if [[ "${ALLOW_NO_PKGS:-0}" != 1 ]]; then
  bash "$REPO_ROOT/scripts/verify-rootfs.sh" "$MNT" || die "Final rootfs verification failed."
fi
kt_progress 11 12 "Vérification du système" "OK"

# --- [12/12] finalisation ---------------------------------------------------
kt_progress 12 12 "Finalisation" "EN COURS"
if [[ "$PKG_OK" != 1 && "${ALLOW_NO_PKGS:-0}" != 1 ]]; then
  cat <<'WARN'
!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
[!] WARNING: the Kali packages could NOT all be installed. The system may boot
    but may have no terminal/network tools. Fix the network and run again:
        sudo bash install.sh     (it resumes and retries only the package step)
!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
WARN
  RESUMABLE=0; exit 1
fi
mark_done complete
kt_progress 12 12 "Finalisation" "OK"
RESUMABLE=0
kt_print_success "$DEV" "$WM" "$DESKTOP" "$TARKIN_VERSION"
