#!/usr/bin/env bash
set -euo pipefail

# install.sh — Kali Tarkin entry point (command 2 of the two-command install):
#
#   cd /var/tmp/kali-tarkin && sudo bash scripts/preflight-cm1406.sh   # command 1 (read-only)
#   sudo bash install.sh                                              # command 2 (this file)
#
# ChromeOS stays intact on the internal eMMC; Kali goes to an external USB/SSD only.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! [[ -d "$REPO_ROOT/install" && -f "$REPO_ROOT/install/go.sh" ]]; then
  echo "[-] install/install-usb.sh not found. The repository layout is broken." >&2
  exit 1
fi

exec bash "$REPO_ROOT/install/go.sh" "$@"
