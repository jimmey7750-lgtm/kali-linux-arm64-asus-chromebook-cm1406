#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/scripts/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

usage() {
  cat <<'EOF'
usage : uninstall.sh [--disable-boot] [--wipe-kali-part DEV] [--dry-run]

  --disable-boot         met à 0 la priorité de la partition KERN-KALI du disque
                         interne si elle existe, puis dev_boot_signed_only=1.
                         avec l'installation USB il n'y a rien à désactiver :
                         débranchez la clé.
  --wipe-kali-part DEV   efface le début d'une partition dont le label est
                         KERN-KALI, KALI-ROOT ou ROOT-KALI. toute autre
                         partition est refusée.
  --dry-run              affiche ce qui serait fait sans rien écrire.
les actions s'exécutent réellement après la confirmation typée.
EOF
}

DISABLE=0; WIPE=""; DRYRUN=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --disable-boot) DISABLE=1; shift ;;
    --wipe-kali-part) [[ $# -ge 2 ]] || die "--wipe-kali-part demande une partition"; WIPE="$2"; shift 2 ;;
    --dry-run) DRYRUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage; die "argument inconnu : $1" ;;
  esac
done
export KALI_DRY_RUN="$DRYRUN"

ask() {
  if [[ "$DRYRUN" == 1 ]]; then return 0; fi
  confirm "$@"
}

info "=== uninstall kali-cm1406 ==="
if [[ "$DISABLE" == 1 ]]; then
  require_tools cgpt crossystem rootdev || die "BLOCKED : cgpt, crossystem ou rootdev absents — exécutez depuis VT2."
  [[ "$DRYRUN" == 1 ]] || require_root
  disk="$(rootdev -s -d 2>/dev/null || true)"
  [[ -n "$disk" ]] || die "disque interne introuvable"
  info "Cartographie actuelle :"
  cgpt show "$disk" | grep -E 'kern|KERN|Label|Prio' || cgpt show "$disk"
  ask "RETOUR-CHROMEOS" "dev_boot_signed_only va passer à 1 et la partition KERN-KALI interne sera désactivée. Tapez la phrase"
  slot_rc=0
  slot="$(kali_kernel_slot "$disk")" || slot_rc=$?
  case "$slot_rc" in
    0) run "priorité du kernel Kali (partition $slot) à 0" cgpt add -i "$slot" -P 0 "$disk" ;;
    2) die "REFUS : la partition KERN-KALI trouvée est une partition ChromeOS standard (1 à 5)" ;;
    *) info "aucune partition KERN-KALI sur $disk : rien à désactiver" ;;
  esac
  run "vérification stricte" crossystem dev_boot_signed_only=1
  if [[ "$DRYRUN" == 1 ]]; then info "simulation terminée, rien n'a été écrit"; else ok "ChromeOS redevient le boot par défaut. Le boot USB Kali est désormais refusé."; fi
fi

if [[ -n "$WIPE" ]]; then
  assert_not_crostini_for_writes
  [[ "$DRYRUN" == 1 ]] || require_root
  [[ -b "$WIPE" ]] || die "partition inconnue : $WIPE"
  label="$(lsblk -dno PARTLABEL "$WIPE" 2>/dev/null || true)"
  case "$label" in
    KERN-KALI|KALI-ROOT|ROOT-KALI) ;;
    *) die "REFUS : $WIPE n'a pas de label Kali (label lu : ${label:-aucun})" ;;
  esac
  lsblk "$WIPE" || true
  ask "EFFACER-$WIPE" "La partition $WIPE (Kali uniquement) sera effacée. Tapez la phrase"
  run "effacement de la partition Kali" dd if=/dev/zero of="$WIPE" bs=1M count=64 status=progress
  if [[ "$DRYRUN" == 1 ]]; then info "simulation terminée, rien n'a été écrit"; else ok "Partition Kali effacée : $WIPE"; fi
fi

[[ "$DISABLE" == 1 || -n "$WIPE" ]] || info "Rien à faire : donnez --disable-boot et/ou --wipe-kali-part /dev/XXX (voir --help)."
