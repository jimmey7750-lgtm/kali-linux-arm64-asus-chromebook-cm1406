#!/usr/bin/env bash
# =============================================================================
# detect-environment.sh — identifie l'environnement d'exécution et ses limites
#
# Statut : PASS (testé dans le bac à sable x86_64 et prévu pour Crostini/VT2)
# Sortie : ligne lisible + JSON sur stdout (ex: {"environment":"crostini"})
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

env="$(detect_environment)"
case "$env" in
  crostini)
    info "Environnement : CROSTINI (conteneur Debian dans la VM termina)."
    echo "  Visible ici   : kernel guest, /proc/device-tree de la VM crosvm, CPU/mémoire, réseau du conteneur."
    echo "  INVISIBLE ici : eMMC interne (/dev/mmcblk0), crossystem, cgpt, futility, HWID, partitions ChromeOS."
    echo "  Commandes à exécuter ailleurs : VT2 (Ctrl+Alt+Refresh, login chronos) en Developer Mode."
    ;;
  chromeos-vt2)
    info "Environnement : CHROMEOS VT2 (hôte, Developer Mode attendu)."
    echo "  Visible ici   : eMMC, crossystem, cgpt, futility, devkeys, /proc/device-tree hôte."
    ;;
  chromeos)
    info "Environnement : CHROMEOS (shell chronos)."
    echo "  INVISIBLE ici : sudo interdit dans crosh. Relancez depuis VT2 (Ctrl+Alt+Refresh)."
    ;;
  native-arm64)
    info "Environnement : LINUX ARM64 NATIF (ni Crostini ni ChromeOS)."
    echo "  Utile pour : construire le rootfs Kali (debootstrap natif sans qemu)."
    ;;
  native-x86)
    info "Environnement : LINUX x86_64 (machine de développement / bac à sable)."
    echo "  Utile pour : tests hors matériel. La construction du rootfs exigera qemu-user-static."
    ;;
  *)
    info "Environnement : INCONNU — audit limité, aucune supposition faite."
    ;;
esac

printf '{"environment":"%s","arch":"%s","kernel":"%s","dry_run":"%s"}\n' \
  "$env" "$(uname -m)" "$(uname -r)" "$KALI_DRY_RUN"
