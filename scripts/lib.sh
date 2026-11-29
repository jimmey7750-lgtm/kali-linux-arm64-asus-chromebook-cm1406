#!/usr/bin/env bash
# =============================================================================
# lib.sh — bibliothèque commune du projet kali-cm1406
#
# Règles du projet :
#   - aucune commande destructive exécutée par défaut ;
#   - toute opération destructrice passe par run() et est bloquée en mode
#     simulation (KALI_DRY_RUN=1, valeur par défaut des modes dangereux) ;
#   - Crostini n'a JAMAIS le droit d'écrire sur l'eMMC interne ;
#   - chaque action est journalisée dans logs/.
# =============================================================================
# shellcheck shell=bash

# --- Racine du projet ---------------------------------------------------------
if [[ -z "${KALI_PROJ_ROOT:-}" ]]; then
  KALI_PROJ_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fi
export KALI_PROJ_ROOT

LOG_DIR="$KALI_PROJ_ROOT/logs"
OUT_DIR="$KALI_PROJ_ROOT/output"
STATE_DIR="$KALI_PROJ_ROOT/.state"
BACKUP_DIR="$KALI_PROJ_ROOT/build/backups"
mkdir -p "$LOG_DIR" "$OUT_DIR" "$STATE_DIR" "$BACKUP_DIR" 2>/dev/null || true

KALI_TS="$(date +%Y%m%d-%H%M%S)"
KALI_SCRIPT_NAME="$(basename "${0:-lib}")"
KALI_LOG="$LOG_DIR/${KALI_SCRIPT_NAME%.sh}-${KALI_TS}.log"

# Mode simulation par défaut pour toute écriture : les scripts destructeurs
# doivent explicitement passer DRY_RUN=0 après toutes leurs gardes-fous.
KALI_DRY_RUN="${KALI_DRY_RUN:-1}"

# --- Journalisation -----------------------------------------------------------
_log_line() {
  local lvl="$1"; shift
  printf '[%s] [%s] [%s] %s\n' "$(date +%F_%T)" "$lvl" "$KALI_SCRIPT_NAME" "$*" \
    | tee -a "$KALI_LOG" >&2
}
info() { _log_line INFO "$@"; }
ok()   { _log_line OK   "$@"; }
warn() { _log_line WARN "$@"; }
err()  { _log_line ERR  "$@"; }
die()  { err "FATAL: $*"; exit "${2:-1}"; }

# --- Gestion d'erreurs centralisée --------------------------------------------
kali_trap() {
  local rc=$?
  err "Échec (ligne ${BASH_LINENO[0]:-?}) code $rc — journal : $KALI_LOG"
}
trap 'kali_trap' ERR

# --- Exécution contrôlée ------------------------------------------------------
# run <desc> <cmd...>  — exécute une commande potentiellement modifiante.
# En simulation, la commande est affichée et non exécutée.
run() {
  local desc="$1"; shift
  if [[ "$KALI_DRY_RUN" == "1" ]]; then
    warn "[SIMULATION] $desc — commande non exécutée : $*"
    return 0
  fi
  info "$desc : $*"
  "$@"
}

# --- Privilèges et confirmations ----------------------------------------------
require_root() {
  [[ $EUID -eq 0 ]] || die "À exécuter en root (sudo) — l'opération en cours modifie le système."
}

# confirm <phrase-attendue> <invitation> — l'utilisateur doit retaper exactement
# la phrase. Une simple touche Entrée ou 'o' ne suffit jamais pour une opération
# irréversible.
confirm() {
  local expected="$1" prompt="${2:-Tapez la phrase de confirmation}"
  if [[ -n "${KALI_NON_INTERACTIVE:-}" ]]; then
    die "Mode non interactif : confirmation humaine requise, opération refusée."
  fi
  read -r -p "$prompt [« $expected »] : " ans
  [[ "$ans" == "$expected" ]] || die "Confirmation incorrecte — opération annulée."
  ok "Confirmation humaine reçue."
}

# --- Détection d'environnement ------------------------------------------------
# Retourne : crostini | chromeos-vt2 | chromeos | native-arm64 | native-x86 | unknown
detect_environment() {
  # 1) Conteneur Crostini : LXC + kernel guest terminà/crosvm
  local virt=""
  if command -v systemd-detect-virt >/dev/null 2>&1; then
    virt="$(systemd-detect-virt -c 2>/dev/null || true)"
  fi
  if [[ "$virt" == "lxc" ]]; then
    echo "crostini"; return 0
  fi
  # 2) ChromeOS hôte : crossystem disponible
  if command -v crossystem >/dev/null 2>&1 && crossystem mainfw_type >/dev/null 2>&1; then
    if [[ -n "${KALI_FORCE_VT2:-}" ]] || [[ "${EUID:-1}" -eq 0 ]]; then
      echo "chromeos-vt2"; return 0
    fi
    echo "chromeos"; return 0
  fi
  # 3) Machine classique
  local m
  m="$(uname -m 2>/dev/null || echo unknown)"
  case "$m" in
    aarch64) echo "native-arm64" ;;
    x86_64)  echo "native-x86"   ;;
    *)       echo "unknown"      ;;
  esac
}

# Refus immédiat de toute écriture depuis Crostini (l'eMMC n'y est même pas
# visible, mais le garde-fou reste obligatoire).
assert_not_crostini_for_writes() {
  local env
  env="$(detect_environment)"
  [[ "$env" != "crostini" ]] || die "Crostini détecté : AUCUNE opération destructrice n'est autorisée ici. Utilisez VT2/dev-mode (Ctrl+Alt+Refresh)."
}

# --- Outils -------------------------------------------------------------------
require_tools() {
  local missing=()
  local t
  for t in "$@"; do
    command -v "$t" >/dev/null 2>&1 || missing+=("$t")
  done
  if ((${#missing[@]})); then
    err "Outils absents : ${missing[*]} — statut de l'étape : BLOCKED."
    return 1
  fi
  return 0
}

# --- Empreintes ---------------------------------------------------------------
# verify_sum <fichier> <fichier-de-sommes> — sha256 (SUMS) ou sha512 (.sha512sum)
verify_sum() {
  local file="$1" sums="$2"
  [[ -f "$file" && -f "$sums" ]] || { err "Fichier ou sommes absents."; return 1; }
  if grep -qi "$(basename "$file")" "$sums" && head -1 "$sums" | grep -qE '^[0-9a-f]{128}'; then
    (cd "$(dirname "$file")" && sha512sum -c "$(basename "$sums")")
  else
    (cd "$(dirname "$file")" && sha256sum -c "$sums")
  fi
}

# Masquage des identifiants dans les rapports (MAC, UUID, HWID, numéro de série)
mask_identifiers() {
  sed -E \
    -e 's/([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}/XX:XX:XX:XX:XX:XX/g' \
    -e 's/\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b/XXXX-UUID-XXXX/g'
}

# --- Verrouillage du mode interne ---------------------------------------------
INTERNAL_GATE="$STATE_DIR/unlock-internal"
internal_is_unlocked() {
  [[ -f "$INTERNAL_GATE" ]] && grep -q "UNLOCKED" "$INTERNAL_GATE"
}
internal_gate_status() {
  if internal_is_unlocked; then echo "DEVERROUILLE ($(cat "$INTERNAL_GATE" | tr '\n' ' '))"; else echo "VERROUILLE"; fi
}
