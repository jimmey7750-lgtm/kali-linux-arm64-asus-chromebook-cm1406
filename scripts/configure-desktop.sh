#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

usage() {
  cat <<'EOF'
usage : configure-desktop.sh [--xfce|--labwc|--hyprland]

installe un bureau dans build/rootfs. xfce par défaut (rendu logiciel).
labwc et hyprland sont installés sans accélération GPU et non validés sur Kali.
EOF
}

wm="${DESKTOP_PRIMARY}"
case "${1:-}" in
  --xfce) wm="xfce" ;;
  --labwc) wm="labwc" ;;
  --hyprland) wm="hyprland" ;;
  -h|--help) usage; exit 0 ;;
esac

rootfs="${KALI_PROJ_ROOT}/build/rootfs"
[[ -d "$rootfs" ]] || die "rootfs absent : lancez build-kali-rootfs.sh puis configure-kali.sh"

info "=== configure-desktop : $wm ==="
if [[ "${KALI_DRY_RUN:-1}" == "1" ]]; then
  warn "[SIMULATION] rien d'exécuté"
  exit 0
fi
require_root

hostarch="$(uname -m)"
if [[ "$hostarch" != "aarch64" ]]; then
  chroot_q() { chroot "$rootfs" /usr/bin/qemu-aarch64-static /bin/bash -ec "$1"; }
else
  chroot_q() { chroot "$rootfs" /bin/bash -ec "$1"; }
fi

case "$wm" in
  xfce)
    chroot_q "
      export DEBIAN_FRONTEND=noninteractive
      apt-get -y install kali-desktop-xfce xserver-xorg-video-fbdev x11-xserver-utils \
        xfce4-terminal thunar network-manager-gnome pavucontrol 2>&1 || exit 30
      systemctl set-default graphical.target
    " || die "installation XFCE échouée"
    ok "XFCE installé (rendu logiciel)"
    ;;
  labwc|hyprland)
    warn "$wm sans accélération GPU : libmali n'est pas installée par ce script, non validé sur Kali"
    chroot_q "
      export DEBIAN_FRONTEND=noninteractive
      apt-get -y install $wm seatd foot || exit 30
      systemctl enable seatd || true
    " || die "installation $wm échouée"
    ok "$wm installé — à tester d'abord depuis USB"
    ;;
esac
