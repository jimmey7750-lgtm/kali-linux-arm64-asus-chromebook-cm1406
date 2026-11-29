# INSTALL.md — Modes d'utilisation et déroulé par phases

## Modes de `install.sh`

| Mode | Niveau | Ce qu'il fait | Ce qu'il ne fait PAS |
|---|---|---|---|
| `audit` (défaut) | lecture seule | environnement, carte, partitions, kernel, preflight, verdicts | aucune écriture |
| `preparation` | écrit dans build/ uniquement | télécharge (sommes vérifiées), construit rootfs kali-rolling arm64, configure APT/locale/sudo/XFCE | ne touche aucune partition |
| `usb` | efface le support USB **choisi** (confirmation typée) | GPT + kernel devkeys + rootfs Kali + vérifications | ne touche jamais l'eMMC |
| `internal` | **VERROUILLÉ** | refuse tant que `verify.sh check-internal-gate` ne passe pas (9 conditions) + confirmation typée distincte | aucune écriture tant que non déverrouillé |

Autre commande : `sudo bash uninstall.sh --disable-boot [--wipe-kali-part DEV]`.

## Phase 1 — Audit (Crostini puis VT2)

```sh
# 1. Dans Crostini (Debian 13) :
cd ~/kali-cm1406
bash install.sh audit                  # lecture seule, rapports dans output/
# → renvoyer les rapports ; compléter les données VT2 listées par le script

# 2. Dans VT2 (Ctrl+Alt+Refresh, login chronos, sudo bash) :
# exécuter le bloc de commandes VT2 imprimé par hardware-report.sh
# puis : bash scripts/verify.sh attest board   (après vérification google,tarkin)
```

## Phase 3 — Préparation (dans Crostini, machine arm64 = pas de qemu)

```sh
sudo apt update && sudo apt install -y debootstrap curl gpg
bash install.sh preparation            # DRY_RUN=0 explicitement pour ce mode
# → build/rootfs/ configuré (Kali kali-rolling, fr_FR, Europe/Paris, AZERTY, user kali+sudo, XFCE)
# Export vers le partage Files (lisible depuis VT2) :
sudo tar -cJf /home/chronos/user/MyFiles/Downloads/kali-rootfs-cm1406.tar.xz -C build rootfs
```

Espace requis : ≈ 10–12 Go libres dans le conteneur (le disque Crostini s'étend si
nécessaire depuis ChromeOS : Paramètres → À propos → Espace de stockage).

## Phase 4 — Test USB (VT2, Developer Mode requis)

```sh
# VT2 : unzip du projet dans /var/tmp puis :
cd /var/tmp/kali-cm1406
sudo bash scripts/configure-boot.sh --usb          # crée build/kali.kpart (repack devkeys, simulation par défaut)
sudo bash scripts/configure-boot.sh --usb --execute # prépare kali.kpart réellement
# Rootfs depuis Downloads :
sudo mkdir -p build/rootfs
sudo tar -xJf /home/chronos/user/MyFiles/Downloads/kali-rootfs-cm1406.tar.xz -C build --strip-components=1
# Écriture USB (le stick est effacé, confirmation typée ; l'eMMC est REFUSÉ) :
sudo bash install.sh usb --target /dev/sdX          # relire le plan, puis : --execute
# Boot : redémarrer, à l'écran dev-mode → Ctrl+U
```

**Sur Kali USB (premier boot)**, vérifier puis attester :

```sh
ip a                      # Wi-Fi MT7925 (wlan0) — sinon : nmcli device wifi connect "SSID"
ls /dev/dri /dev/mali0    # GPU KBase
cat /proc/asound/cards    # mt8189_rt5650
echo 'kali-cm1406 usb boot test' | sudo tee /.kali-cm1406-usb-boot   # marqueur exigé par le mode interne
# validation clavier/pavé tactile/affichage faite à l'usage (XFCE)
```

Puis dans ChromeOS VT2 : `bash scripts/verify.sh attest usb-test`.

## Phase 5 — Migration interne (CONDITIONNÉE)

Uniquement si : verdict Arch A confirmé par le test de boot interne (docs/BOOT.md §3-2),
attestations `usb-test`, `boot-internal-demonstrated`, `recovery-usb`, `authorization`,
sauvegardes p2/p4 vérifiées. Alors :

```sh
sudo bash install.sh internal          # refuse (code 2) tant que les conditions manquent
sudo bash scripts/verify.sh check-internal-gate
sudo bash scripts/install-internal.sh  # simulation du plan d'abord ; --execute ensuite
```

Chaque étape destructrice demande une confirmation typée **distincte** ; aucune option
automatique ne remplace la confirmation humaine.

## Phase 6 — Validation finale

Redémarrages successifs, Wi-Fi, XFCE, `apt update && apt upgrade` (dépôts kali-rolling),
extinction/redémarrage, procédure de récupération rejouée, rapport final dans output/.
