#!/usr/bin/env bash
set -uo pipefail
# scripts/diagnostic.sh — one-shot diagnostic report for bug reports.
# Combines board, boot, storage, rootfs and network state. READ-ONLY.
# Output is masked (no MAC addresses, no Wi-Fi passphrases, no private IPs).
# Usage: bash scripts/diagnostic.sh [> diagnostic.txt]

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/chromeos.sh
. "$REPO_ROOT/scripts/lib/chromeos.sh"
# shellcheck source=lib/logging.sh
. "$REPO_ROOT/scripts/lib/logging.sh"
# shellcheck source=lib/hardware.sh
. "$REPO_ROOT/scripts/lib/hardware.sh"
# shellcheck source=lib/storage.sh
. "$REPO_ROOT/scripts/lib/storage.sh"
# shellcheck source=lib/boot.sh
. "$REPO_ROOT/scripts/lib/boot.sh"

{
echo "============================================================"
echo " KALI TARKIN DIAGNOSTIC  v$(cat "$REPO_ROOT/VERSION" 2>/dev/null || echo '?')"
echo " date: $(date -u +%FT%TZ)   uname: $(uname -a)"
echo "============================================================"

echo; echo "== 1. board =="
kt_detect_hardware_report

echo; echo "== 2. boot flags =="
tarkin_usb_boot_state 2>/dev/null || echo " (no USB boot flags readable)"
echo " dev_boot_signed_only=$(crossystem dev_boot_signed_only 2>/dev/null || echo '?')"
echo " active kernel part: $(kt_active_chromeos_kernel_part 2>/dev/null || echo '?')"
echo " running root: $(rootdev -s 2>/dev/null || echo '?') on $(rootdev -s -d 2>/dev/null || echo '?')"

echo; echo "== 3. external storage =="
lsblk -o NAME,SIZE,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS 2>/dev/null | sed 's/^/ /'
for d in $(tarkin_usb_disks 2>/dev/null); do
  echo " -- $d"
  echo "    tarkin-stick: $(tarkin_is_tarkin_stick "$d" 2>/dev/null && echo yes || echo no)"
  echo "    safe-target: $(tarkin_is_safe_usb_disk "$d" 2>&1 | head -1)"
  tarkin_stick_blockers "$d" 2>/dev/null | cut -f2- | sed 's/^/    in-use: /'
done

echo; echo "== 4. stick rootfs (if mounted) =="
if mountpoint -q /usr/local/kali-root 2>/dev/null; then
  echo " mounted at /usr/local/kali-root"
  bash "$REPO_ROOT/scripts/verify-rootfs.sh" /usr/local/kali-root 2>&1 | sed 's/^/ /'
fi

echo; echo "== 5. network (masked) =="
ip -br addr 2>/dev/null | sed 's/^/ /' | kt_mask_secrets
ip route 2>/dev/null | sed 's/^/ /'
echo " resolv.conf: $(readlink -f /etc/resolv.conf 2>/dev/null)"

echo; echo "== 6. services (on Kali stick, if running Kali) =="
if [[ -d /etc/tarkin ]]; then
  systemctl --failed --no-pager 2>/dev/null | sed 's/^/ /'
  systemctl is-active tarkin-console tarkin-bootcheck 2>/dev/null | sed 's/^/ /'
  echo " version: $(cat /etc/tarkin/version 2>/dev/null)"
else
  echo " (not running from a Kali Tarkin stick right now)"
fi

echo; echo "== 7. last kernel messages =="
dmesg 2>/dev/null | tail -n 40 | sed 's/^/ /' || echo " (dmesg unavailable)"

echo; echo "============================================================"
echo " End of report. Attach this file when reporting a problem."
echo "============================================================"
} | kt_mask_secrets
