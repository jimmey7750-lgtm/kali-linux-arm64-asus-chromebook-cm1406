#!/usr/bin/env bash
# shellcheck shell=bash
#
# install/configure-kali.sh — configure the Kali rootfs (APT, packages, user, fstab,
# network, services). This is the Debian/Kali equivalent of the reference's `pacman`
# chroot step. We DO use APT/dpkg; we do NOT use pacman; we DO hold any linux-image
# package so `apt` never installs or replaces the ChromeOS kernel.

# kt_chroot_run <mnt> -- <cmd...>  — run a command inside an isolated chroot.
kt_chroot_run() {
  local M="$1"; shift
  [[ "$1" == -- ]] && shift
  unshare --mount --pid --fork --propagation private bash -c '
    set -e
    M="'"$M"'"; shift
    mount -t proc proc "$M/proc"
    for x in sys sysrq-trigger; do
      mount --bind "$M/proc/$x" "$M/proc/$x"
      mount -o remount,bind,ro "$M/proc/$x"
    done
    mount --rbind /sys "$M/sys"; mount -o remount,bind,ro "$M/sys" 2>/dev/null || true
    mount --rbind /dev "$M/dev"
    mount -t tmpfs tmpfs "$M/tmp"
    exec chroot "$M" /usr/bin/env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/bin:/sbin:/bin \
      HOME=/root TERM=dumb LANG=C.UTF-8 DEBIAN_FRONTEND=noninteractive "$@"
  ' _ "$@"
}

# kt_kali_apt_sources <mnt>
kt_kali_apt_sources() {
  local mnt="$1"
  mkdir -p "$mnt/etc/apt"
  cat > "$mnt/etc/apt/sources.list" <<'EOF'
deb https://kali.download/kali kali-rolling main contrib non-free non-free-firmware
EOF
  # Use the Kali archive keyring; debootstrap may have placed a minimal one.
  mkdir -p "$mnt/etc/apt/keyrings" "$mnt/etc/apt/sources.list.d"
  cat > "$mnt/etc/apt/sources.list.d/kali.list" <<'EOF'
deb [signed-by=/usr/share/keyrings/kali-archive-keyring.gpg] https://kali.download/kali kali-rolling main contrib non-free non-free-firmware
EOF
  # Hold the kernel: the real kernel is the signed ChromeOS one; never let APT install one.
  mkdir -p "$mnt/etc/apt/preferences.d"
  cat > "$mnt/etc/apt/preferences.d/99-kali-tarkin-no-kernel" <<'EOF'
Package: linux-image-* linux-headers-* linux-kbuild-* linux-libc-dev*
Pin: release *
Pin-Priority: -1
EOF
}

# kt_kali_apt_tune <mnt>
kt_kali_apt_tune() {
  local mnt="$1"
  mkdir -p "$mnt/etc/apt/apt.conf.d"
  cat > "$mnt/etc/apt/apt.conf.d/99-kali-tarkin" <<'EOF'
APT::Install-Recommends "false";
APT::AutoRemove::SuggestsImportant "false";
Acquire::Retries "3";
// Security is never relaxed: do NOT add AllowInsecureRepositories here.
EOF
  # dpkg: keep our custom config files on upgrade.
  cat > "$mnt/etc/dpkg/dpkg.cfg.d/kali-tarkin" <<'EOF'
force-confdef
force-confold
EOF
}

# kt_install_kali_packages <mnt> <tmp_resolv>
# Performs apt-get update and installs the requested package set.
# $KALI_PROFILE is one of: minimal | desktop | security | full (default desktop+security).
kt_install_kali_packages() {
  local mnt="$1"
  local base=( systemd systemd-sysv sudo apt ca-certificates gnupg locales \
    keyboard-configuration console-setup kbd base-files bash coreutils util-linux \
    iproute2 isc-dhcp-client udev netbase wpasupplicant wireless-regdb iw \
    usbutils pciutils seatd cage foot dialog nano less usb-modeswitch \
    firmware-mediatek firmware-linux-free linux-firmware efibootmgr \
    pipewire pipewire-pulse wireplumber alsa-utils bluez network-manager \
    openssl curl wget net-tools rsync rsync )
  local gui=( kali-desktop-xfce xserver-xorg xserver-xorg-video-fbdev lightdm \
    lightdm-gtk-greeter kali-menu firefox-esr policykit-1 pavucontrol \
    xfce4-terminal gnome-themes-extra fonts-croscore )
  local tools=( kali-tools-top10 )
  local extra=()
  case "${KALI_PROFILE:-desktop}" in
    minimal) extra=() ;;
    desktop) extra=("${gui[@]}") ;;
    security) extra=("${tools[@]}") ;;
    full|*) extra=("${gui[@]}" "${tools[@]}") ;;
  esac
  echo "== Installing Kali packages (profile: ${KALI_PROFILE:-desktop})..."
  kt_chroot_run "$mnt" -- apt-get update -o Acquire::Retries=3 || return 1
  DEBIAN_FRONTEND=noninteractive kt_chroot_run "$mnt" -- apt-get install -y --no-install-recommends \
    "${base[@]}" "${extra[@]}" || return 1
  # Make sure the archive keyring is present (Kali ships one).
  DEBIAN_FRONTEND=noninteractive kt_chroot_run "$mnt" -- apt-get install -y --no-install-recommends \
    kali-archive-keyring 2>/dev/null || true
  return 0
}

