#!/usr/bin/env bash
# shellcheck shell=bash
#
# install/finalize.sh — install rootfs assets, write + verify the signed kernel,
# stage the first-boot setup, and print the success summary.

# kt_install_rootfs_assets <mnt> <repo_root> <keymap>
# Copies the rootfs/ tree (systemd units + tarkin-* runtime tools) onto the stick and
# fixes ownership/permissions. Mirrors the reference's "Installing Tarkin configuration".
kt_install_rootfs_assets() {
  local mnt="$1" repo="$2" km="${3:-us}"
  echo "== Installing Kali Tarkin configuration (rootfs assets)..."
  cp -R --no-preserve=ownership "$repo/rootfs/." "$mnt/" || return 1
  # fix ownership/permissions of the copied tree
  ( cd "$repo/rootfs" && find . -type f ) | while read -r f; do
    chown 0:0 "$mnt/$f"
    case "$f" in
      ./usr/local/bin/*|./usr/local/libexec/*) chmod 755 "$mnt/$f" ;;
      *) chmod 644 "$mnt/$f" ;;
    esac
  done
  ( cd "$repo/rootfs" && find . -type l ) | while read -r f; do chown -h 0:0 "$mnt/$f"; done

  # runtime helpers live under /usr/local/bin and /usr/local/libexec/tarkin
  mkdir -p "$mnt/usr/local/bin" "$mnt/usr/local/libexec/tarkin"
  chmod 755 "$mnt/usr/local/bin/tarkin-"* 2>/dev/null || true
  chmod 755 "$mnt/usr/local/bin/kali-tarkin-desktop" "$mnt/usr/local/bin/update-kali" 2>/dev/null || true
  find "$mnt/usr/local/libexec/tarkin" -type f -exec chmod 755 {} + 2>/dev/null || true

  # hardware adapters + desktop installers also live on the stick (runtime access)
  if [[ -d "$repo/hardware" ]]; then
    mkdir -p "$mnt/usr/local/libexec/tarkin/hardware"
    cp -R --no-preserve=ownership "$repo/hardware/." "$mnt/usr/local/libexec/tarkin/hardware/"
    find "$mnt/usr/local/libexec/tarkin/hardware" -type f -exec chmod 755 {} + 2>/dev/null || true
  fi
  if [[ -d "$repo/desktop" ]]; then
    mkdir -p "$mnt/usr/local/libexec/tarkin/desktop"
    cp -R --no-preserve=ownership "$repo/desktop/." "$mnt/usr/local/libexec/tarkin/desktop/"
    find "$mnt/usr/local/libexec/tarkin/desktop" -type f -exec chmod 755 {} + 2>/dev/null || true
  fi

  # stage the ChromeOS Mali blob for the experimental GPU desktop
  if [[ -x "$repo/hardware/gpu/libmali-stage.sh" ]]; then
    bash "$repo/hardware/gpu/libmali-stage.sh" "$mnt" || true
  fi

  # libinput touchpad defaults
  if [[ -f "$repo/hardware/touchpad/libinput-local.conf" ]]; then
    mkdir -p "$mnt/etc/X11/xorg.conf.d"
    install -m 644 "$repo/hardware/touchpad/libinput-local.conf" \
      "$mnt/etc/X11/xorg.conf.d/40-kali-tarkin-touchpad.conf"
  fi

  # console layout + session marker
  mkdir -p "$mnt/etc/tarkin"
  printf 'XKB_DEFAULT_LAYOUT=%s\nTARKIN_SESSION=terminal\nTARKIN_HYPR_RENDER=auto\n' "$km" > "$mnt/etc/tarkin/console.env"
  chmod 644 "$mnt/etc/tarkin/console.env"
  printf '%s\n' "$(cat "$repo/VERSION" 2>/dev/null || echo unknown)" > "$mnt/etc/tarkin/version"
  chmod 644 "$mnt/etc/tarkin/version"

  # enable lingering for the console user so /run/user/<uid> exists for cage
  mkdir -p "$mnt/var/lib/systemd/linger"; : > "$mnt/var/lib/systemd/linger/kali"
  mkdir -p "$mnt/var/log/journal"
  return 0
}

# kt_stage_firstboot <mnt> <desktop> <wm>
# Marks first-boot pending so the stick finishes GPU/audio/desktop setup at first boot.
kt_stage_firstboot() {
  local mnt="$1" desktop="${2:-1}" wm="${3:-none}"
  if (( desktop )); then
    mkdir -p "$mnt/var/lib/kali-tarkin"
    date -u +%FT%TZ > "$mnt/var/lib/kali-tarkin/firstboot.pending"
    rm -f "$mnt/var/lib/kali-tarkin/firstboot.failed" "$mnt/var/lib/kali-tarkin/firstboot.reason" "$mnt/var/lib/kali-tarkin/firstboot.attempts"
    if [[ "$wm" != none ]]; then
      printf 'FIRSTBOOT_WM=%s\n' "$wm" > "$mnt/etc/tarkin/firstboot.conf"
      chmod 644 "$mnt/etc/tarkin/firstboot.conf"
    fi
  fi
}

# kt_finalize_write_kernel <dev> <part1> <kernel.bin>
kt_finalize_write_kernel() {
  local dev="$1" part1="$2" bin="$3"
  echo "== Writing the signed kernel to $part1..."
  kt_write_and_verify_kernel "$bin" "$part1" || return 1
  kt_set_kernel_attrs "$dev" || return 1
  echo "== Kernel on $part1: written and verified."
  return 0
}

# kt_print_success <dev> <wm> <desktop> <version>
kt_print_success() {
  local dev="$1" wm="${2:-none}" desktop="${3:-1}" ver="$4"
  local fb
  if (( desktop )); then
    case "$wm" in
      hyprland) fb="Then, by itself (needs Wi-Fi): the Mali GPU stack, audio and Hyprland install, then the machine restarts into Hyprland." ;;
      xfce)     fb="Then XFCE starts at boot. Log in as 'kali' with the password you chose." ;;
      *)        fb="Then, by itself (needs Wi-Fi): the base setup finishes. Choose a desktop later with: sudo kali-tarkin-desktop" ;;
    esac
  else
    fb="Terminal only. Optional desktop later: sudo kali-tarkin-desktop"
  fi
  cat <<EOF

==========================================================
[+] USB/SSD written: $dev   (Kali Tarkin v$ver)

Boot it:
 1. Leave the support connected and power the Chromebook off, then on.
 2. At the "OS verification is OFF" screen press Ctrl+U
    (or pick "Boot from external disk").
 3. Wait 1-2 minutes: a terminal (or login) appears.
 $fb

Your user is 'kali' (sudo). Root login is locked. Wi-Fi: sudo tarkin-wifi "Network".
If it stays black for 3 minutes: power off, then  sudo bash scripts/check-usb.sh  in ChromeOS.
To update Kali later:  sudo update-kali  (kernel is held; your boot stays intact).
==========================================================

EOF
}
