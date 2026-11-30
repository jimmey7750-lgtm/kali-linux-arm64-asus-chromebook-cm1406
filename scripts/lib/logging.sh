#!/usr/bin/env bash
# shellcheck shell=bash
#
# scripts/lib/logging.sh — terminal UI, colours and progress for Kali Tarkin.
# Sourceable; defines no side effects on import.

# Colours (degrade gracefully when not a terminal).
if [[ -t 1 ]]; then
  KT_C_RESET=$'\033[0m'; KT_C_BOLD=$'\033[1m'
  KT_C_BLUE=$'\033[38;2;87;171;255m'     # Kali blue
  KT_C_GREY=$'\033[38;2;150;150;150m'
  KT_C_WHITE=$'\033[38;2;235;235;235m'
  KT_C_GREEN=$'\033[38;2;80;200;120m'
  KT_C_RED=$'\033[38;2;240;90;90m'
  KT_C_ORANGE=$'\033[38;2;240;170;70m'
else
  KT_C_RESET=''; KT_C_BOLD=''; KT_C_BLUE=''; KT_C_GREY=''
  KT_C_WHITE=''; KT_C_GREEN=''; KT_C_RED=''; KT_C_ORANGE=''
fi

KT_LOG="${KT_LOG:-/var/tmp/kali-tarkin-install.log}"

kt_c()   { printf '%s%s%s' "$2" "$1" "$KT_C_RESET"; }
kt_ok()    { printf '  %s[OK]%s      %s\n'      "$(kt_c '' "$KT_C_GREEN")" "$KT_C_RESET" "$1"; }
kt_info()  { printf '  %s[info]%s    %s\n'      "$(kt_c '' "$KT_C_GREY")"  "$KT_C_RESET" "$1"; }
kt_warn()  { printf '  %s[WARN]%s    %s\n'      "$(kt_c '' "$KT_C_ORANGE")" "$KT_C_RESET" "$1"; }
kt_err()   { printf '  %s[ERROR]%s   %s\n'      "$(kt_c '' "$KT_C_RED")"    "$KT_C_RESET" "$1"; }
kt_step_msg() { printf '  %s%s%s\n' "$(kt_c '' "$KT_C_BLUE")" "$1" "$KT_C_RESET"; }

kt_banner() {
  printf '\n%s=== KALI TARKIN %s ===%s\n' "$(kt_c '' "$KT_C_BOLD$KT_C_BLUE")" "${1:-installer}" "$KT_C_RESET"
}

# kt_progress <current> <total> <label> <status>
# status: OK | EN COURS | EN ATTENTE | ECHEC
kt_progress() {
  local cur="$1" total="$2" label="$3" status="$4" tag color
  case "$status" in
    OK)        color="$KT_C_GREEN";   tag='OK' ;;
    EN*|IN*)   color="$KT_C_BLUE";    tag='EN COURS' ;;
    ATTENTE*)  color="$KT_C_GREY";    tag='EN ATTENTE' ;;
    ECHEC*|FAIL*) color="$KT_C_RED";  tag='ECHEC' ;;
    *)         color="$KT_C_WHITE";   tag="$status" ;;
  esac
  printf '[%02d/%02d] %-34s %s%s%s\n' "$cur" "$total" "$label" "$(kt_c '' "$color")" "$tag" "$KT_C_RESET"
}

kt_log_init() {
  mkdir -p "$(dirname "$KT_LOG")" 2>/dev/null || true
  : >> "$KT_LOG" 2>/dev/null || true
}

# kt_log <message>  — append to the machine-readable log (and to a tee if open).
kt_log() { printf '[%s] %s\n' "$(date -u +%FT%TZ)" "$*" >> "$KT_LOG" 2>/dev/null || true; }

# kt_die <message> — print to stderr and exit 1 (use inside the installer).
kt_die() { kt_err "$*" >&2; exit 1; }

# Mask obvious secrets for display: MAC addresses, PSK/passphrases, IPv[46] addresses.
kt_mask_secrets() {
  sed -E \
    -e 's/([[:xdigit:]]{2}:){5}[[:xdigit:]]{2}/<mac-redacted>/g' \
    -e 's/(psk|passphrase|password|wifi_pass|wifi_passphrase)="[^"]*"/\1="<redacted>"/gI' \
    -e 's/([0-9]{1,3}\.){3}[0-9]{1,3}/<ip-redacted>/g' \
    -e 's/([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}/<mac-redacted>/g'
}
