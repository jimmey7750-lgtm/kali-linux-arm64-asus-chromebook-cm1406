#!/usr/bin/env bash
set -uo pipefail

# scripts/preflight-cm1406.sh — command 1 of the two-command install:
#
#   cd /var/tmp/kali-tarkin && sudo bash scripts/preflight-cm1406.sh
#   sudo bash install.sh
#
# READ-ONLY: this script never erases, never formats, never writes to any disk.
# It only reads device state, checks tools/keys/kernel/modules/storage/network,
# and prints a detailed report. (It may write its report + a log under /var/tmp.)
#
# Exit code: 0 = ready to install, 1 = at least one blocking problem.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARKIN_VERSION="$(cat "$REPO_ROOT/VERSION" 2>/dev/null || echo unknown)"

# shellcheck source=lib/chromeos.sh
. "$REPO_ROOT/scripts/lib/chromeos.sh"
# shellcheck source=lib/logging.sh
. "$REPO_ROOT/scripts/lib/logging.sh"
# shellcheck source=lib/security.sh
. "$REPO_ROOT/scripts/lib/security.sh"
# shellcheck source=lib/storage.sh
. "$REPO_ROOT/scripts/lib/storage.sh"
# shellcheck source=lib/boot.sh
. "$REPO_ROOT/scripts/lib/boot.sh"
# shellcheck source=lib/hardware.sh
. "$REPO_ROOT/scripts/lib/hardware.sh"

REPORT_DIR="${TARKIN_REPORT_DIR:-/var/tmp/kali-tarkin}"
REPORT="$REPORT_DIR/preflight-$(date -u +%Y%m%dT%H%M%SZ).txt"
FAILS=0; WARNS=0
PASS() { printf '  [OK]   %s\n' "$1"; echo "OK   $1" >> "$REPORT"; }
WARN() { printf '  [WARN] %s\n' "$1"; WARNS=$((WARNS+1)); echo "WARN $1" >> "$REPORT"; }
FAIL() { printf '  [FAIL] %s\n' "$1"; FAILS=$((FAILS+1)); echo "FAIL $1" >> "$REPORT"; }
SECTION() { printf '\n%s\n' "== $1 =="; echo "== $1 ==" >> "$REPORT"; }

mkdir -p "$REPORT_DIR" 2>/dev/null || REPORT=/dev/null
{
  echo "KALI TARKIN PREFLIGHT REPORT"
  echo "date (UTC): $(date -u +%FT%TZ)"
  echo "version:    $TARKIN_VERSION"
  echo "uname:      $(uname -a)"
  echo
} > "$REPORT"

kt_banner "preflight (CM1406)"
echo " Read-only verification. Nothing is erased, formatted or written to any disk."
echo " Report: $REPORT"

# --- 1. board ----------------------------------------------------------------
SECTION "Chromebook identification"
if kt_check_compatible; then
  PASS "Board compatible: $(tr '\0' ' ' < /proc/device-tree/compatible)"
else
  FAIL "Board is NOT google,tarkin. This project targets only the ASUS CM1406."
fi
MODEL="$(kt_board_model)"; echo "       model: $MODEL" | tee -a "$REPORT"
ARCH="$(kt_cpu_arch)"
if [[ "$ARCH" == aarch64 ]]; then PASS "Architecture: aarch64"; else FAIL "Architecture is $ARCH, expected aarch64."; fi
echo "       RAM:   $(kt_ram_mib) MiB" | tee -a "$REPORT"
echo "       kernel:$(uname -r)" | tee -a "$REPORT"

# --- 2. developer mode / boot ----------------------------------------------
SECTION "Developer mode and external boot"
if [[ -r /proc/device-tree/model ]] && command -v crossystem >/dev/null 2>&1; then
  DEVSW="$(crossystem devsw_boot 2>/dev/null || echo unknown)"
  MAINFW="$(crossystem mainfw_type 2>/dev/null || echo unknown)"
  echo "       devsw_boot=$DEVSW mainfw_type=$MAINFW" | tee -a "$REPORT"
  if [[ "$MAINFW" == "developer" || "$DEVSW" == "1" ]]; then
    PASS "ChromeOS Developer Mode appears active"
  else
    FAIL "Developer Mode not detected (mainfw_type=$MAINFW). Enable it first (ChromeOS recovery/developer instructions)."
  fi
else
  WARN "crossystem unavailable — cannot verify Developer Mode (are you running on the Chromebook?)"
fi
if FLAGS="$(tarkin_usb_boot_flags)" && [[ -n "$FLAGS" ]]; then
  PASS "USB boot flags supported: $(echo "$FLAGS" | tr '\n' ' ')"
  echo "       current: $(tarkin_usb_boot_state 2>/dev/null) signed_only=$(crossystem dev_boot_signed_only 2>/dev/null)" | tee -a "$REPORT"
  echo "       (install.sh will set them automatically)" | tee -a "$REPORT"
