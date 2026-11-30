#!/bin/bash
# desktop/terminal/install.sh — terminal-only profile: ensures the console session
# (cage + foot) is what starts at boot. The lightest option for the CM1406.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

echo "== Kali Tarkin — terminal-only profile =="
apt-get update -o Acquire::Retries=3
apt-get install -y --no-install-recommends foot cage || apt-get install -y foot

systemctl set-default multi-user.target
systemctl enable tarkin-console.service
systemctl disable lightdm.service 2>/dev/null || true
echo "[OK] terminal profile active (tarkin-console at boot)."
