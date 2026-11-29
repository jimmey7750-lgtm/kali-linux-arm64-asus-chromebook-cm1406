#!/usr/bin/env bash
# =============================================================================
# check-kernel.sh — compatibilité kernel/pilotes avec Kali (LECTURE SEULE)
#
# Interroge le kernel en cours, sa configuration (si /proc/config.gz), les
# modules, le DT et les firmware. Verdicts honnêtes : rien n'est supposé.
#
# Statut : PASS en bac à sable / Crostini ; sections ChromeOS natives PARTIAL
#          hors VT2.
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

out="$OUT_DIR/kernel-report-${KALI_TS}.txt"
kver="$(uname -r)"

{
echo "=== COMPATIBILITÉ KERNEL — $(date -Is) ==="
echo "kernel en cours : $kver"

# 1) Configuration kernel
cfg=""
if [[ -r /proc/config.gz ]]; then
  cfg="$(mktemp)"; zcat /proc/config.gz > "$cfg"
  echo "config            : /proc/config.gz lue"
elif [[ -r "/lib/modules/$kver/build/.config" ]]; then
  cfg="/lib/modules/$kver/build/.config"
  echo "config            : trouvée dans /lib/modules"
else
  echo "config            : NON VÉRIFIÉ (ni /proc/config.gz ni .config)"
fi

check_cfg() {
  local sym="$1" what="$2"
  if [[ -n "$cfg" ]] && grep -qE "^${sym}=[ym]" "$cfg"; then
    local v; v="$(grep -E "^${sym}=" "$cfg" | head -1 | cut -d= -f2)"
    ok "CONFIG_$sym=$v — $what : présent"
  elif [[ -n "$cfg" ]]; then
    warn "CONFIG_$sym absent — $what : à vérifier sur le kernel réel (module externe ?)"
  else
    echo "  CONFIG_$sym : NON VÉRIFIÉ (pas de config accessible)"
  fi
}
check_cfg DRM_MEDIATEK      "DRM MediaTek (affichage)"
check_cfg DRM_PANFROST      "Panfrost (GPU Mali — mainline ; absent si KBase)"
check_cfg MT7925E           "Wi-Fi MT7925 PCIe (mt76)"
check_cfg HID_MULTITOUCH    "pavé tactile (rebind requis d'après le dépôt de référence)"
check_cfg I2C_HID           "I2C-HID (pavé tactile Elan 04F3:31C6)"
check_cfg SND_SOC_MT8189    "son MT8189 (si symbolisé ainsi)"
check_cfg EXT4_FS           "rootfs ext4"
[[ -n "$cfg" ]] && rm -f "$cfg"

# 2) Pilote Mali côté kernel : KBase (ChromeOS) vs Panfrost (mainline)
if [[ -e /dev/mali0 ]]; then
  ok "Mali : /dev/mali0 présent → pilote KBase (libmali ChromeOS compatible, GPU prouvé par le dépôt de référence)"
elif [[ -d /sys/class/misc/mali0 || -d /sys/kernel/debug/mali ]]; then
  ok "Mali : traces KBase trouvées dans /sys"
else
  echo "Mali : /dev/mali0 absent ici (Crostini expose virtio-gpu ; sur l'appareil : PROBABLE KBase r54p1)"
fi

# 3) Modules pour le kernel courant
if [[ -d "/lib/modules/$kver" ]]; then
  echo "modules           : /lib/modules/$kver présent ($(find "/lib/modules/$kver" -name '*.ko*' 2>/dev/null | wc -l) modules)"
  for m in mt7925e hid_multitouch i2c_hid_acpi i2c_hid_of snd_soc_mt8189 panfrost; do
    find "/lib/modules/$kver" -name "${m}.ko*" 2>/dev/null | head -1 | grep -q . && ok "module $m présent" || echo "module $m : NON VÉRIFIÉ ici"
  done
else
  echo "modules           : NON VÉRIFIÉ (pas de /lib/modules/$kver dans cet environnement)"
fi

# 4) Firmware Wi-Fi/BT (obligatoire pour MT7925)
if [[ -d /lib/firmware/mediatek/mt7925 ]]; then
  ok "firmware mt7925 présent : $(ls /lib/firmware/mediatek/mt7925/ 2>/dev/null | tr '\n' ' ')"
else
  echo "firmware mt7925   : NON VÉRIFIÉ ici — sur ChromeOS VT2 : ls /lib/firmware/mediatek/mt7925/"
  echo "  (l'installateur sait le télécharger depuis linux-firmware si absent)"
fi

# 5) DT compatible
if [[ -r /proc/device-tree/compatible ]]; then
  comp="$(tr '\0' ' ' < /proc/device-tree/compatible)"
  echo "DT compatible     : $comp"
  [[ "$comp" == *google,tarkin* ]] && ok "DT tarkin confirmé sur CET appareil" || true
fi

echo "=== Fin rapport kernel ==="
} | tee "$out"
info "Rapport kernel : $out"
exit 0
