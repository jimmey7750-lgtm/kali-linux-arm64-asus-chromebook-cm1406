#!/usr/bin/env bash
# =============================================================================
# install-usb.sh — installation Kali sur un support USB EXTERNE (Mode 3)
#
# CE MODE N'EST JAMAIS UN REMPLACEMENT DE CHROMEOS SUR eMMC : ChromeOS reste
# maître du disque interne. Le support USB est EFFACÉ (confirmation typée).
#
# Sécurité : refuse tout /dev/mmcblk*, tout disque contenant ChromeOS, tout
# disque non-USB sur une machine ChromeOS. Simulation par défaut (--execute
# pour exécuter réellement, après confirmation typée).
#
# Statut : PARTIAL — pipeline complet écrit ; à exécuter sur l'appareil (Phase 4).
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

DRY="${KALI_DRY_RUN:-1}"
TARGET=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) TARGET="$2"; shift 2 ;;
    --execute) DRY=0; shift ;;
    --dry-run) DRY=1; shift ;;
    -h|--help) grep '^#' "$0" | head -18; exit 0 ;;
    *) die "argument inconnu : $1" ;;
  esac
done
export KALI_DRY_RUN="$DRY"

info "=== install-usb — mode $([[ $DRY == 1 ]] && echo SIMULATION || echo EXÉCUTION) ==="
env="$(detect_environment)"
assert_not_crostini_for_writes

[[ -n "$TARGET" ]] || die "usage : install-usb.sh --target /dev/sdX [--execute] (jamais d'eMMC)"
[[ -b "$TARGET" ]] || die "$TARGET n'est pas un périphérique bloc"

# --- Gardes-fous cible ---------------------------------------------------------
name="$(basename "$TARGET")"
case "$name" in
  *mmcblk*|*mtd*|*nand*|*nvme*) die "REFUS : $TARGET n'est pas un disque USB (stockage interne/non amovible)." ;;
esac
if command -v rootdev >/dev/null 2>&1; then
  [[ "$TARGET" != "$(rootdev -s -d 2>/dev/null || true)" ]] || die "REFUS : $TARGET est le disque système ChromeOS actif."
fi
if [[ -d "/sys/class/block/$name" ]] && [[ "$(readlink -f "/sys/class/block/$name")" != *"/usb"* ]] && [[ "$env" == chromeos* ]]; then
  die "REFUS : sur ChromeOS, seule une cible branchée en USB est acceptée."
fi
if command -v lsblk >/dev/null 2>&1 && [[ "$(lsblk -dno RM "$TARGET" 2>/dev/null || echo 0)" == "1" ]]; then
  ok "cible amovible confirmée : $TARGET"
fi

if [[ "$DRY" == 0 ]]; then
  require_root
  lsblk -o NAME,SIZE,MODEL,FSTYPE,LABEL "$TARGET" || true
  confirm "$TARGET" "TOUT LE CONTENU DE $TARGET SERA EFFACÉ. Tapez le nom exact du périphérique pour confirmer"
fi

# --- Composants requis ---------------------------------------------------------
kpart="$KALI_PROJ_ROOT/build/kali.kpart"
[[ -f "$kpart" ]] || die "BLOCKED : build/kali.kpart absent — lancez configure-boot.sh --usb d'abord (depuis VT2)."
rootfs="$KALI_PROJ_ROOT/build/rootfs"
if [[ ! -d "$rootfs" ]]; then
  die "BLOCKED : build/rootfs absent — lancez build-kali-rootfs.sh puis configure-kali.sh."
fi

info "Plan d'écriture sur $TARGET :"
info "  1) GPT neuve : p1 kernel (131072 secteurs, type ChromeOS kernel), p2 rootfs Kali (reste)"
info "  2) mkfs.ext4 p2 + copie du rootfs (build/rootfs) + fstab PARTUUID"
info "  3) écriture kali.kpart en p1 + relecture + vérification futility"
info "  4) cgpt add -i 1 -S 1 -T 1 -P 15"

if [[ "$DRY" == 1 ]]; then
  warn "[SIMULATION] rien n'a été écrit. Relancez avec --execute après relecture du plan."
  exit 0
fi

# --- Exécution -----------------------------------------------------------------
if command -v cgpt >/dev/null 2>&1; then
  run "cgpt create"            cgpt create "$TARGET"
  run "cgpt boot -p"           cgpt boot -p "$TARGET"
  run "cgpt add kernel p1"     cgpt add -i 1 -t kernel -b 8192 -s 131072 -l KERN-KALI -S 1 -T 1 -P 15 "$TARGET"
  total="$(( $(blockdev --getsize64 "$TARGET") / 512 ))"
  run "cgpt add rootfs p2"     cgpt add -i 2 -t data -b 139264 -s "$(( total - 139264 - 2048 ))" -l KALI-ROOT "$TARGET"
  run "partprobe"              partprobe "$TARGET"
else
  require_tools sgdisk
  run "sgdisk GPT kernel"      sgdisk --new=1:8192:139263 --typecode=1:FE3A2A5D-4F32-41A7-B725-ACCC3285A309 "$TARGET"
  run "sgdisk GPT rootfs"      sgdisk --new=2:139264:0 --typecode=2:0700 --change-name=2:KALI-ROOT "$TARGET"
  run "partprobe"              partprobe "$TARGET"
fi

p1="$TARGET"1; [[ -b "$p1" ]] || p1="${TARGET}p1"
p2="$TARGET"2; [[ -b "$p2" ]] || p2="${TARGET}p2"
[[ -b "$p1" && -b "$p2" ]] || die "partitions cibles absentes après partitionnement"

run "mkfs.ext4 rootfs"        mkfs.ext4 -F -L KALI-ROOT "$p2"
mnt="$(mktemp -d /mnt/kali-usb.XXXXXX)"
mount "$p2" "$mnt"
info "Copie du rootfs ($rootfs) → $mnt (5–20 min selon le support)…"
cp -a "$rootfs/." "$mnt/" || { umount "$mnt"; die "copie rootfs échouée"; }
uuid="$(blkid -s PARTUUID -o value "$p2")"
echo "PARTUUID=$uuid / ext4 noatime,errors=remount-ro 0 1" > "$mnt/etc/fstab"
echo "$KALI_HOSTNAME" > "$mnt/etc/hostname"
umount "$mnt"; rmdir "$mnt"

run "écriture kernel"         dd if="$kpart" of="$p1" bs=1M conv=fsync status=none
run "sync"                    sync
if command -v futility >/dev/null 2>&1; then
  ksz="$(stat -c %s "$kpart")"
  dd if="$p1" of="/tmp/kali-usb-rb.img" bs=1 count="$ksz" status=none
  futility vbutil_kernel --verify /tmp/kali-usb-rb.img >/dev/null || die "RELECTURE NON VÉRIFIÉE — ne démarrez pas sur ce support, refaites l'écriture"
  ok "kernel écrit + revérifié (futility)"
fi
if command -v cgpt >/dev/null 2>&1; then
  run "cgpt flags boot"       cgpt add -i 1 -S 1 -T 1 -P 15 "$TARGET"
fi
sha256sum "$kpart" > "$BACKUP_DIR/kali-usb-kernel.sha256"

ok "INSTALLATION USB TERMINÉE — $TARGET"
info "Étapes suivantes : insérer la clé, redémarrer, Ctrl+U à l'écran dev-mode ; ensuite vérifier Wi-Fi/écran/clavier/touchpad (scripts/verify.sh attest usb-test)."
info "ChromeOS reste intact sur l'eMMC : débrancher la clé = retour ChromeOS."
