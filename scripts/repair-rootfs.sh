#!/usr/bin/env bash
set -euo pipefail
# scripts/repair-rootfs.sh — repair common rootfs problems on a Kali Tarkin stick:
# fstab PARTUUID, systemd wants, user/sudo, linger, kernel hold, resolv.conf.
# Read/write on the STICK ONLY (mounted at /usr/local/kali-root), never ChromeOS.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/chromeos.sh
. "$REPO_ROOT/scripts/lib/chromeos.sh"
# shellcheck source=lib/logging.sh
. "$REPO_ROOT/scripts/lib/logging.sh"

kt_banner "repair-rootfs"
FAILS=0
ok()  { echo " [OK]   $1"; }
fix() { echo " [FIX]  $1"; }
bad() { echo " [FAIL] $1" >&2; FAILS=$((FAILS+1)); }

[[ "$EUID" -eq 0 ]] || { echo "[-] Run as root." >&2; exit 1; }

DEV="${1:-}"
if [[ -z "$DEV" ]]; then
  for d in $(tarkin_usb_disks); do tarkin_is_tarkin_stick "$d" 2>/dev/null && { DEV="$d"; break; }; done
fi
[[ -n "$DEV" && -b "$DEV" ]] || { echo "[-] No Tarkin stick found (pass /dev/sdX)." >&2; exit 1; }
P2="$(tarkin_part "$DEV" 2)"
echo " stick: $DEV (root: $P2)"

# mount (use an existing mount if present)
MNT=""
if findmnt -rn -S "$P2" | grep -q .; then
  MNT="$(findmnt -rn -S "$P2" -o TARGET | head -1)"
  echo " rootfs already mounted at $MNT"
else
  MNT="$(mktemp -d /var/tmp/kt-rr.XXXXXX)"
  mount "$P2" "$MNT" || { echo "[-] cannot mount $P2" >&2; exit 1; }
  trap 'umount "$MNT" 2>/dev/null; rmdir "$MNT" 2>/dev/null' EXIT
fi

# 1. fstab PARTUUID
PU="$(blkid -s PARTUUID -o value "$P2")"
FPU="$(awk '$2=="/"{print $1}' "$MNT/etc/fstab" 2>/dev/null | sed 's/^PARTUUID=//')"
if [[ -n "$PU" && "${FPU,,}" != "${PU,,}" ]]; then
  printf 'PARTUUID=%s / ext4 defaults,noatime,commit=120 0 1\ntmpfs /tmp tmpfs defaults,size=50%% 0 0\n' "$PU" > "$MNT/etc/fstab"
  fix "fstab rewritten with PARTUUID=$PU"
else
  ok "fstab PARTUUID correct"
fi

# 2. systemd wants
WANTS="$MNT/etc/systemd/system/multi-user.target.wants"
mkdir -p "$WANTS" "$MNT/etc/systemd/system/timers.target.wants"
for u in tarkin-console.service tarkin-bootcheck.service seatd.service; do
  if [[ -f "$MNT/etc/systemd/system/$u" || -f "$MNT/usr/lib/systemd/system/$u" ]]; then
    [[ -e "$WANTS/$u" ]] || { ln -sfn "/etc/systemd/system/$u" "$WANTS/$u" 2>/dev/null || ln -sfn "/usr/lib/systemd/system/$u" "$WANTS/$u"; fix "enabled $u"; }
  fi
done
[[ -e "$MNT/etc/systemd/system/timers.target.wants/tarkin-bootlog.timer" ]] || {
  if [[ -f "$MNT/etc/systemd/system/tarkin-bootlog.timer" || -f "$MNT/usr/lib/systemd/system/tarkin-bootlog.timer" ]]; then
    ln -sfn "/etc/systemd/system/tarkin-bootlog.timer" "$MNT/etc/systemd/system/timers.target.wants/tarkin-bootlog.timer" 2>/dev/null || true
    fix "enabled tarkin-bootlog.timer"
  fi
}

# 3. user + sudo
if ! grep -q '^kali:' "$MNT/etc/passwd"; then
  if chroot "$MNT" /usr/sbin/useradd -m -s /bin/bash -G sudo,audio,video,input,render,plugdev,netdev,wheel kali 2>/dev/null; then
    fix "recreated user kali (set a password: sudo chroot $MNT passwd kali)"
  else
    bad "could not recreate user kali"
  fi
else ok "user kali exists"; fi
if grep -q '^kali ALL=' "$MNT/etc/sudoers" 2>/dev/null || grep -q '^%sudo' "$MNT/etc/sudoers" 2>/dev/null; then
  ok "sudoers grants sudo to kali/%sudo"
else
  echo " [WARN] no sudoers entry found for kali — sudo may not work" >&2
fi

# 4. linger + journal
mkdir -p "$MNT/var/lib/systemd/linger" "$MNT/var/log/journal"
[[ -f "$MNT/var/lib/systemd/linger/kali" ]] || { : > "$MNT/var/lib/systemd/linger/kali"; fix "enabled lingering for kali (cage needs /run/user/<uid>)"; }
ok "lingering for kali"

# 5. kernel hold
PREF="$MNT/etc/apt/preferences.d/99-kali-tarkin-no-kernel"
if [[ ! -f "$PREF" ]]; then
  mkdir -p "$(dirname "$PREF")"
  printf 'Package: linux-image-* linux-headers-* linux-kbuild-* linux-libc-dev*\nPin: release *\nPin-Priority: -1\n' > "$PREF"
  fix "recreated APT kernel hold"
else ok "APT kernel hold present"; fi

# 6. resolv.conf
if [[ -e "$MNT/etc/resolv.conf" && ! -L "$MNT/etc/resolv.conf" && -f "$MNT/etc/resolv.conf" ]]; then
  rm -f "$MNT/etc/resolv.conf"
  ln -sfn /run/systemd/resolve/stub-resolv.conf "$MNT/etc/resolv.conf"
  fix "resolv.conf now points at systemd-resolved"
else ok "resolv.conf setup sane"; fi

sync
echo
if (( FAILS )); then echo "REPAIR-ROOTFS: $FAILS problem(s) remain." >&2; exit 1; fi
echo "REPAIR-ROOTFS: rootfs repaired/verified."
exit 0
