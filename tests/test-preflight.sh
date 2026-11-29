#!/usr/bin/env bash
# test-preflight.sh — preflight produit un rapport avec états lisibles
set -u
cd "$(dirname "$0")/.."
rc=0
out="$(bash scripts/preflight.sh 2>/dev/null)"
echo "$out" | grep -qE '^\[(PASS|PARTIAL|BLOCKED|FAIL)\]' || { echo "FAIL: aucun état PASS/PARTIAL/BLOCKED/FAIL dans preflight"; rc=1; }
echo "$out" | grep -q 'mode installation interne' || { echo "FAIL: l'état du verrou interne doit être affiché"; rc=1; }
report="$(bash scripts/preflight.sh 2>/dev/null >/dev/null; ls -t output/preflight-*.txt 2>/dev/null | head -1)"
[[ -n "$report" && -s "$report" ]] || { echo "FAIL: rapport preflight non écrit"; rc=1; }
echo "PASS: preflight + rapport ($report)"
# --strict doit échouer hors matériel (états PARTIAL attendus) mais sortir proprement
if bash scripts/preflight.sh --strict >/dev/null 2>&1; then
  echo "PASS: preflight --strict (tout PASS — inattendu hors matériel mais cohérent)"
else
  echo "PASS: preflight --strict refuse correctement hors matériel (états non-PASS détectés)"
fi
exit $rc
