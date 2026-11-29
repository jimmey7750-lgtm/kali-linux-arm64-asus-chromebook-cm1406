#!/usr/bin/env bash
set -u
cd "$(dirname "$0")/.."
rc=0
json="$(bash scripts/detect-environment.sh 2>/dev/null | tail -1)"
echo "$json" | grep -q '"environment"' || { echo "FAIL: JSON d'environnement absent"; rc=1; }
env="$(echo "$json" | sed -E 's/.*"environment":"([^"]+)".*/\1/')"
echo "environnement détecté : $env"
case "$env" in
  crostini|chromeos-vt2|chromeos|native-arm64|native-x86|unknown) echo "PASS: environnement reconnu par l'énumération" ;;
  *) echo "FAIL: environnement inattendu ($env)"; rc=1 ;;
esac
if bash scripts/identify-board.sh >/dev/null 2>&1; then
  echo "PASS: identify-board.sh exit 0 (rapport écrit, statuts honnêtes)"
else
  echo "FAIL: identify-board.sh a échoué"; rc=1
fi
exit $rc
