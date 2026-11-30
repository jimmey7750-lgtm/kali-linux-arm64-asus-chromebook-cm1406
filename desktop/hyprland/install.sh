#!/bin/bash
# desktop/hyprland/install.sh — Kali Hyprland (Wayland) desktop for the CM1406.
# EXPERIMENTAL: GPU acceleration depends on the staged ChromeOS libmali (docs/GPU.md).
# On failure the caller falls back to XFCE; this script never breaks the boot.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

echo "== Kali Tarkin — Hyprland install (EXPERIMENTAL) =="
apt-get update -o Acquire::Retries=3
apt-get install -y --no-install-recommends \
  hyprland xdg-desktop-portal-hyprland \
  waybar wofi foot grim slurp wl-clipboard \
  xdg-user-dirs || {
    echo "[!] Hyprland packages unavailable in this Kali snapshot." >&2
    exit 1
  }

# GPU staging (ChromeOS libmali copied at install time)
if [[ -x /usr/local/libexec/tarkin/gpu-setup ]]; then
  /usr/local/libexec/tarkin/gpu-setup || true
fi

# Hyprland autostart for user kali
sudo -u kali mkdir -p /home/kali/.config/hypr
sudo -u kali tee /home/kali/.config/hypr/hyprland.conf >/dev/null <<'EOF'
# Kali Tarkin — Hyprland (EXPERIMENTAL on Mali-G57)
monitor = ,preferred,auto,1
exec-once = /usr/local/bin/tarkin-comfort-start
exec-once = /usr/local/bin/hardware/keyboard/chromeos-keys.sh 2>/dev/null || true
env = XCURSOR_SIZE,24
general { gaps_in = 4; gaps_out = 8; border_size = 2; col.active_border = rgb(57abff); }
decoration { rounding = 6; }
input { touchpad { natural_scroll = false; tap-to-click = true; } }
bind = SUPER, Q, exec, foot
bind = SUPER, M, exec, wofi --show drun
bind = SUPER, L, exec, /usr/local/bin/tarkin-lock
EOF
chown -R kali:kali /home/kali/.config/hypr

# Terminal profile: do not let lightdm fight the tty session
systemctl set-default multi-user.target
systemctl disable tarkin-console.service 2>/dev/null || true
echo "[OK] Hyprland installed. Start it with: tarkin-session hyprland"
