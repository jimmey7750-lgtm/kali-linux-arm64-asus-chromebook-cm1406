#!/usr/bin/env bash
# =============================================================================
# build-kali-rootfs.sh — construction d'un rootfs Kali ARM64 OFFICIEL
#
# Méthode A (par défaut) : debootstrap kali-rolling arm64 depuis le miroir
#   officiel $KALI_MIRROR, clé d'archive vérifiée ($KALI_KEYRING_URL via TLS).
#   Jamais de désactivation de signatures APT.
# Méthode B (--tarball URL SOMME) : rootfs officiel Kali ARM64 fourni par
#   l'utilisateur, vérifié (sha512/sha256 obligatoire).
#
# Sortie : build/rootfs/ (arborescence) prêt pour configure-kali.sh
# Statut : PARTIAL — code écrit selon la doc Kali/Debian, à valider sur l'appareil.
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

TARBALL_URL=""; TARBALL_SUM=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --tarball) TARBALL_URL="$2"; shift 2 ;;
    --sum) TARBALL_SUM="$2"; shift 2 ;;
    -h|--help) grep '^#' "$0" | head -20; exit 0 ;;
    *) die "argument inconnu : $1" ;;
  esac
done

rootfs="$KALI_PROJ_ROOT/build/rootfs"
arch="$(dpkg --print-architecture 2>/dev/null || uname -m)"
hostarch="$(uname -m)"
info "=== build-kali-rootfs ==="
info "arch hôte : $hostarch | arch cible : $TARGET_ARCH"

[[ "$hostarch" == "aarch64" ]] || require_tools qemu-aarch64-static || {
  die "BLOCKED : construction cross-arch sans qemu-user-static. Installez qemu-user-static (Debian 13) ou construisez sur une machine arm64 (ex : le Chromebook lui-même)."
}
[[ "$arch" == "arm64" || "$hostarch" == "aarch64" ]] || warn "dpkg arch cible : $arch — vérifiez TARGET_ARCH=$TARGET_ARCH dans device.conf"

require_tools debootstrap || die "BLOCKED : debootstrap absent (apt install debootstrap)"

# Clé d'archive Kali : téléchargée via TLS, JAMAIS de contournement de signature.
keyring="$KALI_PROJ_ROOT/build/kali-archive-keyring.gpg"
if [[ ! -s "$keyring" ]]; then
  info "Téléchargement de la clé d'archive Kali (TLS) : $KALI_KEYRING_URL"
  curl -fSL --retry 3 -o "$keyring" "$KALI_KEYRING_URL" || die "échec du téléchargement de la clé (réseau ?)"
  gpg --no-default-keyring --keyring "$keyring" --list-keys >/dev/null 2>&1 || die "keyring invalide — STOP (aucun contournement de signature autorisé)"
fi
ok "keyring Kali prêt : $keyring"

if [[ -n "$TARBALL_URL" ]]; then
  # --- Méthode B : tarball officiel vérifié ----------------------------------
  [[ -n "$TARBALL_SUM" ]] || die "somme obligatoire avec --tarball (sha512 ou sha256)"
  tb="$KALI_PROJ_ROOT/build/$(basename "$TARBALL_URL")"
  info "Téléchargement : $TARBALL_URL"
  curl -fSL --retry 3 -C - -o "$tb" "$TARBALL_URL" || die "échec du téléchargement"
  echo "$TARBALL_SUM" > "$tb.sum"
  (cd "$KALI_PROJ_ROOT/build" && sha512sum -c "$(basename "$tb").sum" 2>/dev/null || sha256sum -c "$(basename "$tb").sum") || die "SOMME INVALIDE — fichier refusé, rien n'est installé"
  ok "somme vérifiée : $tb"
  rm -rf "$rootfs"; mkdir -p "$rootfs"
  info "Extraction du tarball…"
  tar -xpf "$tb" -C "$rootfs" || die "échec d'extraction"
else
  # --- Méthode A : debootstrap kali-rolling ----------------------------------
  script_dir="/usr/share/debootstrap/scripts"
  if [[ ! -e "$script_dir/$KALI_SUITE" ]]; then
    [[ -e "$script_dir/kali" ]] || die "debootstrap sans script kali — installez la version Debian 13 (trixie) qui le fournit"
    info "création du lien debootstrap $KALI_SUITE → kali"
    run "lien script debootstrap" ln -sf kali "$script_dir/$KALI_SUITE"
  fi
  rm -rf "$rootfs"; mkdir -p "$rootfs"
  info "debootstrap --arch=arm64 $KALI_SUITE (première phase)…"
  debootstrap --arch=arm64 --keyring="$keyring" --variant=minbase \
    "$KALI_SUITE" "$rootfs" "$KALI_MIRROR" || die "debootstrap phase 1 échouée"
  ok "phase 1 : base Debian-style Kali extraite"
fi

# Deuxième phase (dans le chroot) — exécutée par configure-kali.sh, qui gère
# qemu-user-static si l'hôte n'est pas arm64.
du -sh "$rootfs" 2>/dev/null | tee -a "$KALI_LOG" || true
printf '{"rootfs":"%s","suite":"%s","arch":"%s","date":"%s"}\n' \
  "$rootfs" "$KALI_SUITE" "$TARGET_ARCH" "$(date -Is)" > "$KALI_PROJ_ROOT/build/rootfs-manifest.json"
ok "Rootfs prêt pour configure-kali.sh : $rootfs"
