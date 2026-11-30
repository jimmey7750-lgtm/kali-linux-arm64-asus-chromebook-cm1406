#!/usr/bin/env bash
# tests/run.sh — run all checks: bash -n, shellcheck (if present), shfmt (if present),
# bats (if present). Unit tests use mocks only; nothing touches real disks.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

FAIL=0

echo "== bash -n (syntax) =="
while IFS= read -r f; do
  if ! bash -n "$f"; then echo "SYNTAX FAIL: $f"; FAIL=1; fi
done < <(find . -name '*.sh' -not -path './.git/*')
(( FAIL )) || echo "OK"

echo "== shellcheck =="
if command -v shellcheck >/dev/null 2>&1; then
  if shellcheck -x -S warning \
      install.sh uninstall.sh install/*.sh scripts/*.sh scripts/lib/*.sh \
      rootfs/usr/local/bin/* rootfs/usr/local/libexec/tarkin/* \
      hardware/*/*.sh desktop/*/install.sh tests/run.sh 2> /tmp/kt-shellcheck.log; then
    echo "OK"
  else
    echo "SHELLCHECK ISSUES:"; tail -n 40 /tmp/kt-shellcheck.log; FAIL=1
  fi
else
  echo "(shellcheck not installed — skipped)"
fi

echo "== shfmt =="
if command -v shfmt >/dev/null 2>&1; then
  if shfmt -d -i 2 -ci install.sh uninstall.sh install/*.sh scripts/*.sh scripts/lib/*.sh; then
    echo "OK"
  else
    echo "(shfmt formatting differences above — non-fatal)"
  fi
else
  echo "(shfmt not installed — skipped)"
fi

echo "== bats =="
if command -v bats >/dev/null 2>&1; then
  if bats tests/preflight tests/boot tests/storage tests/rootfs tests/hardware; then
    echo "BATS OK"
  else
    FAIL=1
  fi
else
  echo "(bats not installed — skipped: apt install bats)"
fi

echo
if (( FAIL )); then echo "TESTS FAILED"; exit 1; fi
echo "ALL TESTS PASSED"