# kt_create_kali_user <mnt> <user> <password>
kt_create_kali_user() {
  local mnt="$1" user="$2" pass="$3"
  echo "== Creating user '$user'..."
  if ! kt_chroot_run "$mnt" -- id -u "$user" >/dev/null 2>&1; then
    kt_chroot_run "$mnt" -- useradd -m -s /bin/bash -G sudo,audio,video,input,render,plugdev,netdev,wheel "$user" || return 1
  fi
  printf '%s:%s' "$user" "$pass" | kt_chroot_run "$mnt" -- chpasswd || return 1
  # Lock root (sudo is used instead). Kali's root may already be locked.
  kt_chroot_run "$mnt" -- passwd -l root >/dev/null 2>&1 || true
  return 0
}

# kt_kali_fstab <mnt> <root_partuuid>
kt_kali_fstab() {
  local mnt="$1" pu="$2"
  printf 'PARTUUID=%s / ext4 defaults,noatime,commit=120 0 1\n' "$pu" > "$mnt/etc/fstab"
  printf 'tmpfs /tmp tmpfs defaults,size=50%% 0 0\n' >> "$mnt/etc/fstab"
}

# kt_kali_hostname <mnt> <host>
kt_kali_hostname() { printf '%s\n' "${2:-kali-cm1406}" > "$1/etc/hostname"; }

# kt_kali_locale_keymap <mnt> <keymap>
kt_kali_locale_keymap() {
  local mnt="$1" km="${2:-us}"
  printf 'LANG=C.UTF-8\n' > "$mnt/etc/default/locale"
  kt_chroot_run "$mnt" -- bash -c "echo 'console-setup console-setup/charmap47 select UTF-8' | debconf-set-selections; \
    echo 'keyboard-configuration keyboard-configuration/layout select \"$km\"' | debconf-set-selections" 2>/dev/null || true
  cat > "$mnt/etc/default/keyboard" <<EOF
XKBMODEL="pc105"
XKBLAYOUT="$km"
XKBOPTIONS=""
EOF
}

# kt_kali_network <mnt> [ssid] [psk] [country]
# Configures systemd-networkd + wpa_supplicant for wlan0, optionally with a network.
kt_kali_network() {
  local mnt="$1" ssid="${2:-}" psk="${3:-}" country="${4:-}"
  mkdir -p "$mnt/etc/systemd/network"
  cat > "$mnt/etc/systemd/network/10-wlan.network" <<'EOF'
[Match]
Name=wlan0

[Network]
DHCP=yes
EOF
  if [[ -n "$ssid" ]]; then
    mkdir -p "$mnt/etc/wpa_supplicant"
    ( umask 077
      {
        echo "ctrl_interface=/run/wpa_supplicant"
        echo "update_config=1"
        [[ -z "$country" ]] || echo "country=$country"
        echo "network={"
        echo "  ssid=$(printf '%s' "$ssid" | od -An -tx1 -v | tr -d ' \n')"
        echo "  psk=\"$psk\""
        echo "  key_mgmt=WPA-PSK"
        echo "}"
      } > "$mnt/etc/wpa_supplicant/wpa_supplicant-wlan0.conf" )
    chmod 600 "$mnt/etc/wpa_supplicant/wpa_supplicant-wlan0.conf"
  fi
}

# kt_enable_kali_services <mnt> [desktop=0|1]
kt_enable_kali_services() {
  local mnt="$1" desktop="${2:-0}"
  local wants="$mnt/etc/systemd/system/multi-user.target.wants"
  mkdir -p "$wants" "$mnt/etc/systemd/system/timers.target.wants"
  local units=( systemd-networkd.service systemd-resolved.service systemd-timesyncd.service \
    seatd.service tarkin-console.service tarkin-bootcheck.service tarkin-bootlog.timer \
    tarkin-touchpad.service bluetooth.service )
  for u in "${units[@]}"; do
    if [[ -f "$mnt/usr/lib/systemd/system/$u" || -f "$mnt/etc/systemd/system/$u" ]]; then
      ln -sfn "/etc/systemd/system/$u" "$wants/$(basename "$u")" 2>/dev/null || \
      ln -sfn "/usr/lib/systemd/system/$u" "$wants/$(basename "$u")" 2>/dev/null || true
    fi
  done
  if [[ -f "$mnt/etc/systemd/system/wpa_supplicant@.service" ]]; then
    ln -sfn "/etc/systemd/system/wpa_supplicant@.service" "$wants/wpa_supplicant@wlan0.service" 2>/dev/null || true
  fi
  rm -f "$wants/ssh.service" "$wants/sshd.service"
  if (( desktop )); then
    if [[ -f "$mnt/etc/systemd/system/lightdm.service" ]]; then
      ln -sfn "/etc/systemd/system/lightdm.service" "$wants/lightdm.service" 2>/dev/null || true
    fi
    if [[ -f "$mnt/var/lib/kali-tarkin/firstboot.pending" ]]; then
      ln -sfn "/etc/systemd/system/tarkin-firstboot.service" "$wants/tarkin-firstboot.service" 2>/dev/null || true
    fi
  fi
}
