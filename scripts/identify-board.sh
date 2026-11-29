#!/usr/bin/env bash
# =============================================================================
# identify-board.sh — identité matérielle réelle du CM1406 (LECTURE SEULE)
#
# Collecte ce qui est accessible depuis l'environnement courant et liste
# explicitement ce qui est masqué, avec la commande à exécuter ailleurs.
# Aucune valeur n'est déduite sans preuve : ce qui est absent = NON VÉRIFIÉ.
#
# Statut : PASS (exécuté en bac à sable et conçu pour Crostini/VT2)
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

env="$(detect_environment)"
report="$OUT_DIR/board-identity-${KALI_TS}.txt"
{
echo "=== IDENTITÉ MATÉRIELLE — $(date -Is) — env=$env ==="

# 1) Device Tree (visible dans Crostini, mais c'est le DT de la VM crosvm !)
if [[ -r /proc/device-tree/model ]]; then
  dt_model="$(tr -d '\0' < /proc/device-tree/model)"
  dt_compat="$(tr '\0' ' ' < /proc/device-tree/compatible 2>/dev/null || true)"
  echo "DT model      : ${dt_model:-<vide>}"
  echo "DT compatible : ${dt_compat:-<vide>}"
  if [[ "$env" == "crostini" ]]; then
    echo "  NOTE : dans Crostini ce DT décrit la VM crosvm, PAS la carte mère."
  else
    if [[ "$dt_compat" == *google,tarkin* ]]; then
      ok "Carte : google,tarkin — correspond à l'attente du projet. [CONFIRMÉ sur CET appareil]"
    elif [[ "$dt_compat" == *mediatek,mt8189* ]]; then
      ok "SoC : mediatek,mt8189 — correspond à l'attente. [CONFIRMÉ]"
    else
      warn "DT incompatible avec google,tarkin / mt8189 — STOP avant toute étape suivante."
    fi
  fi
else
  echo "DT model      : NON VÉRIFIÉ (/proc/device-tree absent — VM sans DT ou environnement masqué)"
fi

# 2) CPU / kernel
echo "uname -m      : $(uname -m)"
echo "uname -r      : $(uname -r)"
echo "CPU           : $(grep -m1 -oE 'ARMv[0-9]+|Cortex-[A0-9]+' /proc/cpuinfo 2>/dev/null || echo 'NON VÉRIFIÉ depuis cet environnement')"
echo "Cœurs         : $(nproc 2>/dev/null || echo '?')"

# 3) crossystem : uniquement sur l'hôte ChromeOS
if command -v crossystem >/dev/null 2>&1 && crossystem mainfw_type >/dev/null 2>&1; then
  echo "HWID          : $(crossystem hwid 2>/dev/null || echo 'NON VÉRIFIÉ')"
  echo "mainfw_type   : $(crossystem mainfw_type 2>/dev/null || echo '?')"
  echo "devsw_boot    : $(crossystem devsw_boot 2>/dev/null || echo '?')   (1 = Developer Mode)"
  echo "dev_boot_ext  : $(crossystem dev_boot_external 2>/dev/null || echo 'inconnu du firmware')"
  echo "dev_boot_usb  : $(crossystem dev_boot_usb 2>/dev/null || echo 'inconnu du firmware')"
  echo "signed_only   : $(crossystem dev_boot_signed_only 2>/dev/null || echo '?')"
else
  echo "crossystem    : ABSENT ici — à exécuter depuis VT2 en Developer Mode :"
  echo "    crossystem hwid mainfw_type devsw_boot dev_boot_external dev_boot_usb dev_boot_signed_only"
fi

# 4) Stockage : masqué dans Crostini
if lsblk -e 7 >/dev/null 2>&1 && lsblk -o NAME,TYPE | grep -q mmcblk; then
  echo "eMMC          : $(lsblk -dno SIZE /dev/mmcblk0 2>/dev/null || echo '?')"
  echo "  Cartographie détaillée : voir scripts/hardware-report.sh (PARTLABEL KERN-A/ROOT-A/...)"
else
  echo "eMMC          : NON VÉRIFIÉ ici (masqué par Crostini) — commande VT2 :"
  echo "    lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,PARTLABEL /dev/mmcblk0"
fi

# 5) GPU / Wi-Fi / audio / entrées — signaux faibles selon environnement
if [[ -d /dev/dri ]]; then
  echo "DRM devices   : $(ls /dev/dri 2>/dev/null | tr '\n' ' ')"
  if [[ -e /dev/mali0 ]]; then
    ok "Périphérique /dev/mali0 : pilote kernel KBase Mali présent. [CONFIRMÉ sur ce type d'appareil]"
  fi
else
  echo "DRM devices   : NON VÉRIFIÉ ici ($([ "$env" == crostini ] && echo 'la VM crosvm expose virtio-gpu, pas le Mali' || echo 'pas de /dev/dri'))"
fi
if command -v lspci >/dev/null 2>&1 && lspci -n 2>/dev/null | grep -q '14c3:7925'; then
  ok "Wi-Fi PCIe 14c3:7925 (MT7925) détecté. [CONFIRMÉ sur CET appareil]"
fi
if [[ -r /proc/asound/cards ]]; then
  echo "ALSA cards    : $(grep -E '^[[:space:]]*[0-9]' /proc/asound/cards 2>/dev/null | head -2 | tr '\n' ' ' || echo '?')"
fi

echo "=== Rapport complet : $report ==="
} | tee "$report"

info "Éléments NON VÉRIFIÉS collectés : voir $report et docs/HARDWARE.md pour la liste à compléter depuis VT2."
exit 0
