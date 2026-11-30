#!/bin/bash
# hardware/keyboard/chromeos-keys.sh — Chromebook top-row key handling under Kali.
# Maps the brightness/volume keys to tarkin-display / pactl. Runs from the session.
set -u
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

if ! command -v xbindkeys >/dev/null 2>&1 && ! command -v sxhkd >/dev/null 2>&1; then
  echo "[keys] install xbindkeys (X11) or sxhkd (Wayland) for top-row key bindings" >&2
  exit 0
fi

CONF="$HOME/.config/xbindkeysrc"
mkdir -p "$HOME/.config"
cat > "$CONF" <<'EOF'
# Kali Tarkin — Chromebook top row (brightness)
"tarkin-display up"
  XF86MonBrightnessUp
"tarkin-display down"
  XF86MonBrightnessDown
# volume
"pactl set-sink-mute @DEFAULT_SINK@ toggle"
  XF86AudioMute
"pactl set-sink-volume @DEFAULT_SINK@ +5%"
  XF86AudioRaiseVolume
"pactl set-sink-volume @DEFAULT_SINK@ -5%"
  XF86AudioLowerVolume
EOF
command -v xbindkeys >/dev/null 2>&1 && xbindkeys -f "$CONF" 2>/dev/null &
echo "[keys] bindings loaded from $CONF"
