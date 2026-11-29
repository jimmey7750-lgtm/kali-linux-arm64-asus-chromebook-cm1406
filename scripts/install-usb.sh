#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

usage() {
  cat <<'EOF'
usage : install-usb.sh --target /dev/sdX [--execute|--dry-run]

écrit Kali sur un support USB externe. sans --execute le script affiche le
plan et s'arrête. avec --execute le support est entièrement effacé après une
confirmation typée. l'eMMC et le disque système ChromeOS sont toujours refusés.
EOF
}

DRY="${KALI_DRY_RUN:-1}"
TARGET=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) [[ $# -ge 2 ]] || die "--target demande un périphérique"; TARGET="$2"; shift 2 ;;
    --execute) DRY=0; shift ;;
    --dry-run) DRY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage; die "argument inconnu : $1" ;;
  esac
done
export KALI_DRY_RUN="$DRY"

info "=== install-usb — mode $([[ $DRY == 1 ]] && echo SIMULATION || echo EXÉCUTION) ==="
env="$(detect_environment)"
assert_not_crostini_for_writes

[[ -n "$TARGET" ]] || die "usage : install-usb.sh --target /dev/sdX [--execute]"
[[ -b "$TARGET" ]] || die "$TARGET n'est pas un périphérique bloc"

name="$(basename "$TARGET")"
case "$name" in
  *mmcblk*|*mtd*|*nand*|*nvme*) die "REFUS : $TARGET n'est pas un disque USB (stockage interne)." ;;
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

kpart="$KALI_PROJ_ROOT/build/kali.kpart"
rootfs="$KALI_PROJ_ROOT/build/rootfs"
[[ -f "$kpart" ]] || die "BLOCKED : build/kali.kpart absent — lancez configure-boot.sh --usb --execute depuis VT2."
[[ -d "$rootfs" ]] || die "BLOCKED : build/rootfs absent — lancez install.sh preparation."
if [[ ! -e "$rootfs/etc/os-release" || ! -d "$rootfs/usr/bin" ]]; then
  die "BLOCKED : build/rootfs est vide ou mal extrait (il doit contenir etc/ et usr/ directement)."
fi

info "Plan d'écriture sur $TARGET :"
info "  1) GPT neuve : p1 kernel (131072 secteurs, type kernel ChromeOS), p2 rootfs Kali (reste)"
info "  2) mkfs.ext4 sur p2, copie de build/rootfs, modules et firmware du ChromeOS actif, fstab PARTUUID"
info "  3) écriture de kali.kpart en p1, relecture et vérification futility"
info "  4) cgpt add -i 1 -S 1 -T 1 -P 15"

if [[ "$DRY" == 1 ]]; then
  warn "[SIMULATION] rien n'a été écrit. Relancez avec --execute après relecture du plan."
  exit 0
fi

require_root
require_tools cgpt futility blockdev partprobe mkfs.ext4 blkid || die "outils manquants : lancez depuis VT2"
lsblk -o NAME,SIZE,MODEL,FSTYPE,LABEL "$TARGET" || true
confirm "$TARGET" "TOUT LE CONTENU DE $TARGET SERA EFFACÉ. Tapez le nom exact du périphérique pour confirmer"

mnt=""
cleanup() {
  if [[ -n "$mnt" ]]; then
    if mountpoint -q "$mnt"; then umount "$mnt" || true; fi
    rmdir "$mnt" 2>/dev/null || true
  fi
}
trap cleanup EXIT

run "cgpt create" cgpt create "$TARGET"
run "cgpt boot -p" cgpt boot -p "$TARGET"
run "cgpt add kernel p1" cgpt add -i 1 -t kernel -b 8192 -s 131072 -l KERN-KALI -S 1 -T 1 -P 15 "$TARGET"
total="$(( $(blockdev --getsize64 "$TARGET") / 512 ))"
run "cgpt add rootfs p2" cgpt add -i 2 -t data -b 139264 -s "$(( total - 139264 - 2048 ))" -l KALI-ROOT "$TARGET"
run "partprobe" partprobe "$TARGET"

part_path() {
  if [[ -b "${TARGET}$1" ]]; then echo "${TARGET}$1"; else echo "${TARGET}p$1"; fi
}
for _ in 1 2 3 4 5 6 7 8 9 10; do
  p1="$(part_path 1)"; p2="$(part_path 2)"
  [[ -b "$p1" && -b "$p2" ]] && break
  sleep 1
done
[[ -b "$p1" && -b "$p2" ]] || die "partitions cibles absentes après partitionnement"

run "mkfs.ext4 rootfs" mkfs.ext4 -F -L KALI-ROOT "$p2"
mnt="$(mktemp -d /var/tmp/kali-usb.XXXXXX)"
mount "$p2" "$mnt"
info "Copie du rootfs ($rootfs) vers $mnt (5 à 20 minutes selon le support)"
cp -a "$rootfs/." "$mnt/" || die "copie rootfs échouée"

kver="$(uname -r)"
if [[ -d "/lib/modules/$kver" ]]; then
  mkdir -p "$mnt/lib/modules"
  cp -a "/lib/modules/$kver" "$mnt/lib/modules/"
  ok "modules du kernel $kver copiés depuis ChromeOS"
else
  warn "pas de /lib/modules/$kver sur ChromeOS : modules du kernel non copiés"
fi
if [[ -d /lib/firmware/mediatek ]]; then
  mkdir -p "$mnt/lib/firmware"
  cp -a /lib/firmware/mediatek "$mnt/lib/firmware/"
  ok "firmware mediatek copié depuis ChromeOS"
else
  warn "pas de /lib/firmware/mediatek sur ChromeOS : firmware non copié"
fi

uuid="$(blkid -s PARTUUID -o value "$p2")"
echo "PARTUUID=$uuid / ext4 noatime,errors=remount-ro 0 1" > "$mnt/etc/fstab"
echo "$KALI_HOSTNAME" > "$mnt/etc/hostname"
sync
umount "$mnt"
rmdir "$mnt"
mnt=""

run "écriture kernel" dd if="$kpart" of="$p1" bs=1M conv=fsync status=none
run "sync" sync
ksz="$(stat -c %s "$kpart")"
head -c "$ksz" "$p1" > /tmp/kali-usb-rb.img
futility vbutil_kernel --verify /tmp/kali-usb-rb.img >/dev/null || die "RELECTURE NON VÉRIFIÉE — ne démarrez pas sur ce support, refaites l'écriture"
rm -f /tmp/kali-usb-rb.img
ok "kernel écrit et revérifié (futility)"
run "cgpt flags boot" cgpt add -i 1 -S 1 -T 1 -P 15 "$TARGET"
sha256sum "$kpart" > "$KALI_PROJ_ROOT/build/kali-usb-kernel.sha256"

ok "INSTALLATION USB TERMINÉE — $TARGET"
info "Étapes suivantes : insérer la clé, redémarrer, Ctrl+U à l'écran dev-mode, puis vérifier Wi-Fi, écran, clavier et touchpad (verify.sh attest usb-test)."
info "ChromeOS reste intact sur l'eMMC : débrancher la clé ramène à ChromeOS."
