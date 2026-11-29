#!/usr/bin/env bash
# =============================================================================
# verify.sh — statuts de validation et verrou du mode interne
#
# Sous-commandes :
#   audit                  état global PASS/PARTIAL/BLOCKED de toutes les phases
#   attest <condition>     enregistre une preuve humaine (usb-test, authorization…)
#   check-internal-gate    vérifie les 9 conditions et écrit/retire le verrou
#   lock-internal          re-verrouille immédiatement le mode interne
#
# Statuts : PASS / PARTIAL / BLOCKED — jamais de PASS par déduction.
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

cmd="${1:-audit}"; shift || true
case "$cmd" in
  audit)
    info "=== AUDIT GLOBAL kali-cm1406 ==="
    bash "$KALI_PROJ_ROOT/scripts/preflight.sh" || true
    bash "$KALI_PROJ_ROOT/scripts/check-bootchain.sh" || true
    bash "$KALI_PROJ_ROOT/scripts/check-kernel.sh" || true
    cat <<'EOF'

ÉTATS DU PROJET (rappel — voir docs/FEASIBILITY.md pour les preuves) :
  Phase 1 audit matériel      : PARTIAL (à compléter depuis VT2 sur l'appareil)
  Analyse dépôt de référence  : PASS  (docs/REPO-ANALYSIS.md)
  Chaîne de démarrage         : PARTIAL (Arch A PROBABLE — boot interne non démontré)
  Construction rootfs Kali    : PARTIAL (code prêt, à exécuter sur l'appareil)
  Test USB                    : BLOCKED (nécessite matériel + devkeys VT2)
  Migration interne           : BLOCKED (verrouillée tant que le test USB n'a pas réussi)
EOF
    ;;

  attest)
    cond="${1:-}"
    [[ -n "$cond" ]] || die "usage : verify.sh attest <usb-test|authorization|boot-internal-demonstrated>"
    file="$STATE_DIR/attest-$cond"
    case "$cond" in
      usb-test)
        confirm "$cond" "Attestez-vous que Kali a démarré depuis USB avec Wi-Fi, écran, clavier et touchpad fonctionnels ? Tapez « $cond »"
        ;;
      boot-internal-demonstrated)
        confirm "$cond" "Attestez-vous que le kernel devkeys a DÉMARRÉ depuis une partition kernel INTERNE (test tries=1) ? Tapez « $cond »"
        ;;
      authorization)
        confirm "$cond" "Attestez-vous être le propriétaire et autoriser la migration interne (données ChromeOS effacées) ? Tapez « $cond »"
        ;;
      *) die "condition d'attestation inconnue : $cond" ;;
    esac
    printf '{"condition":"%s","date":"%s"}\n' "$cond" "$(date -Is)" > "$file"
    ok "Attestation enregistrée : $file"
    ;;

  check-internal-gate)
    ok=1; declare -a lines=()
    chk() { # chk <nom> <test-cmd...>
      if "$@" >/dev/null 2>&1; then lines+=("PASS  $1"); else lines+=("BLOCKED $1"); ok=0; fi
    }
    # 1. Identité carte (attestation humaine après collecte VT2)
    if [[ -f "$STATE_DIR/attest-board" ]]; then
      chk "1. identité carte attestée (google,tarkin)" test -f "$STATE_DIR/attest-board"
    else
      lines+=("BLOCKED 1. identité carte — lancez d'abord verify.sh attest board après la collecte VT2"); ok=0
    fi
    # 2-3. Cartographie + verdict bootchain
    chk "2. cartographie partitions (check-bootchain exécuté)" bash -c 'ls "$KALI_PROJ_ROOT"/output/bootchain-verdict-*.txt >/dev/null 2>&1'
    chk "3. bootchain comprise (rapport présent)" bash -c 'grep -q "ARCH A" "$KALI_PROJ_ROOT"/output/bootchain-verdict-*.txt >/dev/null 2>&1'
    # 4. Boot interne démontré
    chk "4. boot interne démontré (attestation)" test -f "$STATE_DIR/attest-boot-internal-demonstrated"
    # 5. Test USB réussi
    chk "5. Kali testé sur USB (attestation)" test -f "$STATE_DIR/attest-usb-test"
    # 6. Sauvegardes vérifiées
    chk "6. sauvegardes kernel vérifiées (sha256)" bash -c 'cd "$KALI_PROJ_ROOT/build/backups" && ls *.sha256 >/dev/null 2>&1 && sha256sum -c *.sha256 >/dev/null 2>&1'
    # 7. USB récupération ChromeOS
    chk "7. USB récupération ChromeOS (attestation)" test -f "$STATE_DIR/attest-recovery-usb"
    # 8. Plan récupération
    chk "8. plan de récupération documenté" bash -c 'ls "$KALI_PROJ_ROOT"/output/recovery-plan-*.txt >/dev/null 2>&1'
    # 9. Autorisation explicite
    chk "9. autorisation humaine explicite" test -f "$STATE_DIR/attest-authorization"

    printf '%s\n' "${lines[@]}" | tee -a "$KALI_LOG"
    if (( ok )); then
      printf 'UNLOCKED %s\n' "$(date -Is)" > "$INTERNAL_GATE"
      ok "VERROU LEVÉ — le mode interne est autorisé (install-internal.sh reste en simulation jusqu'à --execute)."
    else
      rm -f "$INTERNAL_GATE"
      warn "VERROU CONSERVÉ : conditions manquantes ci-dessus (BLOCKED)."
      exit 2
    fi
    ;;

  lock-internal)
    rm -f "$INTERNAL_GATE"
    ok "Mode interne RE-VERROUILLÉ."
    ;;

  *) die "sous-commande inconnue : $cmd" ;;
esac
