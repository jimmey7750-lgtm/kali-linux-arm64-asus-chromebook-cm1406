#!/bin/bash
# desktop/xfce/install.sh — Kali XFCE desktop for the CM1406 (APT, Debian/Kali only).
# Run inside the Kali Tarkin stick (or via: sudo kali-tarkin-desktop xfce).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

echo "== Kali Tarkin — XFCE desktop install =="
apt-get update -o Acquire::Retries=3
apt-get install -y --no-install-recommends \
  kali-desktop-xfce lightdm lightdm-gtk-greeter \
  xfce4-terminal thunar mousepad ristretto \
  firefox-esr pavucontrol network-manager-gnome \
  fonts-croscore gnome-themes-extra || {
    # retry without --no-install-recommends for the metapackage
    apt-get install -y kali-desktop-xfce lightdm lightdm-gtk-greeter
  }

# Kali-ish dark look: prefer the Kali theme when kali-themes is available.
apt-get install -y kali-themes 2>/dev/null || true
if command -v xfconf-query >/dev/null 2>&1; then
  sudo -u kali xfconf-query -c xsettings -p /Net/ThemeName -s "Kali-Dark" 2>/dev/null || true
  sudo -u kali xfconf-query -c xfwm4 -p /general/theme -s "Kali-Dark" 2>/dev/null || true
fi

systemctl set-default graphical.target
systemctl enable lightdm.service
systemctl disable tarkin-console.service 2>/dev/null || true
echo "[OK] XFCE installed — reboot to start LightDM."
