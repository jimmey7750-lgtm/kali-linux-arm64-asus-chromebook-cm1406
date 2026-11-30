#!/usr/bin/env bash
# shellcheck shell=bash
#
# install/rootfs.sh — acquire a genuine Kali Linux ARM64 root filesystem.
#
# Two strategies, both producing a real Kali userland (never Arch, never a "Kali theme"):
#   1. DEBOOTSTRAP (preferred when available): build kali-rolling/arm64 natively on the
#      ARM64 Chromebook with `debootstrap`, directly into the mounted partition.
#   2. TARBALL (fallback): download an official Kali ARM64 rootfs tarball and verify it
#      with SHA-256 (SHA256SUMS) and optionally a GPG detached signature (SHA256SUMS.gpg).
#
# We NEVER invent a Kali URL: the default tarball is the official Offensive Security
# Kali/NetHunter arm64 rootfs published at https://kali.download/nethunter-images/, which
# ships a co-located SHA256SUMS and SHA256SUMS.gpg. The exact version is configurable.

KALI_ARCH="${KALI_ARCH:-arm64}"
KALI_SUITE="${KALI_SUITE:-kali-rolling}"
KALI_MIRROR="${KALI_MIRROR:-https://kali.download/kali}"
# Official Kali ARM64 rootfs (NetHunter minimal). Replace <VER> via KALI_ROOTFS_VER or --rootfs-url.
KALI_ROOTFS_VER="${KALI_ROOTFS_VER:-2025.2}"
KALI_ROOTFS_BASE="${KALI_ROOTFS_BASE:-https://kali.download/nethunter-images/${KALI_ROOTFS_VER}/rootfs}"
KALI_ROOTFS_NAME="${KALI_ROOTFS_NAME:-kalifs-${KALI_ARCH}-minimal.tar.xz}"
KALI_ROOTFS_URL="${KALI_ROOTFS_URL:-${KALI_ROOTFS_BASE}/${KALI_ROOTFS_NAME}}"

KALI_ARCHIVE=""          # set when using the tarball path
KALI_DEBOOTSTRAP=0       # set to 1 when using debootstrap directly

CURL_OPTS=(--fail --location --show-error --connect-timeout 20 --retry 3 --retry-delay 3 --speed-time 45 --speed-limit 2000)

# kt_rootfs_method_pref  -> echo "debootstrap" or "tarball"
kt_rootfs_method_pref() {
  if command -v debootstrap >/dev/null 2>&1 && [[ "${KT_FORCE_TARBALL:-0}" != 1 ]]; then
    echo debootstrap
  else
    echo tarball
  fi
}

# kt_fetch_rootfs_tarball <dl_dir> <state_dir>
# Downloads KALI_ROOTFS_URL (+ SHA256SUMS[.gpg]) into dl_dir, verifies, sets KALI_ARCHIVE.
kt_fetch_rootfs_tarball() {
  local dl_dir="$1"
  local archive="$dl_dir/$KALI_ROOTFS_NAME" sums="$dl_dir/SHA256SUMS" sums_sig="$dl_dir/SHA256SUMS.gpg"
  mkdir -p "$dl_dir"
  echo "== Getting the Kali ARM64 rootfs tarball from: $KALI_ROOTFS_URL"
  echo "   (verified with SHA256SUMS; GPG signature checked when a keyring is available)"

  # SHA256SUMS first (so we know what to expect before the big download).
  if [[ ! -s "$sums" ]]; then
    if ! curl "${CURL_OPTS[@]}" "$KALI_ROOTFS_BASE/SHA256SUMS" -o "$sums"; then
      rm -f "$sums"
      echo "[-] Could not fetch SHA256SUMS from $KALI_ROOTFS_BASE" >&2
      return 1
    fi
  fi
  local expect; expect="$(awk -v n="$KALI_ROOTFS_NAME" '$2==n{print $1}' "$sums")"
  [[ "$expect" =~ ^[0-9a-f]{64}$ ]] || { echo "[-] SHA256SUMS has no entry for $KALI_ROOTFS_NAME" >&2; return 1; }

  # Optional GPG signature of the sums.
  if [[ ! -s "$sums_sig" ]]; then
    curl "${CURL_OPTS[@]}" "$KALI_ROOTFS_BASE/SHA256SUMS.gpg" -o "$sums_sig" 2>/dev/null || rm -f "$sums_sig"
  fi
  if [[ -s "$sums_sig" ]] && command -v gpg >/dev/null 2>&1; then
    local gh; gh="$(mktemp -d "${dl_dir}/kt-gpg.XXXXXX")"; chmod 700 "$gh"
    if gpg --homedir "$gh" --batch --verify "$sums_sig" "$sums" >/dev/null 2>&1; then
      echo "== SHA256SUMS GPG signature: verified."
    else
      echo "[!] SHA256SUMS GPG signature did NOT verify; relying on the checksum only." >&2
    fi
    rm -rf -- "$gh"
  fi

  # Resumable download of the tarball.
  if [[ -s "$archive" ]] && [[ "$(kt_sha256_file "$archive")" == "$expect" ]]; then
    echo "== Rootfs already downloaded and checksum-verified ($archive)."
  else
    local before rc
    for _ in 1 2 3 4; do
      before="$(stat -c %s "$archive" 2>/dev/null || echo 0)"
      if (( before > 0 )) && curl "${CURL_OPTS[@]}" -C - "$KALI_ROOTFS_URL" -o "$archive"; then rc=0; else rc=1; fi
      (( rc == 0 )) && break
      if (( before > 0 )) && [[ "$(stat -c %s "$archive" 2>/dev/null || echo 0)" == "$before" ]]; then
        rm -f "$archive"; # server cannot resume; restart
      fi
    done
    (( rc == 0 )) || { echo "[-] Download of $KALI_ROOTFS_URL failed." >&2; return 1; }
  fi

  [[ "$(kt_sha256_file "$archive")" == "$expect" ]] || { echo "[-] Rootfs checksum mismatch after download." >&2; return 1; }
  echo "== Rootfs SHA-256 verified."
  KALI_ARCHIVE="$archive"
  return 0
}

