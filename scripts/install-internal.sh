#!/usr/bin/env bash
# =============================================================================
# install-internal.sh — installation sur l'eMMC interne (Mode 4) : VERROUILLÉ
#
# Sortie immédiate (code 2) tant que toutes les conditions de verify.sh ne
# sont pas satisfaites ET confirmées humainement. Ce script ne s'exécute que
# depuis un boot Kali USB réussi (jamais depuis Crostini, jamais depuis
# ChromeOS actif), avec les sauvegardes kernel vérifiées.
#
# Statut : verrouillé par conception — la migration interne est la Phase 5,
#          conditionnée à la démonstration du boot interne (Phase 4/verdicts).
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

LOCK_BANNER() {
cat <<'EOF'
==========================================================================
 MODE INSTALLATION INTERNE : VERROUILLE
==========================================================================
 Conditions à satisfaire (scripts/verify.sh) :
   1. Identité carte confirmée (google,tarkin / mt8189) sur CET appareil
   2. Cartographie partitions eMMC documentée (check-bootchain.sh)
   3. Chaîne de démarrage comprise (verdict Arch A en PROBABLE minimum)
   4. Boot interne kernel devkeys DÉMONTRÉ (test slot inactif, tries=1)
   5. Kali validé sur USB (boot, Wi-Fi, écran, clavier, touchpad)
   6. Sauvegardes kernel (p2 ET p4) + fichiers personnels, sha256 vérifiés
   7. USB de récupération ChromeOS créée et testée
   8. Procédure de récupération documentée (recovery.sh plan)
   9. Autorisation humaine explicite (verify.sh attest authorization)
 Exécution : verify.sh audit && verify.sh check-internal-gate
 Phrase de confirmation : $PHRASE_CONFIRMATION_INTERNE (voir config/device.conf)
==========================================================================
EOF
}

internal_is_unlocked || { LOCK_BANNER; exit 2; }
info "Verrou levé par verify.sh — toutes les conditions semblent satisfaites."

DRY="${KALI_DRY_RUN:-1}"; EXECUTE=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --execute) EXECUTE=1; DRY=0; shift ;;
    --dry-run) DRY=1; shift ;;
    -h|--help) grep '^#' "$0" | head -16; exit 0 ;;
    *) die "argument inconnu : $1" ;;
  esac
done

assert_not_crostini_for_writes
require_root

# Ne doit JAMAIS tourner sur le système ChromeOS actif ni sur Crostini :
if command -v rootdev >/dev/null 2>&1 && rootdev -s 2>/dev/null | grep -q mmcblk0p[35]; then
  die "REFUS : vous êtes sur le système ChromeOS actif. La migration doit être lancée depuis Kali booté sur USB."
fi
if [[ ! -f /.kali-cm1406-usb-boot ]]; then
  die "REFUS : environnement non reconnu comme un boot Kali USB validé (marqueur /.kali-cm1406-usb-boot absent). Utilisez install-usb.sh d'abord."
fi

confirm "$PHRASE_CONFIRMATION_INTERNE" "OPÉRATION IRRÉVERSIBLE POTENTIELLE. Tapez la phrase de confirmation"

if [[ "$EXECUTE" != 1 ]]; then
  warn "[SIMULATION] Plan de migration interne (aucune écriture) :"
  cat <<'PLAN'
 1. Vérifier sauvegardes p2/p4 (build/backups/*.sha256) et l'USB de récupération.
 2. Boot USB Kali requis. Éteindre l'échange d'État ChromeOS (stateful démonté).
 3. Réduire STATE (p1) : e2fsck -f puis resize2fs -M (hors ligne), cgpt re-add STATE
    sur taille réduite (racourci cible : STATE - $KALI_ROOTFS_GB Go - 64 Mo).
 4. Créer dans l'espace libéré : KERN-KALI (131072 secteurs, type kernel,
    -S 1 -T 0 -P 1 au départ) et ROOT-KALI ($KALI_ROOTFS_GB Go, type data).
 5. mkfs.ext4 ROOT-KALI + copie du rootfs USB + fstab PARTUUID interne.
 6. Écrire kali.kpart (repacké avec root=PARTUUID interne) dans KERN-KALI ;
    relecture + vérification futility obligatoires.
 7. cgpt : mettre la priorité du kernel ChromeOS actif à 10, KERN-KALI à 15,
    tries=1, successful=0 pour le premier boot (retour auto en cas d'échec).
 8. Redémarrer. Si Kali ne démarre pas : depthcharge retombe sur ChromeOS.
 9. Après premier boot réussi : cgpt add -i <slot> -S 1 -T 0 -P 15 (bless).
PLAN
  warn "[SIMULATION] Exécution réelle : relancez avec --execute (chacune des 9 étapes demandera confirmation)."
  exit 0
fi

die "Étape d'exécution réelle désactivée : elle n'est implémentée qu'après démonstration réussie du boot interne (étape 4 de la checklist). Consultez docs/BOOT.md — section « Protocole de démonstration du boot interne »."
