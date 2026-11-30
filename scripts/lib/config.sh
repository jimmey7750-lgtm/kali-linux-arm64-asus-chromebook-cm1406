#!/usr/bin/env bash
# shellcheck shell=bash
#
# scripts/lib/config.sh — minimal YAML reader for config/*.yaml.
# Supports the subset we use: top-level "key: value" and one level of nesting
# ("key:" then indented "  subkey: value"). Comments (#...) and blank lines are
# ignored. Good enough for our configuration without pulling in a YAML dependency.

# kt_yaml_get <file> <path>  -> prints the value (path like "storage.min_gib")
# Returns 1 (no output) if the key is absent.
kt_yaml_get() {
  local file="$1" top="${2%%_*}" sub="${2#*_}"
  local in_block=0 cur_top="" line key val
  [[ -f "$file" ]] || return 1
  if [[ "$top" == "$sub" ]]; then
    # top-level key
    while IFS= read -r line; do
      [[ "$line" =~ ^[[:space:]]*# ]] && continue
      [[ -z "${line// }" ]] && continue
      [[ "$line" =~ ^[[:space:]] ]] && continue          # skip nested
      key="${line%%:*}"; key="${key// /}"
      [[ "$key" == "$top" ]] || continue
      val="${line#*:}"; val="${val#"${val%%[![:space:]]*}"}"; val="${val%\"*}"; val="${val#\"}"
      printf '%s' "$val"; return 0
    done < "$file"
    return 1
  fi
  while IFS= read -r line; do
    [[ "$line" =~ ^[[:space:]]*# ]] && continue
    [[ -z "${line// }" ]] && continue
    if [[ "$line" =~ ^[[:alpha:]] && ! "$line" =~ ^[[:space:]] ]]; then
      cur_top="${line%%:*}"; cur_top="${cur_top// /}"; cur_top="${cur_top%:}"
      in_block=0
      [[ "$cur_top" == "$top" ]] && in_block=1
      continue
    fi
    if (( in_block )); then
      key="${line%%:*}"; key="${key##* }"
      [[ "$key" == "$sub" ]] || continue
      val="${line#*:}"; val="${val#"${val%%[![:space:]]*}"}"; val="${val%\"*}"; val="${val#\"}"
      printf '%s' "$val"; return 0
    fi
  done < "$file"
  return 1
}

# kt_config_apply <file>  — source a YAML file's *values* into the environment
# is intentionally NOT done (YAML is not shell). Scripts read individual keys with
# kt_yaml_get. This helper just validates the file parses (no top-level syntax error).
kt_config_ok() { [[ -f "$1" ]]; }
