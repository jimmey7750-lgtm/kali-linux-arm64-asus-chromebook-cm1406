#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

rootfs="${1:-$KALI_PROJ_ROOT/build/rootfs}"
[[ -d "$rootfs" ]] || die "rootfs introuvable : $rootfs (lancez build-kali-rootfs.sh d'abord)"

if [[ "${KALI_DRY_RUN:-1}" == "1" ]]; then
  warn "[SIMULATION] étapes chroot non exécutées (KALI_DRY_RUN=1)"
  exit 0
fi
require_root

hostarch="$(uname -m)"
info "=== configure-kali : chroot $rootfs (hôte $hostarch) ==="
if [[ "$hostarch" != "aarch64" ]]; then
  qemu="$(command -v qemu-aarch64-static)" || die "BLOCKED : qemu-aarch64-static requis sur un hôte $hostarch"
  cp "$qemu" "$rootfs/usr/bin/"
  chroot_q() { chroot "$rootfs" /usr/bin/qemu-aarch64-static /bin/bash -ec "$1"; }
  warn "mode cross-arch actif (lent)"
else
  chroot_q() { chroot "$rootfs" /bin/bash -ec "$1"; }
fi

umount_proc() {
  umount -R "$rootfs/dev" 2>/dev/null || true
  umount "$rootfs/proc" 2>/dev/null || true
}
mount_proc() {
  mount -t proc proc "$rootfs/proc" 2>/dev/null || warn "montage proc refusé (conteneur sans privilèges) — certaines étapes peuvent échouer"
  mount --rbind /dev "$rootfs/dev" 2>/dev/null || warn "rbind /dev refusé"
  mount --make-rslave "$rootfs/dev" 2>/dev/null || true
}
trap umount_proc EXIT
mount_proc

info "Écriture des sources APT Kali ($KALI_MIRROR, suite $KALI_SUITE)"
cp "$KALI_PROJ_ROOT/build/kali-archive-keyring.gpg" "$rootfs/usr/share/keyrings/kali-archive-keyring.gpg"
cat > "$rootfs/etc/apt/sources.list" <<EOF
deb [signed-by=/usr/share/keyrings/kali-archive-keyring.gpg] $KALI_MIRROR $KALI_SUITE main contrib non-free non-free-firmware
deb-src [signed-by=/usr/share/keyrings/kali-archive-keyring.gpg] $KALI_MIRROR $KALI_SUITE main contrib non-free non-free-firmware
EOF

rc=0
chroot_q "
  export DEBIAN_FRONTEND=noninteractive
  apt-get update
  apt-get -y install apt-utils ca-certificates kali-archive-keyring locales sudo networkmanager systemd-sysv || exit 10
  apt-get -y --no-install-recommends install $KALI_METAPACKAGE || exit 20
" || rc=$?
if [[ $rc == 20 ]]; then
  warn "métapaquet $KALI_METAPACKAGE indisponible — installation des outils un par un"
  for t in $KALI_TOOLS; do
    if chroot_q "apt-cache show $t >/dev/null 2>&1"; then
      ok "paquet arm64 disponible : $t"
      chroot_q "DEBIAN_FRONTEND=noninteractive apt-get -y install $t" || warn "installation de $t échouée"
    else
      warn "paquet $t indisponible en arm64 — ignoré"
    fi
  done
elif [[ $rc -ne 0 ]]; then
  die "échec apt (code $rc) — voir $KALI_LOG"
fi

chroot_q "
  export DEBIAN_FRONTEND=noninteractive
  apt-get -y install firmware-linux || true
  for p in firmware-mediatek firmware-misc-nonfree; do
    if apt-cache show \$p >/dev/null 2>&1; then apt-get -y install \$p || true; fi
  done
  apt-get -y install wpasupplicant || true
"
if chroot_q "ls /lib/firmware/mediatek/mt7925/* >/dev/null 2>&1"; then
  ok "firmware mt7925 présent dans le rootfs"
else
  warn "firmware mt7925 absent du rootfs : le Wi-Fi ne marchera pas sans lui"
fi

sed -i "s/^# *$KALI_LOCALE UTF-8/$KALI_LOCALE UTF-8/" "$rootfs/etc/locale.gen"
grep -q "^$KALI_LOCALE UTF-8" "$rootfs/etc/locale.gen" || echo "$KALI_LOCALE UTF-8" >> "$rootfs/etc/locale.gen"
chroot_q "locale-gen"
echo "LANG=$KALI_LOCALE" > "$rootfs/etc/default/locale"
ln -sf "/usr/share/zoneinfo/$KALI_TIMEZONE" "$rootfs/etc/localtime"
echo "$KALI_TIMEZONE" > "$rootfs/etc/timezone"
cat > "$rootfs/etc/default/keyboard" <<EOF
XKBMODEL=pc105
XKBLAYOUT=$KALI_KEYBOARD
XKBVARIANT=
XKBOPTIONS=
EOF
ok "locale $KALI_LOCALE / fuseau $KALI_TIMEZONE / clavier $KALI_KEYBOARD configurés"

if chroot_q "id $KALI_USER" >/dev/null 2>&1; then
  info "utilisateur $KALI_USER déjà présent"
else
  info "Création de l'utilisateur $KALI_USER (mot de passe demandé 2 fois)"
  chroot_q "useradd -m -G sudo,adm,video,input,netdev -s /bin/bash $KALI_USER && passwd $KALI_USER"
fi
chroot_q "passwd -l root" && ok "compte root verrouillé (sudo protège)"

: > "$rootfs/etc/fstab"
echo "$KALI_HOSTNAME" > "$rootfs/etc/hostname"
chroot_q "
  systemctl enable NetworkManager || true
  systemctl disable sshd 2>/dev/null || true
  echo 'PermitRootLogin no' > /etc/ssh/sshd_config.d/90-kali-cm1406.conf 2>/dev/null || true
"
ok "rootfs configuré : $rootfs"
info "Prochaine étape : configure-desktop.sh, puis install-usb.sh"
