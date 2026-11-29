#!/usr/bin/env bash
# =============================================================================
# recovery.sh — sauvegardes et récupération
#
# Sous-commandes :
#   backup-slot <dev>   sauvegarde d'une partition kernel (dd) + sha256
#   plan                génère le plan de récupération complet (fichier)
#   restore-flags DEV   restaure les priorités GPT du kernel ChromeOS actif
#   harden              remet dev_boot_signed_only=1 (revient à l'état stock)
# Aucun effacement de données. Aucune écriture hors backups/ sans confirmation.
#
# Statut : PASS (plan + sauvegardes) — actions cgpt en PARTIAL hors VT2.
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

cmd="${1:-plan}"; shift || true
case "$cmd" in
  backup-slot)
    dev="${1:-}"; [[ -b "$dev" ]] || die "usage : recovery.sh backup-slot /dev/mmcblk0p2"
    assert_not_crostini_for_writes; require_root
    out="$BACKUP_DIR/kern-slot-$(basename "$dev")-$(date +%F-%H%M%S).img"
    info "Sauvegarde de $dev → $out"
    dd if="$dev" of="$out" bs=1M status=none
    sha256sum "$out" > "$out.sha256"
    sha256sum -c "$out.sha256" >/dev/null && ok "Sauvegarde vérifiée (sha256 OK) : $out" || die "sauvegarde non vérifiable"
    [[ -s "$out" ]] || die "sauvegarde vide — NE RIEN ÉCRIRE sur la partition tant que ce n'est pas réglé"
    ;;

  plan)
    out="$OUT_DIR/recovery-plan-${KALI_TS}.txt"
    cat > "$out" <<'EOF'
=== PLAN DE RÉCUPÉRATION CM1406 (kali-cm1406) ===

NIVEAU 1 — retour à ChromeOS (sans perte, ~1 minute)
  Boot : sans USB, ou Ctrl+D à l'écran dev-mode, ou baisser la priorité du
  kernel Kali : cgpt add -i <num_slot_kali> -P 1 <DISQUE>  (kernel ChromeOS
  actif garde une priorité supérieure et redevient le boot par défaut).
  crossystem dev_boot_signed_only=1 remet la vérification stricte.

NIVEAU 2 — kernel Kali qui ne démarre pas
  depthcharge épuise tries (S=0,T=1) puis retombe sur le kernel ChromeOS.
  Depuis ChromeOS VT2 : cgpt show /dev/mmcblk0 → vérifier priorités ; restaure :
  cgpt add -i <slot_kali> -P 0  (désactive le boot Kali)
  La sauvegarde dd du slot d'origine (build/backups/*.img) permet un
  rétablissement byte-for-byte : dd if=<backup> of=<slot>.

NIVEAU 3 — rootfs interne cassé mais boot OK
  Démarrer ChromeOS, monter la partition Kali en lecture seule, réparer ;
  ou re-flash du rootfs depuis USB (install-usb.sh) puis rewrite du kernel.

NIVEAU 4 — ChromeOS lui-même cassé
  USB de récupération ChromeOS officielle (créée sur un autre ordinateur via
  l'extension « Chromebook Recovery Utility » ou chrome://imageburner, avec le
  modèle CM1406). La récupération ré-IMAGE TOUT le disque (Kali et ChromeOS
  perdus — sauvegarder d'abord !), mais l'appareil revient à l'état usine.
  Cette voie fonctionne tant que le FIRMWARE n'est jamais modifié — ce que le
  projet interdit absolument (MrChromebox : non supporté sur ARM MediaTek).

RÈGLES AVANT TOUTE ÉCRITURE INTERNE
  1. Sauvegarde dd + sha256 de CHAQUE partition kernel (p2 et p4).
  2. Sauvegarde des fichiers personnels ChromeOS (sync/Drive/local).
  3. USB de récupération ChromeOS créée et testée avant la 1re écriture.
  4. Test Kali réussi depuis USB (boot + Wi-Fi + écran + clavier).
  5. Journal horodaté de chaque opération dans logs/.
EOF
    ok "Plan de récupération écrit : $out"
    echo "$out"
    ;;

  restore-flags)
    dev="${1:-}"; [[ -b "$dev" ]] || die "usage : recovery.sh restore-flags /dev/mmcblk0"
    assert_not_crostini_for_writes; require_root; require_tools cgpt crossystem
    confirm "RESTORER-FLAGS-$dev" "Les priorités GPT de $dev vont être modifiées. Tapez la phrase pour confirmer"
    run "priorité slot Kali à 0" cgpt add -i "${KALI_SLOT:-2}" -P 0 "$dev"
    run "crossystem dev_boot_signed_only=1" crossystem dev_boot_signed_only=1
    ok "Flags restaurés — ChromeOS redevient le système par défaut."
    ;;

  harden)
    assert_not_crostini_for_writes; require_root; require_tools crossystem
    run "remise de la vérification stricte" crossystem dev_boot_signed_only=1
    ok "dev_boot_signed_only=1 : l'appareil ne boote plus que des kernels officiels."
    ;;

  *) die "sous-commande inconnue : $cmd (voir le header du script)" ;;
esac
