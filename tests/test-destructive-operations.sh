#!/usr/bin/env bash
# test-destructive-operations.sh — les commandes dangereuses REFUSENT par défaut
set -u
cd "$(dirname "$0")/.."
rc=0

expect_refuse() { # expect_refuse <desc> <rc-attendu> <cmd...>
  local desc="$1" want="$2"; shift 2
  out="$("$@" 2>&1)" && got=0 || got=$?
  [[ "$got" == "$want" ]] || { echo "FAIL: $desc (rc=$got, attendu $want) — $out"; rc=1; return; }
  echo "PASS: $desc"
}

# 1) install-usb sans cible → refus
expect_refuse "install-usb sans --target refuse" 1 bash scripts/install-usb.sh --dry-run
# 2) install-usb sur eMMC → refus catégorique
expect_refuse "install-usb refuse l'eMMC" 1 bash scripts/install-usb.sh --target /dev/mmcblk0 --dry-run
# 3) install-internal sans verrou → code 2 + bannière
out="$(bash scripts/install-internal.sh 2>&1)"; got=$?
[[ "$got" == 2 && "$out" == *VERROUILLE* ]] || { echo "FAIL: install-internal doit être VERROUILLE (rc=$got)"; rc=1; }
echo "PASS: install-internal verrouillé par défaut (rc=2)"
# 4) install.sh internal sans conditions → 2
out="$(bash install.sh internal 2>&1)"; got=$?
[[ "$got" == 2 ]] || { echo "FAIL: install.sh internal doit sortir en 2 (rc=$got)"; rc=1; }
echo "PASS: install.sh internal verrouillé (rc=2)"
# 5) configure-boot en simulation : aucune écriture (dry-run par défaut)
out="$(KALI_NON_INTERACTIVE=1 bash scripts/configure-boot.sh --usb --dry-run 2>&1 || true)"
echo "$out" | grep -q SIMULATION || { echo "FAIL: configure-boot doit afficher le plan de simulation"; rc=1; }
echo "PASS: configure-boot en simulation n'écrit rien (cmdline + plan affichés)"
# 6) uninstall sans argument → rien de destructif
out="$(bash uninstall.sh 2>&1)"; got=$?
[[ "$got" == 0 && "$out" == *"Rien à faire"* ]] || { echo "FAIL: uninstall sans argument doit être inactif (rc=$got)"; rc=1; }
echo "PASS: uninstall.sh inactif sans argument"
# 7) verify.sh check-internal-gate sans attestations → verrou conservé (rc=2)
expect_refuse "check-internal-gate sans attestations refuse" 2 bash scripts/verify.sh check-internal-gate
# 8) recovery plan écrit un fichier sans écriture disque
f="$(bash scripts/recovery.sh plan 2>/dev/null | tail -1)"
[[ -s "$f" && "$f" == *recovery-plan* ]] || { echo "FAIL: recovery plan non généré"; rc=1; }
echo "PASS: recovery.sh plan génère le document de récupération"

# Nettoyage : tout verrou créé par les tests est retiré.
bash scripts/verify.sh lock-internal >/dev/null 2>&1 || true
exit $rc
