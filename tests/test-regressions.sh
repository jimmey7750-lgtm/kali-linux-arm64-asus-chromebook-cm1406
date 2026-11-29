#!/usr/bin/env bash
set -u
cd "$(dirname "$0")/.."
rc=0
fail() { echo "FAIL: $1"; rc=1; }

if grep -n 'KALI_DRY_RUN=0' install.sh | grep -q 'install-usb'; then
  fail "install.sh force l'exécution réelle de install-usb.sh"
else
  echo "PASS: install.sh usb reste en simulation sans --execute"
fi

for f in README.md docs/INSTALL.md; do
  if grep -q -- '-C build --strip-components=1' "$f"; then
    fail "$f extrait le rootfs au mauvais endroit"
  fi
done
tmp="$(mktemp -d)"
mkdir -p "$tmp/src/rootfs/etc" "$tmp/src/rootfs/usr/bin" "$tmp/proj/build/rootfs"
touch "$tmp/src/rootfs/etc/os-release"
tar -cf "$tmp/rootfs.tar" -C "$tmp/src" rootfs
tar -xf "$tmp/rootfs.tar" -C "$tmp/proj/build/rootfs" --strip-components=1
[[ -e "$tmp/proj/build/rootfs/etc/os-release" ]] || fail "extraction tar du rootfs"
rm -rf "$tmp"
echo "PASS: extraction du rootfs documentée"

for cond in board recovery-usb; do
  if echo "$cond" | bash scripts/verify.sh attest "$cond" >/dev/null 2>&1 && [[ -f ".state/attest-$cond" ]]; then
    echo "PASS: verify.sh attest $cond"
  else
    fail "verify.sh attest $cond refusé"
  fi
  rm -f ".state/attest-$cond"
done

stub="$(mktemp -d)"
printf '#!/bin/sh\necho "${CGPT_STUB_OUT:-}"\n' > "$stub/cgpt"
chmod +x "$stub/cgpt"
r="$(PATH="$stub:$PATH" CGPT_STUB_OUT=/dev/mmcblk0p2 bash -c 'source scripts/lib.sh; kali_kernel_slot /dev/mmcblk0 >/dev/null; echo $?' 2>/dev/null)"
[[ "$r" == 2 ]] && echo "PASS: la partition ChromeOS p2 est refusée comme slot Kali" || fail "p2 accepté comme slot Kali (rc=$r)"
r="$(PATH="$stub:$PATH" CGPT_STUB_OUT=/dev/mmcblk0p13 bash -c 'source scripts/lib.sh; kali_kernel_slot /dev/mmcblk0' 2>/dev/null)"
[[ "$r" == 13 ]] && echo "PASS: la partition 13 est acceptée comme slot Kali" || fail "p13 refusé (sortie=$r)"
r="$(PATH="$stub:$PATH" CGPT_STUB_OUT= bash -c 'source scripts/lib.sh; kali_kernel_slot /dev/mmcblk0 >/dev/null; echo $?' 2>/dev/null)"
[[ "$r" == 1 ]] && echo "PASS: aucun slot Kali trouvé" || fail "slot fantôme (rc=$r)"
rm -rf "$stub"

exit $rc
