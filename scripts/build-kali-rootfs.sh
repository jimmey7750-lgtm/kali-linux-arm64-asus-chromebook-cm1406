#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

usage() {
  cat <<'EOF'
usage : build-kali-rootfs.sh [--tarball URL --sum SOMME]

sans option : debootstrap kali-rolling arm64 depuis le miroir officiel.
avec --tarball : télécharge un rootfs Kali officiel et vérifie sa somme
(sha256 sur 64 caractères ou sha512 sur 128 caractères).
sortie : build/rootfs/. demande root.
EOF
}

TARBALL_URL=""; TARBALL_SUM=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --tarball) TARBALL_URL="${2:-}"; shift 2 ;;
    --sum) TARBALL_SUM="${2:-}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) usage; die "argument inconnu : $1" ;;
  esac
done

rootfs="$KALI_PROJ_ROOT/build/rootfs"
arch="$(dpkg --print-architecture 2>/dev/null || uname -m)"
hostarch="$(uname -m)"
info "=== build-kali-rootfs ==="
info "arch hôte : $hostarch | arch cible : $TARGET_ARCH"

[[ "$hostarch" == "aarch64" ]] || require_tools qemu-aarch64-static || {
  die "BLOCKED : construction cross-arch sans qemu-user-static. Installez qemu-user-static ou construisez sur une machine arm64."
}
[[ "$arch" == "arm64" || "$hostarch" == "aarch64" ]] || warn "dpkg arch : $arch — vérifiez TARGET_ARCH=$TARGET_ARCH dans device.conf"

require_tools debootstrap || die "BLOCKED : debootstrap absent (apt install debootstrap)"
require_root

keyring="$KALI_PROJ_ROOT/build/kali-archive-keyring.gpg"
if [[ ! -s "$keyring" ]]; then
  info "Téléchargement de la clé d'archive Kali (TLS) : $KALI_KEYRING_URL"
  curl -fSL --retry 3 -o "$keyring" "$KALI_KEYRING_URL" || die "échec du téléchargement de la clé (réseau ?)"
  gpg --no-default-keyring --keyring "$keyring" --list-keys >/dev/null 2>&1 || die "keyring invalide"
fi
ok "keyring Kali prêt : $keyring"

if [[ -n "$TARBALL_URL" ]]; then
  [[ -n "$TARBALL_SUM" ]] || die "somme obligatoire avec --tarball"
  case "${#TARBALL_SUM}" in
    128) sumtool=sha512sum ;;
    64)  sumtool=sha256sum ;;
    *)   die "somme invalide : 64 ou 128 caractères hexadécimaux attendus" ;;
  esac
  tb="$KALI_PROJ_ROOT/build/$(basename "$TARBALL_URL")"
  info "Téléchargement : $TARBALL_URL"
  curl -fSL --retry 3 -C - -o "$tb" "$TARBALL_URL" || die "échec du téléchargement"
  printf '%s  %s\n' "$TARBALL_SUM" "$(basename "$tb")" > "$tb.sum"
  (cd "$KALI_PROJ_ROOT/build" && "$sumtool" -c "$(basename "$tb").sum") || die "SOMME INVALIDE — fichier refusé"
  ok "somme vérifiée : $tb"
  rm -rf "$rootfs"; mkdir -p "$rootfs"
  info "Extraction du tarball…"
  tar -xpf "$tb" -C "$rootfs" || die "échec d'extraction"
else
  script_dir="/usr/share/debootstrap/scripts"
  if [[ ! -e "$script_dir/$KALI_SUITE" ]]; then
    [[ -e "$script_dir/kali" ]] || die "debootstrap sans script kali — installez la version Debian 13 qui le fournit"
    info "création du lien debootstrap $KALI_SUITE → kali"
    ln -sf kali "$script_dir/$KALI_SUITE"
  fi
  rm -rf "$rootfs"; mkdir -p "$rootfs"
  info "debootstrap --arch=arm64 $KALI_SUITE…"
  debootstrap --arch=arm64 --keyring="$keyring" --variant=minbase \
    "$KALI_SUITE" "$rootfs" "$KALI_MIRROR" || die "debootstrap échoué"
  ok "base extraite"
fi

du -sh "$rootfs" 2>/dev/null | tee -a "$KALI_LOG" || true
printf '{"rootfs":"%s","suite":"%s","arch":"%s","date":"%s"}\n' \
  "$rootfs" "$KALI_SUITE" "$TARGET_ARCH" "$(date -Is)" > "$KALI_PROJ_ROOT/build/rootfs-manifest.json"
ok "Rootfs prêt pour configure-kali.sh : $rootfs"
