#!/usr/bin/env bash
# =============================================================================
# configure-desktop.sh — environnement graphique du rootfs Kali
#
# Choix par défaut : XFCE (stabilité, Xorg + llvmpipe/soft) — priorité v1.
# Options : --labwc / --hyprland (Wayland ; accélération GPU via libmali+KBase,
# méthode PROUVÉE sur le CM1406 par le dépôt de référence — hors périmètre v1).
#
# Critères docs/COMPATIBILITY.md : ARM64 natif, mémoire faible, clavier/touchpad.
# Ne recommande aucun compositeur sans test matériel : labwc/hyprland = optionnel.
#
# Statut : PARTIAL — packages XFCE vérifiables par apt ; séance graphique réelle
#          à valider en Phase 4 (test USB).
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

wm="${DESKTOP_PRIMARY}"
case "${1:-}" in
  --xfce) wm="xfce" ;;
  --labwc) wm="labwc" ;;
  --hyprland) wm="hyprland" ;;
  -h|--help) grep '^#' "$0" | head -18; exit 0 ;;
esac

rootfs="${KALI_PROJ_ROOT}/build/rootfs"
[[ -d "$rootfs" ]] || die "rootfs absent : lancez build-kali-rootfs.sh + configure-kali.sh"

info "=== configure-desktop — WM cible : $wm ==="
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
      set -e
      export DEBIAN_FRONTEND=noninteractive
      apt-get -y install kali-desktop-xfce xserver-xorg-video-fbdev x11-xserver-utils \
        xfce4-terminal thunar network-manager-gnome pavucontrol 2>&1 || exit 30
      systemctl set-default graphical.target
    " || die "installation XFCE échouée (code $?)"
    ok "XFCE installé (rendu logiciel/llvmpipe en v1 — GPU accéléré documenté dans COMPATIBILITY.md)"
    ;;
  labwc|hyprland)
    warn "$wm = Wayland. Accélération GPU : nécessite libmali (copié depuis ChromeOS, KBase r54p1) + EGL — voir docs/COMPATIBILITY.md et le dépôt de référence (install-hyprland.sh). Option NON VALIDÉE sur Kali."
    chroot_q "
      set -e
      export DEBIAN_FRONTEND=noninteractive
      apt-get -y install $wm seatd foot || exit 30
      systemctl enable seatd || true
    " || die "installation $wm échouée"
    ok "$wm installé — session à tester d'abord depuis USB"
    ;;
esac

info "Rappel v1 : XFCE sous Xorg avec GL logiciel est le chemin le plus stable. L'accélération Mali-G57 (libmali/Zink) est une évolution séparée, validée uniquement sur Arch par le dépôt de référence."