else
  FAIL "crossystem exposes neither dev_boot_external nor dev_boot_usb — external boot impossible."
fi
if [[ -e /dev/disk/by-partlabel/KERN-A ]] || cgpt show "$(rootdev -s -d 2>/dev/null || echo none)" >/dev/null 2>&1; then
  PASS "cgpt can read the internal GPT (ChromeOS kernel partition layout)"
else
  WARN "cgpt could not read the internal GPT (may still work on the USB stick)."
fi

# --- 3. required tools --------------------------------------------------------
SECTION "Required tools"
REQUIRED_TOOLS=(cgpt futility blockdev mkfs.ext4 crossystem rootdev unshare sha256sum blkid dd findmnt mountpoint chroot awk od curl tar stat)
MISSING=""
for t in "${REQUIRED_TOOLS[@]}"; do
  if ! command -v "$t" >/dev/null 2>&1; then MISSING+=" $t"; fi
done
if [[ -z "$MISSING" ]]; then PASS "All required tools present (${#REQUIRED_TOOLS[@]})"; else FAIL "Missing tools:$MISSING"; fi
OPTIONAL_TOOLS=(gpg debootstrap partx partprobe udisksctl wifi.sh nmcli btmgmt)
OPT_MISSING=""
for t in "${OPTIONAL_TOOLS[@]}"; do command -v "$t" >/dev/null 2>&1 || OPT_MISSING+=" $t"; done
[[ -z "$OPT_MISSING" ]] || { WARN "Optional tools absent:$OPT_MISSING (debootstrap→tarball fallback, gpg→checksum-only verification)"; }

# --- 4. signing keys + kernel -------------------------------------------------
SECTION "ChromeOS kernel and signing keys"
KB="/usr/share/vboot/devkeys/kernel.keyblock"; SK="/usr/share/vboot/devkeys/kernel_data_key.vbprivk"
if [[ -f "$KB" && -f "$SK" ]]; then PASS "Developer signing keys present ($KB)"; else FAIL "Signing keys missing: $KB / $SK"; fi
KVER="$(uname -r)"
if [[ -d "/lib/modules/$KVER" ]]; then PASS "Kernel modules for the running kernel ($KVER)"; else FAIL "/lib/modules/$KVER missing — kernel/modules mismatch."; fi
if [[ -d /lib/firmware ]]; then PASS "ChromeOS firmware tree /lib/firmware present"; else FAIL "/lib/firmware missing."; fi
MT_FW="$(find /lib/firmware -iname '*mt7925*' 2>/dev/null | wc -l)"
if (( MT_FW > 0 )); then PASS "MT7925 Wi-Fi firmware blobs present ($MT_FW files)"; else WARN "No MT7925 firmware found under /lib/firmware — Wi-Fi may fail (install will fetch official blobs)."; fi
PART_KERN="$(kt_active_chromeos_kernel_part 2>/dev/null || true)"
if [[ -n "$PART_KERN" && -b "$PART_KERN" ]]; then
  PASS "Active ChromeOS kernel partition: $PART_KERN"
  # dry-run: verify stock kernel parses + a temp repack verifies (writes only to /var/tmp)
  if command -v futility >/dev/null 2>&1 && [[ -f "$KB" ]]; then
    TMPK="$(mktemp -d /var/tmp/kt-preflight-kern.XXXXXX)"
    if dd if="$PART_KERN" of="$TMPK/stock.bin" bs=1M status=none \
       && kt_kernel_repack "$TMPK/stock.bin" "$TMPK/repacked.bin" "-" 0 \
       && kt_kernel_size_ok "$TMPK/repacked.bin"; then
      PASS "Dry-run kernel re-sign (futility vbutil_kernel) succeeded and is within 64 MiB"
    else
      FAIL "Dry-run kernel re-sign failed — installation would fail."
    fi
    rm -rf "$TMPK"
  fi
else
  FAIL "Could not locate the active ChromeOS kernel partition (rootdev/cgpt)."
fi

