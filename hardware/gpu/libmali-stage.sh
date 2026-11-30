#!/bin/bash
# hardware/gpu/libmali-stage.sh — stage the ChromeOS Mali-G57 userspace blob (libmali)
# onto the Kali stick at install time. The blob is NEVER copied from the internet and
# NEVER committed to the repository: it comes from the ChromeOS installation already
# on the device, and only as an EXPERIMENTAL desktop opt-in.
#
# Usage: libmali-stage.sh <mnt>     (called by install/finalize.sh)
set -u
MNT="${1:?usage: libmali-stage.sh <mnt>}"
STAGE="$MNT/usr/lib/kali-tarkin/libmali"
mkdir -p "$STAGE"

copied=0
for cand in /usr/lib/libmali-*.so* /usr/lib/aarch64-linux-gnu/libmali-*.so* \
            /usr/lib/libmali*.so*; do
  [[ -e "$cand" ]] || continue
  cp -a "$cand" "$STAGE/" && copied=1
done

if (( copied )); then
  echo "[gpu] staged ChromeOS libmali blob(s): $(ls "$STAGE" | tr '\n' ' ')"
  echo "[gpu] EXPERIMENTAL: linked in at first boot only when Hyprland is chosen."
else
  echo "[gpu] no ChromeOS libmali found on this device; GPU desktop stays software-rendered."
  rmdir "$STAGE" 2>/dev/null || true
fi
exit 0
