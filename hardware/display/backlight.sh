#!/bin/bash
# hardware/display/backlight.sh — CM1406 panel backlight: expose a stable name and
# sane step sizes. Wraps /sys/class/backlight (thin wrapper around tarkin-display).
set -u
exec /usr/local/bin/tarkin-display "$@"
