#!/usr/bin/env bash
set -euo pipefail
# scripts/identify-device.sh — identify the Chromebook and say whether it is a CM1406.
# Read-only. Prints a verdict: SUPPORTED / NOT SUPPORTED.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/chromeos.sh
. "$REPO_ROOT/scripts/lib/chromeos.sh"
# shellcheck source=lib/logging.sh
. "$REPO_ROOT/scripts/lib/logging.sh"
# shellcheck source=lib/hardware.sh
. "$REPO_ROOT/scripts/lib/hardware.sh"

kt_banner "identify-device"
echo " compatible : $(kt_board_compatible | tr '\n' ' ')"
echo " model      : $(kt_board_model)"
echo " kernel     : $(kt_kernel_version)  ($(kt_cpu_arch))"
echo " ChromeOS   : $(kt_chromeos_version)"
echo " RAM        : $(kt_ram_mib) MiB"
echo " GPU        : $(kt_gpu_info)"
echo " Wi-Fi      : $(kt_wifi_info)"
echo
if kt_hardware_supported; then
  printf '%s\n' "$(kt_c "VERDICT: SUPPORTED (google,tarkin = ASUS Chromebook CM1406)." "$KT_C_GREEN")"
  exit 0
else
  printf '%s\n' "$(kt_c "VERDICT: NOT SUPPORTED — this project runs only on google,tarkin." "$KT_C_RED")"
  exit 1
fi
