#!/usr/bin/env bash
# =============================================================================
# configure-boot.sh — préparation du kernel signé devkeys (PRÉPARATION/USB)
#
# Repack du kernel ChromeOS actif avec les devkeys (méthode PROUVÉE par le
# dépôt de référence sur le CM1406 : futility vbutil_kernel --repack, flags 0),
# pour une destination USB par défaut. Le mode INTERNE reste verrouillé.
#
# Statut : PARTIAL — logique alignée sur set-cmdline.sh (référence), non
#          exécutée sur l'appareil. Simulation par défaut.
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

usage() {
  cat <<'EOF'
Usage : sudo bash configure-boot.sh [--target DEV] [--kali-partuuid UUID|--usb]
        [--dry-run] [--kernel-bin FICHIER] [--cmdline FICHIER]

Prépare un kernel vboot signé devkeys avec cmdline pointant vers le rootfs Kali.
  --target DEV      disque/partition cible pour l'ÉCRITURE (USB seulement tant
                    que le mode interne est verrouillé ; mmcblk0 est refusé).
  --kali-partuuid U cmdline root=PARTUUID=<U> (rootfs Kali déjà partitionné)
  --usb             cmdline root=PARTUUID=%U/PARTNROFF=1 (root = partition N+1)
  --kernel-bin F    fichier kernel source (FIT) ; sinon lit le kernel ChromeOS
                    actif via rootdev (VT2 uniquement).
  --dry-run         (défaut) montre le plan sans écrire.
EOF
}

DRY="${KALI_DRY_RUN:-1}"
TARGET=""; ROOTARGS=""; KERNELBIN=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) TARGET="$2"; shift 2 ;;
    --kali-partuuid) ROOTARGS="root=PARTUUID=$2 rootwait rw noinitrd net.ifnames=0"; shift 2 ;;
    --usb) ROOTARGS="root=PARTUUID=%U/PARTNROFF=1 rootwait rw noinitrd net.ifnames=0"; shift ;;
    --kernel-bin) KERNELBIN="$2"; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    --execute) DRY=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage; die "argument inconnu : $1" ;;
  esac
done
export KALI_DRY_RUN="$DRY"

[[ -n "$ROOTARGS" ]] || die "précisez --kali-partuuid <UUID> ou --usb (voir --help)"

info "=== configure-boot — mode $([[ $DRY == 1 ]] && echo SIMULATION || echo EXÉCUTION) ==="

# Gardes-fous
assert_not_crostini_for_writes
if [[ "$DRY" == 0 ]]; then require_root; fi
if [[ -n "$TARGET" ]]; then
  case "$TARGET" in
    *mmcblk*|*mtd*|*nand*) die "REFUS : $TARGET ressemble à un stockage interne. Cible USB uniquement (mode interne verrouillé)." ;;
  esac
fi

# Source du kernel
if [[ -n "$KERNELBIN" ]]; then
  [[ -f "$KERNELBIN" ]] || die "kernel source introuvable : $KERNELBIN"
  info "kernel source : $KERNELBIN ($(stat -c %s "$KERNELBIN") octets)"
else
  if require_tools rootdev futility dd; then
    kdisk="$(rootdev -s -d)"; kroot="$(rootdev -s)"
    kn="${kroot##*[!0-9]}"
    [[ "$kn" == 3 || "$kn" == 5 ]] || die "partition racine ChromeOS inattendue : $kroot"
    kpn=$((kn-1)); KERNELBIN="$(printf '%sp%s' "$kdisk" "$kpn")"
    info "kernel ChromeOS actif détecté : $KERNELBIN (slot $([[ $kn == 3 ]] && echo A || echo B))"
  elif [[ "$DRY" == 1 ]]; then
    warn "[SIMULATION] source kernel : kernel ChromeOS actif via rootdev — BLOCKED ici (outils absents : exécutez depuis VT2)."
    warn "[SIMULATION] futility vbutil_kernel --repack kali.kpart --oldblob <kernel actif> --keyblock devkeys --signprivate devkeys --config cmdline --flags $KERNEL_KEYBLOCK_FLAGS"
    warn "[SIMULATION] puis vérification + écriture + relecture + re-vérification avant tout redémarrage."
    exit 0
  else
    die "BLOCKED : futility/rootdev absents ici. Exécutez depuis VT2 (Developer Mode) ou fournissez --kernel-bin."
  fi
