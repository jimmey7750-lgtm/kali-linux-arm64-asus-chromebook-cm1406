#!/usr/bin/env bash
set -euo pipefail
# scripts/verify-rootfs.sh — verify that a mounted Kali Tarkin root filesystem is coherent:
# real Kali/Debian userland (APT present, pacman absent), fstab PARTUUID matches the
# partition, systemd units and tarkin tools installed, kernel held in APT.
# Read-only. Usage: sudo bash scripts/verify-rootfs.sh [/dev/sdX2|/mnt]

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/chromeos.sh
. "$REPO_ROOT/scripts/lib/chromeos.sh"
# shellcheck source=lib/logging.sh
. "$REPO_ROOT/scripts/lib/logging.sh"

kt_banner "verify-rootfs"
TARGET="${1:-}"
FAILS=0
ok()   { echo " [OK]   $1"; }
bad()  { echo " [FAIL] $1" >&2; FAILS=$((FAILS+1)); }

MNT=""; PART=""
if [[ -n "$TARGET" && -d "$TARGET" ]]; then
  MNT="$TARGET"
elif [[ -n "$TARGET" && -b "$TARGET" ]]; then
  PART="$TARGET"
  MNT="$(mktemp -d /var/tmp/kt-vr.XXXXXX)"
  mount -o ro "$PART" "$MNT"
  trap 'umount "$MNT" 2>/dev/null; rmdir "$MNT" 2>/dev/null' EXIT
elif [[ -d /usr/local/kali-root ]]; then
  MNT=/usr/local/kali-root
else
  echo "Usage: $0 [/dev/sdX2|/mnt/path]" >&2; exit 1
fi
echo " rootfs at: $MNT"

# 1. real Kali/Debian userland
[[ -x "$MNT/usr/bin/apt-get" ]] && ok "APT present (dpkg-based Kali userland)" || bad "apt-get missing — not a Kali/Debian rootfs"
[[ -x "$MNT/usr/bin/dpkg" ]]    && ok "dpkg present" || bad "dpkg missing"
[[ -e "$MNT/etc/debian_version" || -e "$MNT/etc/os-release" ]] && ok "Debian-family rootfs markers present" || bad "no debian_version/os-release"
if [[ -e "$MNT/usr/bin/pacman" ]]; then
  bad "pacman present — Arch leftovers are forbidden in the final system (rule: no pacman in Kali)"
else
  ok "no pacman (rule respected)"
fi
if grep -qi 'ID=kali' "$MNT/etc/os-release" 2>/dev/null; then
  ok "os-release identifies Kali ($(grep '^VERSION=' "$MNT/etc/os-release" | head -1))"
elif grep -qi 'ID=debian' "$MNT/etc/os-release" 2>/dev/null; then
  ok "os-release identifies Debian base (debootstrap pre-kali-defaults stage)"
else
  bad "os-release has no kali/debian ID"
fi

# 2. boot coherence
PU="$(blkid -s PARTUUID -o value "${PART:-$MNT}" 2>/dev/null || true)"
if [[ -n "$PART" ]]; then
  FSTAB_PU="$(awk '$2=="/"{print $1}' "$MNT/etc/fstab" 2>/dev/null | sed 's/^PARTUUID=//')"
  [[ "${FSTAB_PU,,}" == "${PU,,}" ]] && ok "fstab PARTUUID ($FSTAB_PU) matches the partition" \
    || bad "fstab PARTUUID '$FSTAB_PU' != partition '$PU'"
fi
[[ -d "$MNT/usr/lib/modules" ]] && ok "kernel modules tree present ($(ls "$MNT/usr/lib/modules" | tr '\n' ' '))" || bad "no /usr/lib/modules"
grep -q 'linux-image' "$MNT/etc/apt/preferences.d/99-kali-tarkin-no-kernel" 2>/dev/null \
  && ok "APT holds linux-image-* (kernel never replaced)" || bad "kernel hold pin missing in apt preferences"

# 3. services / tools
for f in etc/systemd/system/tarkin-console.service etc/systemd/system/tarkin-firstboot.service \
         usr/local/bin/tarkin-wifi usr/local/bin/tarkin-diag usr/local/libexec/tarkin/firstboot; do
  [[ -e "$MNT/$f" ]] && ok "$f" || bad "missing $f"
done
[[ -x "$MNT/usr/bin/sudo" ]] && ok "sudo installed" || bad "sudo missing"
USERLINE="$(awk -F: '$1=="kali"{print $1}' "$MNT/etc/passwd" 2>/dev/null)"
[[ "$USERLINE" == kali ]] && ok "user kali exists" || bad "user kali missing"
grep -q '^root:!' "$MNT/etc/shadow" 2>/dev/null && ok "root login locked" || bad "root not locked"

if (( FAILS )); then
  echo "ROOTFS VERIFICATION FAILED ($FAILS problem(s))" >&2
  exit 1
fi
echo "ROOTFS VERIFICATION PASSED"
exit 0
