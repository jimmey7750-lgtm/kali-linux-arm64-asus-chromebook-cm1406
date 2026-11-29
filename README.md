# kali-cm1406

**Kali Linux ARM64 natif sur ASUS Chromebook CM1406 (carte `google,tarkin`, SoC
MediaTek MT8189 / Kompanio 540, GPU Mali-G57)** — étude technique, scripts d'audit,
installateur à modes et procédures de récupération. Priorité absolue : **réussir
proprement ou ne rien casser**.

> ⚠️ Aucune opération destructive n'est exécutée par défaut. Le mode d'installation
> interne est **verrouillé** tant que 9 conditions de sécurité ne sont pas satisfaites
> (`scripts/verify.sh check-internal-gate`). MrChromebox est exclu : ce Chromebook est
> ARM MediaTek, non supporté, et le firmware n'est jamais flashé.

## Verdict actuel (docs/FEASIBILITY.md)

| Voie | Verdict |
|---|---|
| **A — Kali sur eMMC, boot ChromeOS conservé** (kernel repacké devkeys + rootfs indépendant) | **PROBABLE (forte)** — mécanisme démontré sur ce CM1406 côté USB par le dépôt de référence ; boot interne à démontrer par un test sans risque (`tries=1`) |
| B — bootloader ARM64 alternatif | BLOQUÉ (pas de DT tarkin mainline) |
| C — remplacement firmware | IMPOSSIBLE/INTERDIT |

## Démarrage rapide

```bash
# Audit complet, lecture seule (dans Crostini — Debian 13 arm64) :
bash install.sh audit

# Préparation du rootfs Kali (dans Crostini) :
sudo apt install -y debootstrap curl gpg
bash install.sh preparation

# Test sur USB (depuis VT2 en Developer Mode) :
sudo bash scripts/configure-boot.sh --usb
sudo bash install.sh usb --target /dev/sdX --execute
# Boot : redémarrer puis Ctrl+U à l'écran dev-mode

# Migration interne : VERROUILLÉE jusqu'à :
sudo bash scripts/verify.sh check-internal-gate
```

Déroulé complet par phases : **docs/INSTALL.md**.

## Structure

```
kali-cm1406/
├── install.sh              # Modes : audit | preparation | usb | internal (verrouillé)
├── uninstall.sh            # Retour ChromeOS propre (priorités GPT, flags)
├── config/device.conf      # Valeurs + étiquettes de preuve
├── scripts/                # lib.sh + 14 scripts (audit → boot → recovery)
├── tests/                  # 4 suites + runner (bash -n sur tous les scripts)
├── docs/                   # REPO-ANALYSIS, HARDWARE, BOOT, COMPATIBILITY,
│                           # INSTALL, RECOVERY, FEASIBILITY + exemples de sortie
├── logs/ build/ output/    # journaux horodatés, artefacts, rapports
└── .state/                 # attestations et verrou du mode interne
```

## État des tests (2026-11-29, bac à sable x86_64 — hors matériel)

- `bash -n` : 21/21 scripts OK.
- `tests/run-tests.sh` : **4/4 PASS** (detection, preflight, config, opérations destructrices refusées).
- `install.sh audit` : exécuté de bout en bout (rapports réels dans `docs/EXAMPLE-*-SANDBOX.txt`).
- Statuts honnêtes : tout ce qui exige le matériel réel reste PARTIAL/BLOCKED,
  jamais transformé en PASS par déduction.

## Limites connues (assumées)

- Kernel = celui de ChromeOS (repacké, jamais remplacé) ; pas de suspend ; pas de
  décodage vidéo matériel ; GPU accéléré (libmali/KBase) = phase 2.
- Le premier démarrage du CM1406 affichera « OS verification is OFF » (Developer Mode).
- Un Chromebook géré par une école/entreprise peut interdire le Developer Mode.

## Publier sur GitHub

Le projet est déjà un dépôt Git local. Pour le pousser :

```bash
cd kali-cm1406
git remote add origin https://github.com/<votre-compte>/kali-cm1406.git
git push -u origin main
```

(Créer d'abord le dépôt vide `kali-cm1406` sur GitHub. Sans authentification configurée,
`gh repo create kali-cm1406 --public --source . --push` après `gh auth login`.)

## Crédits

Méthode de boot (devkeys repack, flags 0, Ctrl+U, UCM audio, quirks touchpad) documentée
par [codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh](https://github.com/codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh)
(MIT) et son fond [zoan37/lenovo-slim3-chromebook-omarchy](https://github.com/zoan37/lenovo-slim3-chromebook-omarchy).
Ce projet réinterprète ces mécanismes pour **Kali/Debian ARM64** avec des garde-fous
renforcés et un mode interne verrouillé.
