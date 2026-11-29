#!/usr/bin/env bash
# =============================================================================
# uninstall.sh — retour propre vers ChromeOS (aucune perte d'uptime utile)
#
# Actions possibles (toutes demandées explicitement) :
#   --disable-boot   priorité GPT du kernel Kali à 0 + dev_boot_signed_only=1
#   --wipe-kali-part DEV   efface les partitions Kali internes (confirmation typée)
#   --help
# Ne touche JAMAIS aux partitions kernel/root ChromeOS (p2–p5).
#
# Statut : PARTIAL — actions cgpt prévues pour VT2/USB-Kali, non exécutées ici.
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/scripts/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

DISABLE=0; WIPE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --disable-boot) DISABLE=1; shift ;;
    --wipe-kali-part) WIPE="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,16p' "$0" | sed 's/^# \{0,2\}//'; exit 0 ;;
    *) die "argument inconnu : $1" ;;
  esac
done

info "=== uninstall kali-cm1406 ==="
if [[ "$DISABLE" == 1 ]]; then
  if command -v cgpt >/dev/null 2>&1 && command -v crossystem >/dev/null 2>&1; then
    disk="$(rootdev -s -d 2>/dev/null || true)"
    [[ -n "$disk" ]] || die "disque interne introuvable (rootdev absent ?)"
    info "Cartographie actuelle :"; cgpt show "$disk" | grep -E 'kern|KERN|Label|Prio' || cgpt show "$disk"
    confirm "RETOUR-CHROMEOS" "La priorité du kernel Kali va passer à 0 et dev_boot_signed_only à 1. Tapez la phrase"
    slot="${KALI_SLOT:-2}"
    run "priorité kernel Kali à 0" cgpt add -i "$slot" -P 0 "$disk"
    run "vérification stricte"    crossystem dev_boot_signed_only=1
    ok "ChromeOS redevient le boot par défaut (partitions Kali conservées)."
  else
    die "BLOCKED : cgpt/crossystem absents — exécutez depuis VT2 (ChromeOS) ou Kali USB."
  fi
fi

if [[ -n "$WIPE" ]]; then
  assert_not_crostini_for_writes; require_root
  case "$WIPE" in *mmcblk0p1*|*mmcblk0p2*|*mmcblk0p3*|*mmcblk0p4*|*mmcblk0p5*|*mmcblk0p12*|*p1$) die "REFUS : $WIPE est une partition ChromeOS protégée." ;; esac
  [[ -b "$WIPE" ]] || die "partition inconnue : $WIPE"
  lsblk "$WIPE" || true
  confirm "EFFACER-$WIPE" "La partition $WIPE (Kali uniquement) sera effacée. Tapez la phrase"
  run "effacement de la partition Kali" dd if=/dev/zero of="$WIPE" bs=1M count=64 status=progress
  ok "Partition Kali effacée : $WIPE"
fi

[[ "$DISABLE" == 1 || -n "$WIPE" ]] || info "Rien à faire : donnez --disable-boot et/ou --wipe-kali-part /dev/mmcblk0pN (voir --help)."
info "Rappel : les données ChromeOS n'ont jamais été touchées par ce projet tant que la migration interne n'a pas été exécutée."