# --- 5. storage --------------------------------------------------------------
SECTION "External storage"
mapfile -t DISKS < <(kt_discover_usb_disks)
if (( ${#DISKS[@]} == 0 )); then
  FAIL "No external USB storage detected. Plug your stick/SSD in and re-run."
else
  for line in "${DISKS[@]}"; do
    IFS=$'\t' read -r dev vendor model size transport <<<"$line"
    gib=$(( size / 1073741824 ))
    echo "     - $dev  $vendor $model  ${gib} GiB  [$transport]" | tee -a "$REPORT"
    if ! tarkin_is_safe_usb_disk "$dev" >/dev/null 2>&1; then
      FAIL "$dev refused as target: $(tarkin_is_safe_usb_disk "$dev" 2>&1 | head -n1)"
      continue
    fi
    if (( gib < 32 )); then WARN "$dev has ${gib} GiB (< 32 GiB recommended minimum; 4 GiB absolute minimum)."; else PASS "$dev is a safe external target (${gib} GiB)"; fi
    blockers="$(tarkin_stick_blockers "$dev" 2>/dev/null || true)"
    if [[ -n "$blockers" ]]; then
      WARN "$dev is currently in use by:"
      printf '%s\n' "$blockers" | cut -f2- | sed 's/^/          /' | tee -a "$REPORT" >/dev/null
    else
      PASS "$dev is not in use by any process or mount"
    fi
    if tarkin_is_tarkin_stick "$dev" 2>/dev/null; then echo "       (existing Kali Tarkin stick — resume possible)" | tee -a "$REPORT"; fi
  done
fi
ROOTDEV_DISK="$(rootdev -s -d 2>/dev/null || true)"
[[ -n "$ROOTDEV_DISK" ]] && echo "       internal ChromeOS disk (never a target): $ROOTDEV_DISK" | tee -a "$REPORT"
if tarkin_disk_hosts_system "$ROOTDEV_DISK" 2>/dev/null; then
  PASS "Internal disk confirmed as ChromeOS system disk (protected by multiple checks)"
else
  WARN "Could not confirm internal-disk system folders (running outside ChromeOS?)"
fi

# --- 6. workspace resources ---------------------------------------------------
SECTION "Workspace and network"
FREE_KB="$(df -Pk /var/tmp | awk 'NR==2{print $4}')"
if (( FREE_KB >= 6 * 1048576 )); then PASS "$((FREE_KB/1048576)) GiB free in /var/tmp (rootfs download needs ~6 GiB)"; else FAIL "Only $((FREE_KB/1048576)) GiB free in /var/tmp (need ~6 GiB)."; fi
if [[ -r /var/cache/shill/default.profile ]]; then PASS "ChromeOS saved Wi-Fi network found (installer can reuse it)"; else WARN "No saved ChromeOS Wi-Fi network — installer will prompt for Wi-Fi."; fi
if ip route 2>/dev/null | grep -q default; then PASS "Default network route present"; else WARN "No default route right now (you can still prepare; package install needs network)."; fi
if curl -fsSI --connect-timeout 8 https://kali.download/kali/ >/dev/null 2>&1; then PASS "https://kali.download reachable (Kali repos + rootfs)"; else WARN "https://kali.download not reachable right now — package install needs internet."; fi

# --- 7. project files ---------------------------------------------------------
SECTION "Project files"
PROJ_OK=1
for f in install.sh install/go.sh install/install-usb.sh install/rootfs.sh install/kernel.sh install/storage.sh \
         install/configure-kali.sh install/finalize.sh scripts/lib/chromeos.sh scripts/lib/storage.sh \
         scripts/lib/boot.sh scripts/lib/hardware.sh scripts/lib/security.sh scripts/lib/logging.sh \
         rootfs/usr/local/bin/tarkin-wifi rootfs/usr/local/libexec/tarkin/firstboot \
         rootfs/etc/systemd/system/tarkin-console.service config/cm1406.yaml VERSION; do
  [[ -f "$REPO_ROOT/$f" ]] || { FAIL "Missing project file: $f"; PROJ_OK=0; }
done
(( PROJ_OK )) && PASS "All required project files present"
if [[ -f "$REPO_ROOT/VERSION" ]]; then echo "       Kali Tarkin version: $(cat "$REPO_ROOT/VERSION")" | tee -a "$REPORT"; fi
STATE_DIR="${TARKIN_STATE_DIR:-/var/tmp/kali-tarkin-install}"
if [[ -f "$STATE_DIR/state" ]]; then
  WARN "Saved install progress found ($STATE_DIR/state) — install.sh will offer --resume."
  sed 's/^/       /' "$STATE_DIR/state" >> "$REPORT"
fi

# --- summary -------------------------------------------------------------------
{
  echo
  echo "SUMMARY: $FAILS blocking problem(s), $WARNS warning(s)."
} | tee -a "$REPORT"
if (( FAILS > 0 )); then
  printf '\n%s\n' "$(kt_c "PREFLIGHT FAILED: $FAILS blocking problem(s) — fix them before running install.sh." "$KT_C_RED")"
  exit 1
fi
printf '\n%s\n' "$(kt_c "PREFLIGHT PASSED: ready for  sudo bash install.sh" "$KT_C_GREEN")"
exit 0
