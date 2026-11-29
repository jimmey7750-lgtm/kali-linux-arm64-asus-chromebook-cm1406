#!/usr/bin/env bash
# =============================================================================
# preflight.sh — vérifications préalables, LECTURE SEULE
#
# Matrice d'états : PASS / PARTIAL / BLOCKED (jamais de PASS par déduction).
# --strict : code de sortie 1 si au moins un état FAIL ou PARTIAL.
# =============================================================================
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$KALI_PROJ_ROOT/config/device.conf"

STRICT=0
[[ "${1:-}" == "--strict" ]] && STRICT=1

declare -a STATES=()
declare -a NOTES=()
record() { STATES+=("$1"); NOTES+=("$2"); }
em() {
  case "$1" in
    PASS)    echo "[PASS]    $2" ;;
    PARTIAL) echo "[PARTIAL] $2" ;;
    BLOCKED) echo "[BLOCKED] $2" ;;
    FAIL)    echo "[FAIL]    $2" ;;
    INFO)    echo "[INFO]    $2" ;;
    *)       echo "[?]       $2" ;;
  esac
}

env="$(detect_environment)"
record "$([[ "$env" != unknown ]] && echo PASS || echo FAIL)" "environnement détecté : $env"

# Architecture cible
arch="$(uname -m)"
if [[ "$arch" == "aarch64" ]]; then
  record PASS "architecture aarch64 : construction native du rootfs possible"
else
  record PARTIAL "arch $arch : construction du rootfs possible via qemu-user-static uniquement"
fi

# Outils de base
for t in curl sha256sum sha512sum lsblk awk; do
  if command -v "$t" >/dev/null 2>&1; then record PASS "outil $t présent"; else record FAIL "outil $t ABSENT"; fi
done
# Outils ChromeOS : absents hors VT2 = BLOCKED pour le boot, normal ailleurs
for t in cgpt futility crossystem rootdev; do
  if command -v "$t" >/dev/null 2>&1; then record PASS "outil ChromeOS $t présent"; else record BLOCKED "outil ChromeOS $t absent ici (normal hors VT2/dev-mode)"; fi
done

# Clés devkeys
if [[ -f "$DEVKEYS_KEYBLOCK" && -f "$DEVKEYS_PRIVKEY" ]]; then
  record PASS "devkeys présentes ($DEVKEYS_KEYBLOCK)"
else
  record BLOCKED "devkeys absentes ici — présentes sur ChromeOS VT2 : /usr/share/vboot/devkeys/"
fi

# Espace disque (debootstrap ≈ 3–4 Go, tarball + copie ≈ 8 Go)
need_gb=8
have_gb="$(df --output=avail -BG "$KALI_PROJ_ROOT" 2>/dev/null | awk 'NR==2 {gsub("G","");print $1}')"
if [[ -n "$have_gb" && "$have_gb" -ge "$need_gb" ]]; then
  record PASS "espace disque : ${have_gb}Go disponibles (≥ ${need_gb}Go)"
else
  record PARTIAL "espace disque : ${have_gb:-?}Go (< ${need_gb}Go requis pour la préparation)"
fi

# Réseau : miroir Kali + keyring TLS
if curl -fsIL --max-time 15 "$KALI_MIRROR/dists/$KALI_SUITE/Release" >/dev/null 2>&1; then
  record PASS "miroir Kali joignable : $KALI_MIRROR/dists/$KALI_SUITE"
else
  record PARTIAL "miroir Kali non joignable (Wi-Fi/hotspot requis) : $KALI_MIRROR"
fi
if curl -fsIL --max-time 15 "$KALI_KEYRING_URL" >/dev/null 2>&1; then
  record PASS "keyring Kali joignable en TLS : $KALI_KEYRING_URL"
else
  record PARTIAL "keyring Kali ($KALI_KEYRING_URL) non joignable — aucune installation apt sans clé vérifiée"
fi

# Verrouillage du mode interne
record INFO "mode installation interne : $(internal_gate_status)"

# Rapport + verdict
report="$OUT_DIR/preflight-${KALI_TS}.txt"
{
  echo "=== PREFLIGHT — $(date -Is) — env=$env ==="
  for i in "${!STATES[@]}"; do em "${STATES[$i]}" "${NOTES[$i]}"; done
} | tee "$report"

info "Rapport preflight : $report"

if [[ "$STRICT" == 1 ]]; then
  for i in "${!STATES[@]}"; do
    if [[ "${STATES[$i]}" == FAIL || "${STATES[$i]}" == PARTIAL ]]; then
      die "--strict : état ${STATES[$i]} détecté (voir $report)"
    fi
  done
fi
exit 0
