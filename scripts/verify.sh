#!/usr/bin/env bash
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
    [[ -n "$cond" ]] || die "usage : verify.sh attest <board|usb-test|boot-internal-demonstrated|recovery-usb|authorization>"
    file="$STATE_DIR/attest-$cond"
    case "$cond" in
      board)
        confirm "$cond" "Attestez-vous que le device tree de cet appareil indique google,tarkin (lu depuis VT2) ? Tapez « $cond »"
        ;;
      recovery-usb)
        confirm "$cond" "Attestez-vous avoir créé et testé la clé de récupération ChromeOS ? Tapez « $cond »"
        ;;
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
    chk() {
      if "$@" >/dev/null 2>&1; then lines+=("PASS  $1"); else lines+=("BLOCKED $1"); ok=0; fi
    }
    if [[ -f "$STATE_DIR/attest-board" ]]; then
      chk "1. identité carte attestée (google,tarkin)" test -f "$STATE_DIR/attest-board"
    else
      lines+=("BLOCKED 1. identité carte — lancez d'abord verify.sh attest board après la collecte VT2"); ok=0
    fi
    chk "2. cartographie partitions (check-bootchain exécuté)" bash -c 'ls "$KALI_PROJ_ROOT"/output/bootchain-verdict-*.txt >/dev/null 2>&1'
    chk "3. bootchain comprise (rapport présent)" bash -c 'grep -q "ARCH A" "$KALI_PROJ_ROOT"/output/bootchain-verdict-*.txt >/dev/null 2>&1'
    chk "4. boot interne démontré (attestation)" test -f "$STATE_DIR/attest-boot-internal-demonstrated"
    chk "5. Kali testé sur USB (attestation)" test -f "$STATE_DIR/attest-usb-test"
    chk "6. sauvegardes kernel p2 et p4 vérifiées (sha256)" bash -c 'cd "$KALI_PROJ_ROOT/build/backups" && ls kern-slot-mmcblk0p2-*.sha256 kern-slot-mmcblk0p4-*.sha256 >/dev/null 2>&1 && sha256sum -c kern-slot-*.sha256 >/dev/null 2>&1'
    chk "7. USB récupération ChromeOS (attestation)" test -f "$STATE_DIR/attest-recovery-usb"
    chk "8. plan de récupération documenté" bash -c 'ls "$KALI_PROJ_ROOT"/output/recovery-plan-*.txt >/dev/null 2>&1'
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