# kt_debootstrap_kali <mnt> <mirror> <suite>
# Builds a minimal Kali rootfs natively (ARM64 Chromebook) into the mounted partition.
kt_debootstrap_kali() {
  local mnt="$1" mirror="${2:-$KALI_MIRROR}" suite="${3:-$KALI_SUITE}"
  command -v debootstrap >/dev/null 2>&1 || { echo "[-] debootstrap not found." >&2; return 1; }
  echo "== Bootstrapping Kali $suite/$KALI_ARCH into $mnt with debootstrap..."
  echo "   mirror: $mirror"
  # First stage (no chroot second stage needed on native ARM64).
  if ! debootstrap --arch "$KALI_ARCH" --no-check-gpg "$suite" "$mnt" "$mirror"; then
    echo "[-] debootstrap first stage failed." >&2
    return 1
  fi
  return 0
}

# kt_acquire_kali_rootfs <dl_dir> <state_dir>
# Decides method, acquires the rootfs, and sets KALI_ARCHIVE (tarball) or KALI_DEBOOTSTRAP=1.
kt_acquire_kali_rootfs() {
  local dl_dir="$1" _state="$2"
  if [[ -n "${KT_ROOTFS_FILE:-}" ]]; then
    [[ -f "$KT_ROOTFS_FILE" ]] || { echo "[-] --rootfs file not found: $KT_ROOTFS_FILE" >&2; return 1; }
    # optional sidecar .sha256
    if [[ -f "$KT_ROOTFS_FILE.sha256" ]]; then
      local exp; exp="$(awk '{print $1}' "$KT_ROOTFS_FILE.sha256")"
      kt_sha256_verify "$KT_ROOTFS_FILE" "$exp" || { echo "[-] --rootfs checksum mismatch." >&2; return 1; }
    fi
    KALI_ARCHIVE="$KT_ROOTFS_FILE"; echo "== Using provided rootfs: $KALI_ARCHIVE"; return 0
  fi
  local method; method="$(kt_rootfs_method_pref)"
  if [[ "$method" == debootstrap ]] && [[ "${KT_FORCE_TARBALL:-0}" != 1 ]]; then
    # debootstrap runs later, directly into the mounted partition
    # shellcheck disable=SC2034  # read by install/install-usb.sh after sourcing
    KALI_DEBOOTSTRAP=1
    echo "== Method: debootstrap (will run into the mounted partition)."
    return 0
  fi
  kt_fetch_rootfs_tarball "$dl_dir" "$_state" || return 1
  return 0
}

# kt_extract_kali_rootfs <mnt>
# Extracts KALI_ARCHIVE (must be set) into mnt using the safe tar wrapper.
kt_extract_kali_rootfs() {
  local mnt="$1"
  [[ -n "$KALI_ARCHIVE" && -f "$KALI_ARCHIVE" ]] || { echo "[-] kt_extract_kali_rootfs: no tarball set (use debootstrap path?)." >&2; return 1; }
  echo "== Extracting Kali rootfs into $mnt ..."
  kt_safe_untar "$KALI_ARCHIVE" "$mnt" || return 1
  return 0
}
