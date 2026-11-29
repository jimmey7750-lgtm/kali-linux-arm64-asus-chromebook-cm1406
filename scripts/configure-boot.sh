#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

usage() {
  cat <<'EOF'
usage : sudo bash configure-boot.sh [--target DEV] [--kali-partuuid UUID|--usb]
        [--dry-run|--execute] [--kernel-bin FICHIER]

prépare un kernel vboot signé avec les devkeys et une cmdline qui pointe vers
le rootfs Kali.
  --target DEV      partition où écrire le kernel signé (mmcblk refusé)
  --kali-partuuid U cmdline root=PARTUUID=<U>
  --usb             cmdline root=PARTUUID=%U/PARTNROFF=1 (root = partition N+1)
  --kernel-bin F    kernel source ; sinon le kernel ChromeOS actif via rootdev
  --dry-run         défaut : affiche le plan sans écrire
  --execute         exécute
sans --target le kernel signé est gardé dans build/kali.kpart.
EOF
}

DRY="${KALI_DRY_RUN:-1}"
TARGET=""; ROOTARGS=""; KERNELBIN=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) TARGET="${2:-}"; shift 2 ;;
    --kali-partuuid) ROOTARGS="root=PARTUUID=${2:-} rootwait rw noinitrd net.ifnames=0"; shift 2 ;;
    --usb) ROOTARGS="root=PARTUUID=%U/PARTNROFF=1 rootwait rw noinitrd net.ifnames=0"; shift ;;
    --kernel-bin) KERNELBIN="${2:-}"; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    --execute) DRY=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage; die "argument inconnu : $1" ;;
  esac
done
export KALI_DRY_RUN="$DRY"

[[ -n "$ROOTARGS" ]] || die "précisez --kali-partuuid <UUID> ou --usb (voir --help)"

info "=== configure-boot — mode $([[ $DRY == 1 ]] && echo SIMULATION || echo EXÉCUTION) ==="

assert_not_crostini_for_writes
if [[ "$DRY" == 0 ]]; then require_root; fi
if [[ -n "$TARGET" ]]; then
  case "$TARGET" in
    *mmcblk*|*mtd*|*nand*) die "REFUS : $TARGET ressemble à un stockage interne." ;;
  esac
fi

if [[ -n "$KERNELBIN" ]]; then
  [[ -f "$KERNELBIN" || -b "$KERNELBIN" ]] || die "kernel source introuvable : $KERNELBIN"
  info "kernel source : $KERNELBIN"
else
  if require_tools rootdev futility dd; then
    kdisk="$(rootdev -s -d)"; kroot="$(rootdev -s)"
    kn="${kroot##*[!0-9]}"
    [[ "$kn" == 3 || "$kn" == 5 ]] || die "partition racine ChromeOS inattendue : $kroot"
    kpn=$((kn-1)); KERNELBIN="$(printf '%sp%s' "$kdisk" "$kpn")"
    info "kernel ChromeOS actif détecté : $KERNELBIN (slot $([[ $kn == 3 ]] && echo A || echo B))"
  elif [[ "$DRY" == 1 ]]; then
    warn "[SIMULATION] source kernel : kernel ChromeOS actif via rootdev — BLOCKED ici (outils absents : exécutez depuis VT2)"
    warn "[SIMULATION] futility vbutil_kernel --repack kali.kpart --oldblob <kernel actif> --keyblock devkeys --signprivate devkeys --config cmdline --flags $KERNEL_KEYBLOCK_FLAGS"
    warn "[SIMULATION] puis vérification, écriture, relecture et nouvelle vérification avant tout redémarrage"
    exit 0
  else
    die "BLOCKED : futility ou rootdev absents. Exécutez depuis VT2 ou fournissez --kernel-bin."
  fi
fi

CMDLINE="$ROOTARGS lsm=capability,landlock,yama,bpf cpuidle.governor=teo irqchip.gicv3_pseudo_nmi=1 console= loglevel=7 init=/sbin/init"
info "cmdline prévue : $CMDLINE"

tmp="$(mktemp -d /tmp/kali-boot.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
printf '%s\n' "$CMDLINE" > "$tmp/cmdline"

if command -v futility >/dev/null 2>&1 && [[ -f "$DEVKEYS_KEYBLOCK" ]]; then
  if [[ "$DRY" == 1 ]]; then
    warn "[SIMULATION] futility vbutil_kernel --repack kali.kpart --oldblob <kernel actif> --keyblock devkeys --signprivate devkeys --config cmdline --flags $KERNEL_KEYBLOCK_FLAGS"
    warn "[SIMULATION] puis futility vbutil_kernel --verify kali.kpart, écriture, relecture, nouvelle vérification"
  else
    if [[ -b "$KERNELBIN" ]]; then
      dd if="$KERNELBIN" of="$tmp/kernel.bin" bs=1M status=none
    else
      cp "$KERNELBIN" "$tmp/kernel.bin"
    fi
    futility vbutil_kernel --repack "$tmp/kali.kpart" --oldblob "$tmp/kernel.bin" \
      --keyblock "$DEVKEYS_KEYBLOCK" --signprivate "$DEVKEYS_PRIVKEY" \
      --config "$tmp/cmdline" --flags "$KERNEL_KEYBLOCK_FLAGS" || die "repack échoué"
    futility vbutil_kernel --verify "$tmp/kali.kpart" >/dev/null || die "vérification du kernel repacké échouée"
    ok "kernel signé : $tmp/kali.kpart"
    if [[ -n "$TARGET" ]]; then
      confirm "$TARGET" "Tout le contenu de la partition cible sera remplacé. Tapez le nom du périphérique pour confirmer"
      run "écriture kernel vers $TARGET" dd if="$tmp/kali.kpart" of="$TARGET" bs=1M conv=fsync status=none
      run "sync" sync
      ksz="$(stat -c %s "$tmp/kali.kpart")"
      head -c "$ksz" "$TARGET" > "$tmp/readback.bin"
      futility vbutil_kernel --verify "$tmp/readback.bin" >/dev/null || die "relecture KO — ne redémarrez pas sur ce slot"
      ok "kernel écrit et revérifié sur $TARGET"
    else
      cp "$tmp/kali.kpart" "$KALI_PROJ_ROOT/build/kali.kpart"
      ok "kernel signé conservé dans build/kali.kpart"
    fi
  fi
else
  die "BLOCKED : futility ou devkeys absents — exécution prévue depuis VT2. Rien n'a été modifié."
fi

info "Relire et revérifier chaque écriture de slot kernel avant de redémarrer."
info "Les flags du keyblock doivent rester à $KERNEL_KEYBLOCK_FLAGS : 0x1 fige le boot sur tarkin."
