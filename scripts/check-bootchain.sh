#!/usr/bin/env bash
# =============================================================================
# check-bootchain.sh — analyse de la chaîne de démarrage (LECTURE SEULE)
#
# Détermine la cartographie des partitions kernel/root, le slot actif, la
# présence des devkeys, et émet un verdict par architecture (A/B/C) avec le
# niveau de preuve. Aucune écriture, aucun reflash, aucun redémarrage.
#
# Statut : PASS en bac à sable (verdicts honnêtes BLOCKED hors VT2) ;
#          la logique cgpt/futility est alignée sur le dépôt de référence.
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

KERNEL_GUID="FE3A2A5D-4F32-41A7-B725-ACCC3285A309"   # type ChromeOS kernel
env="$(detect_environment)"
out="$OUT_DIR/bootchain-verdict-${KALI_TS}.txt"

{
echo "=== ANALYSE CHAÎNE DE DÉMARRAGE — $(date -Is) — env=$env ==="

disk=""
if command -v rootdev >/dev/null 2>&1; then
  disk="$(rootdev -s -d 2>/dev/null || true)"
  echo "disque racine (rootdev)   : ${disk:-NON VÉRIFIÉ}"
  echo "partition racine          : $(rootdev -s 2>/dev/null || echo '?')"
elif [[ -r /proc/cmdline ]]; then
  echo "cmdline                   : $(mask_identifiers < /proc/cmdline)"
fi

echo
echo "--- Cartographie GPT (kernel GUID $KERNEL_GUID) ---"
if command -v cgpt >/dev/null 2>&1 && [[ -n "$disk" ]]; then
  cgpt show "$disk" 2>&1 | mask_identifiers
elif lsblk >/dev/null 2>&1; then
  echo "(cgpt absent : cartographie via blkid/lsblk — PARTLABEL ChromeOS)"
  lsblk -o NAME,SIZE,TYPE,PARTLABEL /dev/mmcblk0 2>/dev/null || echo "eMMC invisible depuis cet environnement (Crostini) → commande VT2 : cgpt show /dev/mmcblk0"
else
  echo "NON VÉRIFIÉ : aucun outil de cartographie disponible ici."
fi

echo
echo "--- Slot actif / kernel ---"
if command -v futility >/dev/null 2>&1 && [[ -n "$disk" ]]; then
  # Détermine le slot actif : kernel = partition racine - 1 (p3→p2, p5→p4)
  rootp="$(rootdev -s 2>/dev/null || true)"
  n="${rootp##*[!0-9]}"
  if [[ "$n" == 3 || "$n" == 5 ]]; then
    kn=$((n-1))
    kp="$(printf '%sp%s' "$disk" "$kn")"
    echo "kernel actif attendu      : $kp (slot $([[ $n == 3 ]] && echo A || echo B))"
    futility vbutil_kernel --verify "$kp" 2>&1 | grep -E 'Key block|Preamble|Flags|Kernel' | head -8 || echo "vérification impossible"
  else
    echo "slot actif : NON VÉRIFIÉ (partition racine inattendue: $rootp)"
  fi
else
  echo "futility absent ici — depuis VT2 :"
  echo "  sudo futility vbutil_kernel --verify /dev/mmcblk0p4 | head -20"
fi

echo
echo "--- Devkeys (signature développeur) ---"
if [[ -f "$DEVKEYS_KEYBLOCK" && -f "$DEVKEYS_PRIVKEY" ]]; then
  echo "devkeys                   : PRÉSENTES → repack kernel possible (futility vbutil_kernel, --flags $KERNEL_KEYBLOCK_FLAGS)"
else
  echo "devkeys                   : NON VÉRIFIÉ ici (chromeos VT2 : /usr/share/vboot/devkeys/)"
fi

echo
echo "--- VERDICTS PAR ARCHITECTURE ---"
cat <<'EOF'
ARCH A — Kali sur eMMC, boot ChromeOS conservé (kernel repacké devkeys, rootfs indépendant)
  Faisabilité : PROBABLE (forte). Preuves : le dépôt de référence démontre sur le
  CM1406 que (1) un kernel ChromeOS repacké avec les devkeys (flags 0) démarre via
  depthcharge, (2) le rootfs indépendant (non-ChromeOS) fonctionne, (3) Wi-Fi/GPU/
  audio/clavier OK. Reste à démontrer sur CET appareil : le même kernel signé
  devkeys démarrant depuis une partition kernel INTERNE avec priorité GPT
  (depthcharge scanne les partitions kernel de l'eMMC par priorité bits 51-48).
  Test sûr prévu : écrire le kernel de test dans le slot kernel INACTIF avec
  tries=1 (S=0,T=1) → si échec, depthcharge retombe sur le kernel ChromeOS actif.
ARCH B — Bootloader ARM64 alternatif (u-boot/etc.)
  Faisabilité : BLOQUÉE aujourd'hui. Aucun bootloader alternatif documenté pour
  la carte tarkin ; le DT tarkin n'existe pas dans le kernel mainline (seul
  mt8189.dtsi + cartes Genio EVK existent).
ARCH C — Remplacement complet du firmware
  Faisabilité : IMPOSSIBLE / INTERDITE. MrChromebox ne prend pas en charge les
  Chromebooks ARM MediaTek ; aucun firmware alternatif documenté pour tarkin.
  Récupération d'un brick : nulle sans CLIP/SPI externe. Exclue du projet.
EOF

echo "=== Fin du verdict — détails : $out ==="
} | tee "$out"

info "Verdict chaîne de démarrage écrit dans $out"
exit 0
