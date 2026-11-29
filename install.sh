#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/scripts/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

usage() {
  cat <<'EOF'
usage : install.sh [mode] [options]

modes :
  audit        lecture seule : identification, rapports, verdicts (défaut)
  preparation  construit le rootfs Kali dans build/ (à lancer avec sudo)
  usb          écrit Kali sur une clé USB (plan seul sans --execute)
  internal     verrouillé tant que verify.sh check-internal-gate échoue

options usb         : --target /dev/sdX [--execute|--dry-run]
options preparation : [--tarball URL --sum SOMME]
EOF
}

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
    [[ $EUID -eq 0 ]] || die "la préparation demande root : sudo bash install.sh preparation"
    KALI_DRY_RUN=0 bash "$KALI_PROJ_ROOT/scripts/build-kali-rootfs.sh" "$@"
    KALI_DRY_RUN=0 bash "$KALI_PROJ_ROOT/scripts/configure-kali.sh" "$KALI_PROJ_ROOT/build/rootfs"
    KALI_DRY_RUN=0 bash "$KALI_PROJ_ROOT/scripts/configure-desktop.sh" \
      || warn "configure-desktop.sh a échoué : le rootfs n'a pas de bureau (voir logs/)"
    info "Préparation terminée. Rootfs prêt : build/rootfs — étape suivante : mode usb."
    ;;

  usb)
    info "=== MODE 3 : USB (support externe EFFACÉ avec --execute, eMMC intact) ==="
    KALI_DRY_RUN=1 bash "$KALI_PROJ_ROOT/scripts/install-usb.sh" "$@"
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
    usage
    ;;

  *)
    die "mode inconnu : $mode (audit|preparation|usb|internal|help)"
    ;;
esac
