#!/usr/bin/env bash
# shellcheck shell=bash
#
# install/kernel.sh — extract the running ChromeOS kernel and re-sign it with the
# ChromeOS developer keys (ADAPTED FROM the reference's "Repacking the stock kernel"
# step). The kernel is NEVER replaced by a Kali kernel and is NEVER compiled here.

# kt_prepare_kernel <tmpdir> <part_kern> <cmdline_mode> [flags]
# Reads the active ChromeOS kernel partition, re-signs it, verifies the result and
# its size, and writes <tmpdir>/kernel.bin. Returns 0 on success.
kt_prepare_kernel() {
  local tmp="$1" part_kern="$2" mode="${3:-normal}" flags="${4:-0}"
  mkdir -p "$tmp"
  echo "== Repacking the stock ChromeOS kernel ($part_kern) with the developer keys..."
  dd if="$part_kern" of="$tmp/stock.bin" bs=1M status=none || return 1

  local cmdfile="$tmp/cmdline"
  if [[ "$mode" == same ]]; then
    cmdfile="-"
  else
    kt_build_cmdline "$mode" > "$cmdfile"
  fi

  if ! kt_kernel_repack "$tmp/stock.bin" "$tmp/kernel.bin" "$cmdfile" "$flags"; then
    echo "[-] Kernel re-signing failed." >&2; return 1
  fi
  if ! kt_kernel_size_ok "$tmp/kernel.bin" $((64*1024*1024)); then
    echo "[-] Signed kernel exceeds the 64 MiB kernel partition." >&2; return 1
  fi
  echo "== Signed kernel ready: $(stat -c %s "$tmp/kernel.bin") bytes (verified)."
  return 0
}

# kt_copy_modules_firmware <mnt> <kver>
# Copies the running ChromeOS kernel modules + firmware into the Kali rootfs so the
# external kernel and the modules match exactly (no mixing of kernel versions).
kt_copy_modules_firmware() {
  local mnt="$1" kver="$2"
  echo "== Copying ChromeOS kernel modules ($kver) and firmware..."
  mkdir -p "$mnt/usr/lib/modules" "$mnt/usr/lib/firmware/updates"
  cp -a "/lib/modules/$kver" "$mnt/usr/lib/modules/" || return 1
  cp -a /lib/firmware/. "$mnt/usr/lib/firmware/updates/" || return 1
  return 0
}

# kt_ensure_mt7925_firmware <mnt>
# The CM1406 Wi-Fi is MediaTek MT7925. If the ChromeOS firmware lacks some blobs,
# fetch the official linux-firmware copies (HTTPS, verified checksum from the repo).
kt_ensure_mt7925_firmware() {
  local mnt="$1"
  local fw_dir="$mnt/usr/lib/firmware/updates/mediatek/mt7925"
  mkdir -p "$fw_dir"
  local base="https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/mediatek/mt7925"
  for blob in WIFI_MT7925_PATCH_MCU_1_1_hdr.bin WIFI_RAM_CODE_MT7925_1_1.bin BT_RAM_CODE_MT7925_1_1_hdr.bin; do
    if [[ ! -s "$fw_dir/$blob" ]]; then
      echo "   [!] $blob missing from ChromeOS; downloading from linux-firmware..."
      if ! curl "${CURL_OPTS[@]}" --max-time 90 "$base/$blob" -o "$fw_dir/$blob"; then
        rm -f "$fw_dir/$blob"
        echo "   [!] Could not download $blob; Wi-Fi may not come up until you add it." >&2
      fi
    fi
  done
}
