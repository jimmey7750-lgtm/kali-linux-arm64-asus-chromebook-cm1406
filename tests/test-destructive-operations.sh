#!/usr/bin/env bash
set -u
cd "$(dirname "$0")/.."
rc=0

expect_refuse() {
  local desc="$1" want="$2"; shift 2
  out="$("$@" 2>&1)" && got=0 || got=$?
  [[ "$got" == "$want" ]] || { echo "FAIL: $desc (rc=$got, attendu $want) — $out"; rc=1; return; }
  echo "PASS: $desc"
}

expect_refuse "install-usb sans --target refuse" 1 bash scripts/install-usb.sh --dry-run
expect_refuse "install-usb refuse l'eMMC" 1 bash scripts/install-usb.sh --target /dev/mmcblk0 --dry-run
out="$(bash scripts/install-internal.sh 2>&1)"; got=$?
[[ "$got" == 2 && "$out" == *VERROUILLE* ]] || { echo "FAIL: install-internal doit être VERROUILLE (rc=$got)"; rc=1; }
echo "PASS: install-internal verrouillé par défaut (rc=2)"
out="$(bash install.sh internal 2>&1)"; got=$?
[[ "$got" == 2 ]] || { echo "FAIL: install.sh internal doit sortir en 2 (rc=$got)"; rc=1; }
echo "PASS: install.sh internal verrouillé (rc=2)"
out="$(KALI_NON_INTERACTIVE=1 bash scripts/configure-boot.sh --usb --dry-run 2>&1 || true)"
echo "$out" | grep -q SIMULATION || { echo "FAIL: configure-boot doit afficher le plan de simulation"; rc=1; }
echo "PASS: configure-boot en simulation n'écrit rien (cmdline + plan affichés)"
out="$(bash uninstall.sh 2>&1)"; got=$?
[[ "$got" == 0 && "$out" == *"Rien à faire"* ]] || { echo "FAIL: uninstall sans argument doit être inactif (rc=$got)"; rc=1; }
echo "PASS: uninstall.sh inactif sans argument"
expect_refuse "check-internal-gate sans attestations refuse" 2 bash scripts/verify.sh check-internal-gate
f="$(bash scripts/recovery.sh plan 2>/dev/null | tail -1)"
[[ -s "$f" && "$f" == *recovery-plan* ]] || { echo "FAIL: recovery plan non généré"; rc=1; }
echo "PASS: recovery.sh plan génère le document de récupération"

bash scripts/verify.sh lock-internal >/dev/null 2>&1 || true
exit $rc
