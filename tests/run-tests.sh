#!/usr/bin/env bash
# run-tests.sh — lance tous les tests + vérification syntaxique (bash -n)
set -u
cd "$(dirname "$0")/.."
pass=0; fail=0
for f in scripts/*.sh install.sh uninstall.sh tests/test-*.sh; do
  if bash -n "$f" 2>/dev/null; then echo "SYNTAX OK   $f"; else echo "SYNTAX FAIL $f"; fail=$((fail+1)); fi
done
for t in tests/test-*.sh; do
  echo "----- $t -----"
  if bash "$t" >/tmp/kali-test-out 2>&1; then
    echo "PASS $t"; pass=$((pass+1))
    tail -3 /tmp/kali-test-out | sed 's/^/    /'
  else
    echo "FAIL $t"; fail=$((fail+1))
    tail -20 /tmp/kali-test-out | sed 's/^/    /'
  fi
done
echo "===== RÉSULTAT : $pass PASS / $fail FAIL ====="
exit $(( fail > 0 ? 1 : 0 ))
