#!/usr/bin/env bash
# shellcheck shell=bash
#
# scripts/lib/security.sh — cryptographic verification and safe extraction.
# ADAPTED IN SPIRIT FROM the reference installer's get_rootfs() checksum/signature logic.
# Every download in Kali Tarkin is verified; nothing is installed over an insecure channel
# without an explicit, opt-in, loudly-logged escape hatch.

# kt_sha256_verify <file> <expected-hex>  -> 0 if matches, 1 otherwise
kt_sha256_verify() {
  local file="$1" expected="$2" got
  [[ -s "$file" ]] || return 1
  got="$(sha256sum "$file" 2>/dev/null | awk '{print $1}')"
  [[ -n "$got" && "${got,,}" == "${expected,,}" ]]
}

# kt_sha256_file <file>  -> prints the sha256 hex (empty on error)
kt_sha256_file() { sha256sum "$1" 2>/dev/null | awk '{print $1}'; }

# kt_gpg_verify_detached <file> <sig> [keyring-or-homedir]
# Verifies a detached GPG signature against the file. Returns 0 on VALIDSIG.
kt_gpg_verify_detached() {
  local file="$1" sig="$2" extra="${3:-}" gh rc status
  [[ -s "$file" && -s "$sig" ]] || return 2
  command -v gpg >/dev/null 2>&1 || return 2
  gh="$(mktemp -d "${TMPDIR:-/tmp}/kt-gpg.XXXXXX")"; chmod 700 "$gh"
  if [[ -n "$extra" && -d "$extra" ]]; then gh="$extra"; fi
  status="$(gpg --homedir "$gh" --batch --status-fd 1 --verify "$sig" "$file" 2>/dev/null)" || rc=$?
  rm -rf -- "$gh" 2>/dev/null || true
  if [[ -n "$rc" ]]; then return 1; fi
  grep -q '^\[GNUPG:\] VALIDSIG ' <<<"$status"
}

# kt_safe_untar <archive> <dest-dir>  -- extract a tarball defensively.
# Rejects archives that would escape the destination (path traversal / absolute paths).
kt_safe_untar() {
  local archive="$1" dest="$2" entry bad=0
  [[ -f "$archive" ]] || { echo "kt_safe_untar: missing archive $archive" >&2; return 1; }
  [[ -d "$dest" ]] || mkdir -p "$dest" || return 1
  # enumerate members; bail on absolute or '..' paths
  while IFS= read -r entry; do
    case "$entry" in
      /*|./*|../*|*/../*|*/..) echo "kt_safe_untar: unsafe member path rejected: $entry" >&2; bad=1; break ;;
    esac
  done < <(tar -tf "$archive" 2>/dev/null | sed 's#^\./##')
  (( bad )) && return 1
  tar -xpf "$archive" -C "$dest" --no-same-owner --no-same-permissions
}

# kt_verify_http_url <url>  -- sanity check before downloading (no http unless opted in)
kt_require_https() {
  local url="$1"
  [[ "$url" == https://* ]] && return 0
  if [[ "${KT_ALLOW_INSECURE_HTTP:-0}" == 1 ]]; then
    kt_warn "Downloading over plain HTTP (KT_ALLOW_INSECURE_HTTP=1). The archive's authenticity cannot be proven by a co-located checksum."
    return 0
  fi
  echo "Refusing plain-HTTP download (no verifiable signature): $url" >&2
  echo "Use HTTPS or set KT_ALLOW_INSECURE_HTTP=1 to accept the risk." >&2
  return 1
}

# kt_check_apt_integrity_preserved  -- guard against accidental signature disabling.
kt_assert_apt_secure() {
  local f
  for f in /etc/apt/apt.conf /etc/apt/apt.conf.d/*; do
    [[ -f "$f" ]] || continue
    if grep -rqs 'AllowInsecureRepositories\s*"true"\|AllowDowngradeToInsecureRepositories\s*"true"' "$f" 2>/dev/null; then
      echo "Refusing: insecure APT repository settings found in $f" >&2
      return 1
    fi
  done
  return 0
}
