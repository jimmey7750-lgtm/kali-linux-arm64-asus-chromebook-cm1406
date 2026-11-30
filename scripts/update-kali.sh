#!/usr/bin/env bash
set -euo pipefail
# scripts/update-kali.sh — safe Kali package update for a running Kali Tarkin system.
# Separates package updates from the boot layer:
#   * APT keeps its normal cryptographic verification (never disabled).
#   * linux-image-* is held, so apt can never install or replace the ChromeOS kernel.
#   * Boot files (kernel partition, cmdline) are never touched by this script.
# Run it INSIDE Kali (as root).

KT_LOG="${KT_LOG:-/var/log/kali-tarkin-update.log}"

usage() {
  cat <<'EOF'
Usage: sudo update-kali [--check-only] [--security-only]

  --check-only     show what would be upgraded, change nothing
  --security-only  apt-get upgrade --only-upgrade security fixes

The ChromeOS kernel is held (apt preferences) and is never touched.
EOF
}

CHECK_ONLY=0; SEC_ONLY=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --check-only) CHECK_ONLY=1; shift ;;
    --security-only) SEC_ONLY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "[-] Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

[[ "$EUID" -eq 0 ]] || { echo "[-] Run as root (sudo update-kali)." >&2; exit 1; }
[[ -x /usr/bin/apt-get ]] || { echo "[-] apt-get not found — this does not look like a Kali system." >&2; exit 1; }

# Guard: refuse to run if someone removed the kernel hold (accidental kernel install).
if [[ -f /etc/apt/preferences.d/99-kali-tarkin-no-kernel ]]; then
  echo "== Kernel hold present (linux-image-* pinned)."
else
  echo "[-] REFUSING: /etc/apt/preferences.d/99-kali-tarkin-no-kernel is missing." >&2
  echo "    Without it, apt could install a generic kernel and break the boot." >&2
  echo "    Restore it (see scripts/repair-rootfs.sh) before updating." >&2
  exit 1
fi

exec >> "$KT_LOG" 2>&1
echo "[i] update-kali started $(date -u +%FT%TZ) args: $*"
echo "    log: $KT_LOG"

apt-get update -o Acquire::Retries=3
if (( CHECK_ONLY )); then
  apt-get -s dist-upgrade | tail -n 30
  echo "[i] check-only: nothing was installed."
  exit 0
fi
if (( SEC_ONLY )); then
  apt-get -y --only-upgrade upgrade
else
  apt-get -y dist-upgrade
fi
apt-get -y autoremove --purge
echo "[i] update-kali finished $(date -u +%FT%TZ)."
echo "[i] Kernel/boot layer untouched; a reboot is only needed if a held-for-reboot package says so."
exit 0
