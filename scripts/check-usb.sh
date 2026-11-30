#!/usr/bin/env bash
set -euo pipefail
# scripts/check-usb.sh — health check of a Kali Tarkin stick while running ChromeOS.
# ADAPTED FROM the reference scripts/check-usb.sh (fstab / modules / firmware / services /
# linger / pstore checks), with Arch-specific checks replaced by Debian/Kali ones.
# Read-only. Usage: sudo bash scripts/check-usb.sh [/dev/sdX]

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/chromeos.sh
. "$REPO_ROOT/scripts/lib/chromeos.sh"
# shellcheck source=lib/logging.sh
. "$REPO_ROOT/scripts/lib/logging.sh"

kt_banner "check-usb"
FAILS=0; WARNS=0
ok()  { echo " [OK]   $1"; }
warn(){ echo " [WARN] $1"; WARNS=$((WARNS+1)); }
bad() { echo " [FAIL] $1" >&2; FAILS=$((FAILS+1)); }

DEV="${1:-}"
if [[ -z "$DEV" ]]; then
  # auto-pick a Tarkin stick
  for d in $(tarkin_usb_disks); do tarkin_is_tarkin_stick "$d" 2>/dev/null && { DEV="$d"; break; }; done
fi
[[ -n "$DEV" && -b "$DEV" ]] || { echo "[-] No Kali Tarkin stick found (pass /dev/sdX)." >&2; exit 1; }
P1="$(tarkin_part "$DEV" 1)"; P2="$(tarkin_part "$DEV" 2)"
echo " stick: $DEV"

# 1. kernel partition + signature
if [[ -b "$P1" ]]; then
  TMP="$(mktemp -d /var/tmp/kt-cu.XXXXXX)"; trap 'rm -rf "$TMP"' EXIT
  dd if="$P1" of="$TMP/k.bin" bs=1M status=none
  if futility vbutil_kernel --verify "$TMP/k.bin" >/dev/null 2>&1; then ok "signed kernel on $P1 verifies"; else bad "kernel on $P1 does NOT verify"; fi
  if tarkin_is_tarkin_stick "$DEV"; then ok "GPT layout is KERN-A + KALI label"; else bad "GPT layout is not the Tarkin layout (cgpt type/label mismatch)"; fi
else bad "kernel partition $P1 missing"; fi

# 2. root partition + fstab PARTUUID
if [[ -b "$P2" ]]; then
  MNT="$(mktemp -d /var/tmp/kt-cum.XXXXXX)"
  if mount -o ro "$P2" "$MNT" 2>/dev/null; then
    ok "root partition $P2 mounts"
    PU="$(blkid -s PARTUUID -o value "$P2")"
    FPU="$(awk '$2=="/"{print $1}' "$MNT/etc/fstab" 2>/dev/null | sed 's/^PARTUUID=//')"
    [[ "${FPU,,}" == "${PU,,}" ]] && ok "fstab PARTUUID matches ($FPU)" || bad "fstab PARTUUID '$FPU' != '$PU'"
    # modules for the stock kernel
    KVER="$(uname -r)"
    [[ -d "$MNT/usr/lib/modules/$KVER" ]] && ok "modules for $KVER present" || bad "no modules for $KVER in the rootfs"
    # firmware
    MTN="$(find "$MNT/usr/lib/firmware" -iname '*mt7925*' 2>/dev/null | wc -l)"
    (( MTN > 0 )) && ok "MT7925 firmware present ($MTN)" || warn "no MT7925 firmware in the rootfs"
    # services
    for u in tarkin-console.service seatd.service systemd-networkd.service; do
      if [[ -L "$MNT/etc/systemd/system/multi-user.target.wants/$u" || -f "$MNT/etc/systemd/system/$u" || -f "$MNT/usr/lib/systemd/system/$u" ]]; then
        ok "unit available: $u"
      else
        warn "unit missing: $u"
      fi
    done
    # user + linger
    grep -q '^kali:' "$MNT/etc/passwd" && ok "user kali exists" || bad "user kali missing"
    [[ -f "$MNT/var/lib/systemd/linger/kali" ]] && ok "lingering enabled for kali" || warn "linger flag missing for kali"
    # firstboot state
    if [[ -f "$MNT/var/lib/kali-tarkin/firstboot.pending" ]]; then
      warn "first-boot still pending (normal right after install)"
    elif [[ -f "$MNT/var/lib/kali-tarkin/firstboot.failed" ]]; then
      bad "first-boot FAILED: $(cat "$MNT/var/lib/kali-tarkin/firstboot.reason" 2>/dev/null | head -c 300)"
    else
      ok "first-boot state: done/absent"
    fi
    # kernel hold
    grep -q 'linux-image' "$MNT/etc/apt/preferences.d/99-kali-tarkin-no-kernel" 2>/dev/null && ok "APT kernel hold present" || bad "APT kernel hold missing"
    umount "$MNT" 2>/dev/null || true
  else
    bad "cannot mount $P2"
  fi
  rmdir "$MNT" 2>/dev/null || true
fi

# 3. in-use check
BLOCKERS="$(tarkin_stick_blockers "$DEV" 2>/dev/null || true)"
if [[ -n "$BLOCKERS" ]]; then
  warn "stick currently in use:"
  printf '%s\n' "$BLOCKERS" | cut -f2- | sed 's/^/       - /'
else
  ok "stick not in use"
fi

# 4. pstore (kernel logs from a previous boot, if any)
if [[ -d /sys/fs/pstore ]]; then
  first_pstore=""
  for f in /sys/fs/pstore/*; do [[ -e "$f" ]] && { first_pstore="$f"; break; }; done
  if [[ -n "$first_pstore" ]]; then
    warn "pstore holds logs from a previous boot (see /sys/fs/pstore)"
  else
    ok "pstore empty"
  fi
fi

echo
if (( FAILS )); then echo "CHECK-USB: $FAILS problem(s), $WARNS warning(s)." >&2; exit 1; fi
echo "CHECK-USB: all checks passed ($WARNS warning(s))."
exit 0
