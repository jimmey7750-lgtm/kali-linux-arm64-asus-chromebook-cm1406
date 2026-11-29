#!/usr/bin/env bash
# test-config.sh — la configuration centrale est complète et cohérente
set -u
cd "$(dirname "$0")/.."
rc=0
( set -e; source config/device.conf ) || { echo "FAIL: config/device.conf non parsable"; exit 1; }
for v in EXPECTED_DT_COMPATIBLE EXPECTED_SOC EXPECTED_GPU TARGET_ARCH KALI_MIRROR \
         KALI_SUITE KALI_ROOTFS_GB KALI_USER KALI_HOSTNAME KALI_LOCALE KALI_KEYBOARD \
         DEVKEYS_KEYBLOCK KERNEL_KEYBLOCK_FLAGS PHRASE_CONFIRMATION_INTERNE; do
  ( set -e; source config/device.conf; [[ -n "${!v:-}" ]] ) || { echo "FAIL: variable absente/vide : $v"; rc=1; }
done
( set -e; source config/device.conf; [[ "$TARGET_ARCH" == "arm64" ]] ) || { echo "FAIL: TARGET_ARCH doit être arm64 (jamais x86_64)"; rc=1; }
( set -e; source config/device.conf; [[ "$KERNEL_KEYBLOCK_FLAGS" == "0" ]] ) || { echo "FAIL: flags keyblock doivent être 0 (leçon du dépôt de référence)"; rc=1; }
( set -e; source config/device.conf; [[ "$KALI_MIRROR" == http://http.kali.org/kali ]] ) || { echo "FAIL: miroir Kali officiel requis"; rc=1; }
echo "PASS: config/device.conf complet et cohérent"
exit $rc
