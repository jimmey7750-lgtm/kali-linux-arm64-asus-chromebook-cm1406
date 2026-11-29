#!/usr/bin/env bash
# =============================================================================
# hardware-report.sh — rapport matériel complet en LECTURE SEULE
#
# Génère output/hardware-report-<date>/ avec : report.txt (identifiants
# masqués) + running.dts sanitisé si dtc présent. Listes de commandes VT2 pour
# les données masquées par Crostini — aucune valeur inventée.
#
# Statut : PASS en bac à sable / Crostini ; sections eMMC PARTIAL hors VT2.
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

env="$(detect_environment)"
out="$OUT_DIR/hardware-report-${KALI_TS}"
mkdir -p "$out"
report="$out/report.txt"

collect() { echo; echo "--- $1 ---"; shift; "$@" 2>/dev/null || echo "(non collectable ici : voir commande VT2 plus bas)"; }

{
echo "=== RAPPORT MATÉRIEL CM1406 — $(date -Is) ==="
echo "environnement : $env | arch : $(uname -m) | kernel : $(uname -r)"
echo "ATTENTION : lecture seule. Aucune valeur n'est inventée ; tout absent = NON VÉRIFIÉ."

collect "Device Tree" bash -c 'tr -d "\0" < /proc/device-tree/model; echo; tr "\0" " " < /proc/device-tree/compatible; echo'
collect "CPU" bash -c 'lscpu 2>/dev/null | sed -n "1,8p" || grep -E "model name|Hardware" /proc/cpuinfo'
collect "Mémoire" bash -c 'grep -E "MemTotal|MemAvailable" /proc/meminfo'
collect "OS" bash -c 'head -4 /etc/os-release'
collect "Storage (lsblk)" bash -c 'lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,PARTLABEL 2>/dev/null | head -40'
collect "Storage (blkid, masqué)" bash -c 'blkid 2>/dev/null' | mask_identifiers
collect "Montages racine" bash -c 'findmnt -n -o TARGET,SOURCE,FSTYPE,OPTIONS 2>/dev/null | head -8' | mask_identifiers
collect "cmdline kernel (masquée)" bash -c 'cat /proc/cmdline' | mask_identifiers
collect "GPU (dri)" bash -c 'ls -l /dev/dri /dev/mali0; ls /sys/class/drm | head -10'
collect "Réseau (NICs, masqué)" bash -c 'ip -o link show | awk "{print \$2, \$9}"' | mask_identifiers
collect "Audio" bash -c 'cat /proc/asound/cards'
collect "Entrées" bash -c 'grep -E "^(N|H):" /proc/bus/input/devices | head -20'
collect "Batterie" bash -c 'for p in /sys/class/power_supply/*; do echo "$p: $(cat "$p/type" 2>/dev/null)"; done'
collect "EC (cros-ec)" bash -c 'ls /sys/class/chromeos'
collect "Firmware Wi-Fi mt7925" bash -c 'ls /lib/firmware/mediatek/mt7925/ || echo "(absent hors ChromeOS — normal)"'

if [[ "$env" != chromeos-vt2 && "$env" != chromeos ]]; then
cat <<'EOF'

--- DONNÉES SEULEMENT ACCESSIBLES DEPUIS VT2 (Developer Mode) ---
Copiez et exécutez dans VT2 (Ctrl+Alt+Refresh, login chronos, puis « sudo bash ») :

  crossystem hwid mainfw_type devsw_boot dev_boot_external dev_boot_usb dev_boot_signed_only
  rootdev -s -d; rootdev -s
  cgpt show /dev/mmcblk0
  lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,PARTLABEL /dev/mmcblk0
  sudo futility vbutil_kernel --verify /dev/mmcblk0p4 2>&1 | head -20   # slot actif à confirmer via cgpt
  ls /usr/share/vboot/devkeys/
  lspci -nn | grep -i '14c3'
  lsusb | grep -iE '13d3|0e8d'
  cat /sys/class/dmi/id/* 2>/dev/null   # vide attendu sur ARM : pas de DMI

Renvoyez la sortie (hors identifiants) pour compléter docs/HARDWARE.md.
EOF
fi
} | tee "$report"

# Extraction du DT courant (sanitisée) si dtc est présent.
if command -v dtc >/dev/null 2>&1 && [[ -d /proc/device-tree ]]; then
  dtc -I fs -O dts /proc/device-tree 2>/dev/null \
    | sed -E '/hardware-id|hwid|serial-number|bootargs|kern_guid|mac-address/d' \
    > "$out/running.dts" || true
  info "DT extrait (sanitisé) : $out/running.dts"
fi

info "Rapport : $report"
echo "$report"
