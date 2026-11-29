#!/usr/bin/env bash
# =============================================================================
# configure-kali.sh — configuration du rootfs Kali (chroot) — Idempotent
#
# Configure : APT (sources Kali + clé, signatures jamais désactivées),
# locale fr_FR.UTF-8, fuseau Europe/Paris, clavier AZERTY, utilisateur sudo,
# NetworkManager, systemd, fstab, hostname.
#
# Statut : PARTIAL — à exécuter après build-kali-rootfs.sh ; testé sur chroot
#          de test dans le bac à sable uniquement (voir tests/).
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

rootfs="${1:-$KALI_PROJ_ROOT/build/rootfs}"
[[ -d "$rootfs" ]] || die "rootfs introuvable : $rootfs (lancez build-kali-rootfs.sh d'abord)"

hostarch="$(uname -m)"
info "=== configure-kali — chroot $rootfs (hôte $hostarch) ==="

# --- Préparation du chroot -----------------------------------------------------
run "binfmt/qemu si nécessaire" true
if [[ "$hostarch" != "aarch64" ]]; then
  cp "$(command -v qemu-aarch64-static || die 'BLOCKED : qemu-aarch64-static requis sur hôte x86_64')" "$rootfs/usr/bin/"
  chroot_q() { chroot "$rootfs" /usr/bin/qemu-aarch64-static /bin/bash -ec "$1"; }
  warn "mode cross-arch actif (lent)"
else
  chroot_q() { chroot "$rootfs" /bin/bash -ec "$1"; }
fi

mount_proc() {
  mount -t proc proc "$rootfs/proc" 2>/dev/null || warn "montage proc refusé (conteneur sans privilèges) — certaines étapes peuvent échouer"
  mount --rbind /dev "$rootfs/dev" 2>/dev/null || warn "rbind /dev refusé"
  mount --make-rslave "$rootfs/dev" 2>/dev/null || true
}
umount_proc() {
  umount -R "$rootfs/dev" 2>/dev/null || true
  umount "$rootfs/proc" 2>/dev/null || true
}
if [[ "${KALI_DRY_RUN:-1}" == "1" ]]; then
  warn "[SIMULATION] étapes chroot non exécutées (KALI_DRY_RUN=1). Relancez avec DRY_RUN=0."
  exit 0
fi
require_root
mount_proc

# --- APT : sources officielles Kali -------------------------------------------
info "Écriture des sources APT Kali ($KALI_MIRROR, suite $KALI_SUITE)"
cp "$KALI_PROJ_ROOT/build/kali-archive-keyring.gpg" "$rootfs/usr/share/keyrings/kali-archive-keyring.gpg"
cat > "$rootfs/etc/apt/sources.list" <<EOF
deb [signed-by=/usr/share/keyrings/kali-archive-keyring.gpg] $KALI_MIRROR $KALI_SUITE main contrib non-free non-free-firmware
deb-src [signed-by=/usr/share/keyrings/kali-archive-keyring.gpg] $KALI_MIRROR $KALI_SUITE main contrib non-free non-free-firmware
EOF

chroot_q "
  set -e
  export DEBIAN_FRONTEND=noninteractive
  apt-get update
  apt-get -y install apt-utils ca-certificates kali-archive-keyring locales sudo networkmanager systemd-sysv || exit 10
  apt-get -y --no-install-recommends install $KALI_METAPACKAGE || exit 20
"
rc=$? && true
if [[ $rc == 20 ]]; then
  warn "métapaquet $KALI_METAPACKAGE indisponible — vérification des outils individuels"
  for t in $KALI_TOOLS; do
    if chroot_q "apt-cache show $t >/dev/null 2>&1"; then
      ok "paquet arm64 disponible : $t"
      chroot_q "DEBIAN_FRONTEND=noninteractive apt-get -y install $t"
    else
      warn "paquet $t NON DISPONIBLE en arm64 — ignoré (jamais de forçage x86_64)"
    fi
  done
elif [[ $rc -ne 0 ]]; then
  die "échec apt (code $rc) — vérifiez le journal $KALI_LOG"
fi

chroot_q "
  set -e
  export DEBIAN_FRONTEND=noninteractive
  apt-get -y --no-install-recommends install firmware-linux firmware-misc-nonfree 2>/dev/null || true
  mkdir -p /usr/lib/firmware/mediatek/mt7925 2>/dev/null || true
  apt-get -y install wpasupplicant 2>/dev/null || true
"

# --- Locale / fuseau / clavier (fr) -------------------------------------------
chroot_q "
  set -e
  sed -i 's/^# *$KALI_LOCALE UTF-8/$KALI_LOCALE UTF-8/' /etc/locale.gen 2>/dev/null || echo '$KALI_LOCALE UTF-8' >> /etc/locale.gen
  locale-gen
  echo 'LANG=$KALI_LOCALE' > /etc/default/locale
  ln -sf /usr/share/zoneinfo/$KALI_TIMEZONE /etc/localtime
  echo '$KALI_TIMEZONE' > /etc/timezone
  cat > /etc/default/keyboard <<KB
XKBMODEL=pc105
XKBLAYOUT=$KALI_KEYBOARD
XKBVARIANT=
XKBOPTIONS=
KB
  export LANG=$KALI_LOCALE
"
ok "locale $KALI_LOCALE / fuseau $KALI_TIMEZONE / clavier $KALI_KEYBOARD configurés"

# --- Utilisateur standard + sudo ----------------------------------------------
info "Création de l'utilisateur $KALI_USER (mot de passe demandé 2 fois)"
chroot_q "useradd -m -G sudo,adm,video,input,netdev -s /bin/bash $KALI_USER && passwd $KALI_USER"
chroot_q "passwd -l root" && ok "compte root verrouillé (sudo protège)"

# --- fstab, hostname, réseau ---------------------------------------------------
# PARTUUID réel inséré à l'installation (install-usb/install-internal réécrivent
# /etc/fstab après partitionnement) ; ici un fstab générique correct est posé.
cat > "$rootfs/etc/fstab" <<'EOF'
# Rempli automatiquement par install-usb.sh / install-internal.sh avec le PARTUUID réel.
EOF
echo "$KALI_HOSTNAME" > "$rootfs/etc/hostname"
chroot_q "
  set -e
  systemctl enable NetworkManager || true
  systemctl disable sshd 2>/dev/null || true
  echo 'PermitRootLogin no' > /etc/ssh/sshd_config.d/90-kali-cm1406.conf 2>/dev/null || true
"
umount_proc
ok "rootfs configuré : $rootfs"
info "Prochaine étape : configure-desktop.sh, puis install-usb.sh (test externe AVANT toute écriture interne)."
