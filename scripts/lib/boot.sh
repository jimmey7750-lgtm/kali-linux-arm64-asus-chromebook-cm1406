#!/usr/bin/env bash
# shellcheck shell=bash
#
# scripts/lib/boot.sh — ChromeOS kernel extraction, re-signing and verification.
# ADAPTED FROM the reference installer's kernel handling and scripts/set-cmdline.sh.
# The ChromeOS kernel is re-signed with the ChromeOS developer keys via
# `futility vbutil_kernel --repack`. It is NEVER replaced by a Kali kernel.

# The cmdline the reference project uses (and that we keep). root=PARTUUID=%U/PARTNROFF=1
# makes the kernel find the ext4 root partition that immediately follows the kernel partition,
# whatever the device name is — robust against /dev/sdX vs /dev/nvme… differences.
KT_BASE_CMDLINE='console= loglevel=7 init=/sbin/init root=PARTUUID=%U/PARTNROFF=1 rootwait rw noinitrd net.ifnames=0 lsm=capability,landlock,yama,bpf cpuidle.governor=teo irqchip.gicv3_pseudo_nmi=1'

KERNEL_KEYBLOCK="/usr/share/vboot/devkeys/kernel.keyblock"
KERNEL_PRIVKEY="/usr/share/vboot/devkeys/kernel_data_key.vbprivk"

# kt_build_cmdline <mode>  -> prints the cmdline to sign.
#   mode: normal | debug | probe | same
#   'same' means "keep the stock cmdline" (do not pass --config at repack time).
kt_build_cmdline() {
  local mode="${1:-normal}" cmd="$KT_BASE_CMDLINE"
  case "$mode" in
    same)  printf '(unchanged stock command line)'; return ;;
    debug) printf '%s' "${cmd/rootwait/rootdelay=20} panic=5 ignore_loglevel" ;;
    probe) cmd="${cmd/rootwait/rootdelay=10}"; printf '%s' "${cmd/init=\/sbin\/init/init=\/bin\/false} panic=5 ignore_loglevel" ;;
    *)     printf '%s' "$cmd" ;;
  esac
}

# kt_kernel_repack <stock.bin> <out.bin> <cmdline-file|-> [flags]
# Re-signs the ChromeOS kernel blob. If cmdline-file is "-" the stock cmdline is kept.
kt_kernel_repack() {
  local stock="$1" out="$2" cmdfile="$3" flags="${4:-0}"
  [[ -s "$stock" ]] || { echo "kt_kernel_repack: missing stock kernel $stock" >&2; return 1; }
  [[ -f "$KERNEL_KEYBLOCK" && -f "$KERNEL_PRIVKEY" ]] || {
    echo "kt_kernel_repack: ChromeOS developer signing keys missing ($KERNEL_KEYBLOCK, $KERNEL_PRIVKEY)" >&2; return 1; }
  local cfg_args=()
  if [[ "$cmdfile" != "-" && -n "$cmdfile" ]]; then cfg_args=(--config "$cmdfile"); fi
  futility vbutil_kernel --repack "$out" --oldblob "$stock" \
    --keyblock "$KERNEL_KEYBLOCK" --signprivate "$KERNEL_PRIVKEY" \
    "${cfg_args[@]}" --flags "$flags" || return 1
  futility vbutil_kernel --verify "$out" >/dev/null || return 1
  return 0
}

# kt_kernel_size_ok <kernel.bin> <max_bytes>  -> 0 if within limit
kt_kernel_size_ok() {
  local sz max="${2:-$((64*1024*1024))}"
  sz="$(stat -c %s "$1" 2>/dev/null || echo 0)"
  (( sz > 0 && sz <= max ))
}

# kt_write_and_verify_kernel <kernel.bin> <part1>
# Writes the signed kernel to the kernel partition and reads it back to verify
# byte-for-byte, then re-checks the vboot signature.
kt_write_and_verify_kernel() {
  local bin="$1" part="$2" tmp ksize
  [[ -s "$bin" ]] || return 1
  ksize="$(stat -c %s "$bin")"
  dd if="$bin" of="$part" bs=1M conv=fsync status=none || return 1
  sync
  tmp="$(mktemp /tmp/kt-kern-rb.XXXXXX)"
  dd if="$part" of="$tmp" bs=1M count=$(( (ksize + 1048575) / 1048576 )) status=none
  head -c "$ksize" "$tmp" > "$tmp.trim"
  if [[ "$(sha256sum < "$tmp.trim" | awk '{print $1}')" != "$(sha256sum < "$bin" | awk '{print $1}')" ]]; then
    rm -f "$tmp" "$tmp.trim"; echo "kt_write_and_verify_kernel: read-back mismatch" >&2; return 1
  fi
  if ! futility vbutil_kernel --verify "$tmp.trim" >/dev/null 2>&1; then
    rm -f "$tmp" "$tmp.trim"; echo "kt_write_and_verify_kernel: kernel on partition does not verify" >&2; return 1
  fi
  rm -f "$tmp" "$tmp.trim"
  return 0
}

# kt_set_kernel_attrs <dev>  — mark the kernel partition successful / high priority
kt_set_kernel_attrs() {
  cgpt add -i 1 -S 1 -T 1 -P 15 "$1" >/dev/null 2>&1 || return 1
}

# kt_active_chromeos_kernel_part  -> prints the device path of the running ChromeOS kernel part
kt_active_chromeos_kernel_part() {
  local disk kern_num root
  disk="$(rootdev -s -d 2>/dev/null || true)"
  root="$(rootdev -s 2>/dev/null || true)"
  [[ -n "$disk" && -n "$root" ]] || return 1
  kern_num=$(( ${root##*[!0-9]} - 1 ))
  if [[ "$disk" =~ [0-9]$ ]]; then printf '%sp%d' "$disk" "$kern_num"; else printf '%s%d' "$disk" "$kern_num"; fi
}