fi

CMDLINE="$ROOTARGS lsm=capability,landlock,yama,bpf cpuidle.governor=teo irqchip.gicv3_pseudo_nmi=1 console= loglevel=7 init=/sbin/init"
info "cmdline prévue : $CMDLINE"

tmp="$(mktemp -d /tmp/kali-boot.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
printf '%s\n' "$CMDLINE" > "$tmp/cmdline"

# Repack (méthode de référence : --oldblob conserve le FIT/DTB d'origine)
if command -v futility >/dev/null 2>&1 && [[ -f "$DEVKEYS_KEYBLOCK" ]]; then
  if [[ "$DRY" == 1 ]]; then
    warn "[SIMULATION] futility vbutil_kernel --repack kali.kpart --oldblob <kernel actif> --keyblock devkeys --signprivate devkeys --config cmdline --flags $KERNEL_KEYBLOCK_FLAGS"
    warn "[SIMULATION] puis : futility vbutil_kernel --verify kali.kpart (obligatoire) ; écriture + relecture + re-vérification"
  else
    if [[ -b "$KERNELBIN" ]]; then dd if="$KERNELBIN" of="$tmp/stock.bin" bs=1M status=none; cp "$tmp/stock.bin" "$tmp/kernel.bin"
    else cp "$KERNELBIN" "$tmp/kernel.bin"; fi
    futility vbutil_kernel --repack "$tmp/kali.kpart" --oldblob "$tmp/kernel.bin" \
      --keyblock "$DEVKEYS_KEYBLOCK" --signprivate "$DEVKEYS_PRIVKEY" \
      --config "$tmp/cmdline" --flags "$KERNEL_KEYBLOCK_FLAGS" || die "repack échoué"
    futility vbutil_kernel --verify "$tmp/kali.kpart" >/dev/null || die "vérification du kernel repacké échouée"
    ok "kernel signé : $tmp/kali.kpart"
    # Destination
    if [[ -n "$TARGET" ]]; then
      confirm "$TARGET" "Tout le contenu de la partition cible sera remplacé. Tapez le nom du périphérique pour confirmer"
      run "écriture kernel vers $TARGET" dd if="$tmp/kali.kpart" of="$TARGET" bs=1M conv=fsync status=none
      run "sync" sync
      ksz="$(stat -c %s "$tmp/kali.kpart")"
      dd if="$TARGET" of="$tmp/rb.bin" bs=1M count=$(( (ksz + 1048575)/1048576 )) status=none
      futility vbutil_kernel --verify "$tmp/rb.trim" >/dev/null 2>&1 \
        || { dd if="$TARGET" of="$tmp/rb.trim" bs=1 count="$ksz" status=none; futility vbutil_kernel --verify "$tmp/rb.trim" >/dev/null || die "relecture KO — ne redémarrez pas sur ce slot"; }
      ok "kernel écrit et revérifié sur $TARGET"
    else
      cp "$tmp/kali.kpart" "$KALI_PROJ_ROOT/build/kali.kpart"
      ok "kernel signé conservé dans build/kali.kpart (écriture non demandée)"
    fi
  fi
else
  die "BLOCKED : futility ou devkeys absents ici — exécution prévue depuis VT2. Rien n'a été modifié."
fi

info "Rappel : à chaque écriture de slot kernel, lire et revérifier avant tout redémarrage."
info "Rappel : --flags $KERNEL_KEYBLOCK_FLAGS obligatoire (0x1 fige le boot sur tarkin — leçon du dépôt de référence)."
