# COMPATIBILITY.md — Kernel, pilotes, GPU, outils Kali ARM64

## 1. Kernel

| Élément | Choix | Statut |
|---|---|---|
| Kernel de la v1 | **kernel ChromeOS 6.6.147 réutilisé** (repack devkeys), jamais remplacé | CONFIRMÉ (méthode du dépôt de référence sur ce CM1406) |
| Modules | copie `/lib/modules/$(uname -r)` du ChromeOS en cours dans le rootfs Kali | CONFIRMÉ (même mécanique Arch→adaptée) |
| Firmware | copie `/lib/firmware` (dont `mediatek/mt7925/*`) | CONFIRMÉ |
| Kernel mainline MT8189 | `mt8189.dtsi` + cartes Genio 520/720-EVK upstreamés (2025-2026) ; **pas de DT tarkin** → pas de kernel mainline complet pour cette carte aujourd'hui | CONFIRMÉ (absence) |
| Stratégie de retour | slot kernel ChromeOS intact + priorité GPT + sauvegardes dd | CONFIRMÉ (conception) |

## 2. GPU Mali-G57

| Chemin | Description | Statut |
|---|---|---|
| KBase + libmali (ChromeOS) | `/dev/mali0` (r54p1-12eac0) + `libmali.so.0.54.1` copié des partitions ChromeOS `ro,noload` ; EGL 1.5 / GLES 3.2 validés sur l'appareil ; Vulkan via Zink pour les apps | CONFIRMÉ sur Arch (dépôt de référence) — **PROBABLE sous Kali** : Debian 13/kali ≥ glibc 2.36 gère `DT_RELR` nativement → patch LIEF probablement inutile, à vérifier par les sondes EGL |
| Mesa panfrost | driver mainline pour Mali-G57 (Genio) ; **inutilisable avec le kernel ChromeOS** (KBase occupe le GPU) | NON APPLICABLE v1 — réévalué seulement si un kernel mainline tarkin apparaît |
| Accélération v1 | XFCE sous Xorg, rendu **logiciel** (llvmpipe) — stable, mesurable | PROBABLE (GL logiciel = standard Debian) |
| Accélération v2 | compositors Wayland (labwc/Hyprland) + libmali | PROBABLE, hors périmètre v1 |
| Décodage vidéo matériel | indisponible (constat du dépôt de référence) | CONFIRMÉ (limite) |

## 3. Wi-Fi / Bluetooth (MT7925)

- Driver `mt7925e` fusionné dans le kernel mainline **6.7** ; présent (backport) dans le kernel
  ChromeOS 6.6 de l'appareil — **CONFIRMÉ fonctionnel** par le dépôt de référence (Wi-Fi OK, pacman).
- Firmware `mediatek/mt7925/{WIFI_MT7925_PATCH_MCU_1_1_hdr.bin, WIFI_RAM_CODE_MT7925_1_1.bin, BT_RAM_CODE_MT7925_1_1_hdr.bin}` — copié du ChromeOS, téléchargement de repli prévu.
- **Mode monitor / injection** (Kali) : le driver mt76 le supporte en général, mais **aucun
  test n'existe sur ce matériel** → NON VÉRIFIÉ. Ne pas promettre ; tester en Phase 4
  (`airmon-ng start wlan0`, `iw dev`, `aireplay-ng --test`).
- Bluetooth : USB `13d3:3602` probable, audio BT validé par testeurs du dépôt → PROBABLE.

## 4. Entrées / audio

| Périphérique | Mécanisme | Statut |
|---|---|---|
| Clavier interne | cros_ec + gpio-keys | CONFIRMÉ (boot USB du dépôt : clavier OK) |
| Pavé tactile | i2c-hid → rebind **hid-multitouch** + quirks pression 15:10 (`04F3:31C6`) | CONFIRMÉ (méthode Arch) — portage Debian PROBABLE |
| Écran tactile | overlays DT `tarkin-touchscreen` | NON VÉRIFIÉ sur CET appareil (variante) |
| Audio | carte `mt8189_rt5650`, UCM2 ChromeOS + PipeWire (pro-audio) ; haut-parleurs OK | CONFIRMÉ HP / PARTIAL jack-mics |
| Suspend | **désactivé** (non fonctionnel) | CONFIRMÉ (limite) |

## 5. Environnement graphique

- **v1 : XFCE** (kali-desktop-xfce) — léger, ARM64 natif, Xorg + llvmpipe.
- v2 (optionnel) : labwc/Hyprland Wayland + libmali (méthode du dépôt de référence).
- KDE/Hyprland « par défaut » : non recommandés sans test matériel (GDM cassé sur l'appareil).

## 6. Outils Kali ARM64 (sélection)

| Outil | arm64 dans les dépôts Kali | Note |
|---|---|---|
| nmap, tcpdump, curl, wget, net-tools, openssh-client, git, python3 | oui | standard Debian arm64 |
| wireshark | oui | capture nécessite droits (wireshark group) |
| aircrack-ng | oui | fonctions monitor = NON VÉRIFIÉ sur MT7925 |
| metasploit-framework | oui (arm64) | gros (~1 Go) — installation optionnelle |
| burpsuite | paquet Java — vérifier `apt-cache policy burpsuite` sur arm64 | NON VÉRIFIÉ — le script teste avant d'installer |
| hydra, john, nikto, sqlmap | oui | |

L'installateur (`configure-kali.sh`) **teste chaque paquet dans apt avant installation** et
n'essaie jamais un paquet x86_64. La disponibilité d'un paquet ≠ disponibilité des
fonctionnalités matérielles (ex. injection Wi-Fi) — distinct, testé en Phase 4.
