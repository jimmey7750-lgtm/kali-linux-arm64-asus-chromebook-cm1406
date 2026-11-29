#!/usr/bin/env bash
# =============================================================================
# install.sh — point d'entrée unique (cible d'usage final : sudo bash install.sh)
#
# Modes (niveaux de sécurité croissants) :
#   audit        (défaut, lecture seule) identification + rapport + verdicts
#   preparation  téléchargements vérifiés + rootfs Kali (aucune écriture disque)
#   usb          installation sur support USB externe (confirmation typée)
#   internal     VERROUILLÉ : refuse tant que verify.sh check-internal-gate ne
#                passe pas, puis confirmation humaine distincte obligatoire
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/scripts/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

mode="${1:-audit}"
[[ $# -gt 0 ]] && shift

case "$mode" in
  audit)
    info "=== MODE 1 : AUDIT (lecture seule) ==="
    bash "$KALI_PROJ_ROOT/scripts/detect-environment.sh"
    bash "$KALI_PROJ_ROOT/scripts/identify-board.sh"
    bash "$KALI_PROJ_ROOT/scripts/hardware-report.sh"
    bash "$KALI_PROJ_ROOT/scripts/check-bootchain.sh"
    bash "$KALI_PROJ_ROOT/scripts/check-kernel.sh"
    bash "$KALI_PROJ_ROOT/scripts/preflight.sh"
    info "Audit terminé. Rapports dans output/ — étapes suivantes : docs/INSTALL.md"
    ;;

  preparation)
    info "=== MODE 2 : PRÉPARATION (aucune modification de partition interne) ==="
    KALI_DRY_RUN=0 bash "$KALI_PROJ_ROOT/scripts/build-kali-rootfs.sh" "$@"
    KALI_DRY_RUN=0 bash "$KALI_PROJ_ROOT/scripts/configure-kali.sh" "$KALI_PROJ_ROOT/build/rootfs"
    KALI_DRY_RUN=0 bash "$KALI_PROJ_ROOT/scripts/configure-desktop.sh" || true
    info "Préparation terminée. Rootfs prêt : build/rootfs — étape suivante : mode usb."
    ;;

  usb)
    info "=== MODE 3 : USB (support externe EFFACÉ, eMMC intact) ==="
    KALI_DRY_RUN=0 bash "$KALI_PROJ_ROOT/scripts/install-usb.sh" "$@"
    ;;

  internal)
    echo
    warn "MODE 4 : INSTALLATION INTERNE — restera BLOQUÉ tant que les conditions de sécurité ne sont pas satisfaites."
    if ! internal_is_unlocked; then
      bash "$KALI_PROJ_ROOT/scripts/verify.sh" check-internal-gate || true
      bash "$KALI_PROJ_ROOT/scripts/install-internal.sh" "$@" || true
      exit 2
    fi
    KALI_DRY_RUN="${KALI_DRY_RUN:-1}" bash "$KALI_PROJ_ROOT/scripts/install-internal.sh" "$@"
    ;;

  -h|--help|help)
    sed -n '2,20p' "$0" | sed 's/^# \{0,2\}//'
    echo "Options USB  : --target /dev/sdX [--execute|--dry-run]"
    echo "Options prep : [--tarball URL --sum SOMME]"
    ;;

  *)
    die "mode inconnu : $mode (audit|preparation|usb|internal|help)"
    ;;
esac
