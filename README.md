# Kali Tarkin — Kali Linux ARM64 for the ASUS Chromebook CM1406

> **Kali Linux ARM64 sur l'ASUS Chromebook CM1406, démarré depuis une clé USB ou un SSD externe,
> en gardant ChromeOS intact sur le stockage interne.**

*Kali Linux ARM64 on the ASUS Chromebook CM1406, booted from a USB stick or an external
SSD, while ChromeOS stays intact on the internal storage.*

---

## English

### What this is

**Kali Tarkin** installs a genuine **Kali Linux ARM64** root filesystem onto a USB stick or an
external USB SSD, and boots it on the **ASUS Chromebook CM1406** using the *exact* ChromeOS
external-boot mechanism already proven by the reference project
[boot-arch-linux-on-CM1406-asus-without-using-ssh](https://github.com/codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh)
(MIT, v1.60). We reuse its boot, kernel-signing, storage and hardware-detection code unchanged
in spirit; we only replace **Arch Linux ARM** with a **real Kali Linux ARM64** userland built
with `debootstrap` (or a verified Kali ARM64 rootfs tarball) and `apt`.

Two rules are non-negotiable (and enforced in code):

1. **Nothing is ever written to the internal eMMC.** The installer refuses the ChromeOS disk,
   `rootdev`, any non-USB disk, and any disk that hosts a ChromeOS system folder.
2. **ChromeOS stays bootable.** Unplug the stick → ChromeOS boots. Plug it in → press `Ctrl+U`
   at the dev-mode screen → Kali boots from the signed ChromeOS kernel on `/dev/sdX1`.

The running kernel is the **ChromeOS kernel**, re-signed with the ChromeOS developer keys via
`futility vbutil_kernel --repack`. It is never replaced by a generic Kali kernel, and `apt`
upgrades never install or replace it.

### Supported hardware

- Board: `google,tarkin` (`skywalker`/`tarkin`, MediaTek MT8189, ARM Mali-G57 MC2)
- Boot: ChromeOS Developer Mode + `Ctrl+U` external boot
- Storage: USB stick (≥ 32 GB recommended) or external USB SSD (SATA/NVMe-over-USB)
- Network: MediaTek MT7925 Wi-Fi (firmware fetched when missing), Bluetooth
- Display: internal panel via DRM/KMS; GPU desktop uses the ChromeOS `libmali` (experimental)

### Install in two commands

Do this from the Chromebook itself — no SSH required.

1. In ChromeOS, download this repository as a zip into **Downloads**, then open the
   ChromeOS terminal (`Ctrl+Alt+T`, type `shell`) and unpack it:

   ```sh
   cd /var/tmp
   bsdtar -xf ~/MyFiles/Downloads/kali-tarkin-*.zip
   ```

2. Plug in your USB stick or external SSD, switch to **VT2** (`Ctrl+Alt+Refresh`), log in as
   `chronos`, and run:

   ```sh
   cd /var/tmp/kali-tarkin
   sudo bash scripts/preflight-cm1406.sh     # command 1: verify, never writes
   sudo bash install.sh                       # command 2: build the stick
   ```

   `sudo` only works in VT2. The installer downloads the Kali ARM64 rootfs, shows the stick,
   makes you **type its device name** to confirm the erase, asks for the user password, then
   writes and verifies the signed kernel. If it is interrupted (power, reboot, network),
   run the same command again — it offers to resume where it stopped.

3. Power the Chromebook off with the stick plugged in, power on, and at the "OS verification
   is OFF" screen press **`Ctrl+U`** (or pick "Boot from external disk"). A terminal appears;
   the first boot finishes the setup automatically (network + GPU/audio when selected).

Options: `--dry-run`, `--fresh`, `--resume`, `--minimal`, `--desktop`, `--no-desktop`,
`--keymap <layout>`, `--wifi-ssid <name>`, `--rootfs <file|url>`. See `install.sh --help`.

### Day-2 quick reference

| Task | Command |
|---|---|
| First-time settings | log in as `kali`; first boot finishes setup automatically |
| Choose a desktop | `sudo kali-tarkin-desktop xfce\|hyprland\|terminal` |
| Wi-Fi | `sudo tarkin-wifi "Network Name"` |
| Update Kali | `sudo update-kali` (kernel held; boot layer untouched) |
| Hardware diagnostic | `tarkin-diag` or `bash scripts/diagnostic.sh` |
| Repair the stick (from ChromeOS) | `sudo bash scripts/repair-boot.sh`, `sudo bash scripts/repair-rootfs.sh /dev/sdX` |
| Health check (from ChromeOS) | `sudo bash scripts/check-usb.sh` |
| Back to ChromeOS-only | `sudo bash uninstall.sh --disable-boot` (+ `--wipe-kali-part /dev/sdX` to erase) |
| Uninstall | nothing on internal storage was ever changed; erase the stick if desired |

### Known limitations

- GPU-accelerated Wayland (Hyprland + ChromeOS `libmali`) is **experimental**; the
  software-rendered desktop/terminal is the supported path. See [docs/GPU.md](docs/GPU.md).
- Headphone jack, microphones and suspend/resume are **experimental** — untested on hardware.
- Status vocabulary used everywhere: `verified` / `works-on-reference` / `adapted-untested` /
  `experimental` / `non-functional` (see [docs/HARDWARE.md](docs/HARDWARE.md)).
- The project must be installed **on the Chromebook itself**: it repacks the device's own
  ChromeOS kernel and cannot be built on a generic PC.

### Version history

See [CHANGELOG.md](CHANGELOG.md). Current release: **v1.0.0** (boot architecture pinned to
the reference v1.60, commit `f2dbc48`).

### Project layout

```
kali-tarkin/
├── install.sh                 entry point (delegates to install/go.sh)
├── install/                  go.sh, install-usb.sh, rootfs.sh, kernel.sh,
│                             storage.sh, configure-kali.sh, finalize.sh
├── scripts/                  preflight-cm1406.sh, identify-device.sh,
│                             detect-storage.sh, detect-hardware.sh, verify-kernel.sh,
│                             verify-rootfs.sh, configure-boot.sh, check-usb.sh,
│                             repair-boot.sh, repair-rootfs.sh, diagnostic.sh,
│                             update-kali.sh, lib/{chromeos,storage,boot,hardware,security,logging}.sh
├── config/                   *.yaml (CM1406 profile, hardware, storage, packages, desktop)
├── rootfs/                   systemd units + tarkin-* runtime tools copied onto the stick
├── hardware/                 wifi/audio/gpu/display/keyboard/touchpad adapters
├── desktop/                  xfce/ , hyprland/ , terminal/ installers + config
├── docs/                     INSTALL, BOOT, HARDWARE, GPU, WIFI, AUDIO, RECOVERY,
│                             TROUBLESHOOTING, SECURITY, DEVELOPMENT
└── tests/                    bats tests (preflight/boot/storage/rootfs/hardware) + mocks
```

### Documentation

- [`docs/INSTALL.md`](docs/INSTALL.md) — full install walkthrough
- [`docs/BOOT.md`](docs/BOOT.md) — how the ChromeOS external-boot mechanism works
- [`docs/HARDWARE.md`](docs/HARDWARE.md) — CM1406 hardware support matrix
- [`docs/GPU.md`](docs/GPU.md) — Mali-G57 / libmali / Wayland status (experimental)
- [`docs/WIFI.md`](docs/WIFI.md), [`docs/AUDIO.md`](docs/AUDIO.md)
- [`docs/RECOVERY.md`](docs/RECOVERY.md), [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md)

---

## Français

### Ce qu'est ce projet

**Kali Tarkin** installe un véritable **système racine Kali Linux ARM64** sur une clé USB ou un
SSD USB externe, et le démarre sur l'**ASUS Chromebook CM1406** en utilisant le mécanisme de
démarrage externe ChromeOS déjà éprouvé par le projet de référence
[boot-arch-linux-on-CM1406-asus-without-using-ssh](https://github.com/codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh)
(MIT, v1.60). Nous réutilisons son code de démarrage, de signature du noyau, de stockage et de
détection matérielle ; nous remplaçons uniquement **Arch Linux ARM** par un véritable environnement
Kali ARM64 construit avec `debootstrap` (ou une archive racine Kali ARM64 vérifiée) et `apt`.

Deux règles sont non négociables (et appliquées dans le code) :

1. **Rien n'est jamais écrit dans l'eMMC interne.** L'installateur refuse le disque ChromeOS,
   `rootdev`, tout disque non-USB et tout disque hébergeant un dossier système ChromeOS.
2. **ChromeOS reste démarrable.** Débranchez la clé → ChromeOS démarre. Branchez-la → appuyez
   sur `Ctrl+U` à l'écran dev-mode → Kali démarre depuis le noyau ChromeOS signé sur `/dev/sdX1`.

Le noyau utilisé est le **noyau ChromeOS**, re-signé avec les clés développeur ChromeOS via
`futility vbutil_kernel --repack`. Il n'est jamais remplacé par un noyau Kali générique, et les
mises à jour `apt` ne l'installent ni ne le remplacent.

### Matériel pris en charge

- Carte : `google,tarkin` (`skywalker`/`tarkin`, MediaTek MT8189, ARM Mali-G57 MC2)
- Démarrage : ChromeOS en mode développeur + démarrage externe `Ctrl+U`
- Stockage : clé USB (≥ 32 Go recommandé) ou SSD USB externe (SATA/NVMe-sur-USB)
- Réseau : Wi-Fi MediaTek MT7925 (firmware récupéré si absent), Bluetooth
- Affichage : écran interne via DRM/KMS ; bureau GPU via `libmali` ChromeOS (expérimental)

### Installation en deux commandes

À faire depuis le Chromebook — aucun SSH nécessaire.

1. Sous ChromeOS, téléchargez ce dépôt au format zip dans **Téléchargements**, ouvrez le terminal
   ChromeOS (`Ctrl+Alt+T`, tapez `shell`) et décompressez :

   ```sh
   cd /var/tmp
   bsdtar -xf ~/MyFiles/Downloads/kali-tarkin-*.zip
   ```

2. Branchez votre clé USB ou SSD externe, passez en **VT2** (`Ctrl+Alt+Refresh`), connectez-vous
   en `chronos`, puis lancez :

   ```sh
   cd /var/tmp/kali-tarkin
   sudo bash scripts/preflight-cm1406.sh     # commande 1 : vérifie, n'écrit rien
   sudo bash install.sh                       # commande 2 : construit la clé
   ```

   `sudo` ne fonctionne qu'en VT2. L'installateur télécharge le rootfs Kali ARM64, affiche la clé,
   vous demande de **saisir son nom de périphérique** pour confirmer l'effacement, demande le mot
   de passe, puis écrit et vérifie le noyau signé. S'il est interrompu (coupure, redémarrage,
   réseau), relancez la même commande — elle propose de reprendre là où elle s'est arrêtée.

3. Éteignez le Chromebook clé connectée, rallumez, et à l'écran « OS verification is OFF »
   appuyez sur **`Ctrl+U`** (ou choisissez « Boot from external disk »). Un terminal apparaît ;
   le premier démarrage termine la configuration automatiquement (réseau + GPU/audio si choisis).

Options : `--dry-run`, `--fresh`, `--resume`, `--minimal`, `--desktop`, `--no-desktop`,
`--keymap <disposition>`, `--wifi-ssid <nom>`, `--rootfs <fichier|url>`. Voir `install.sh --help`.

### Référence rapide (jour J +)

| Tâche | Commande |
|---|---|
| Premier paramétrage | connectez-vous en `kali` ; le premier démarrage termine tout seul |
| Choisir un bureau | `sudo kali-tarkin-desktop xfce\|hyprland\|terminal` |
| Wi-Fi | `sudo tarkin-wifi "NomDuRéseau"` |
| Mettre à jour Kali | `sudo update-kali` (noyau verrouillé ; couche démarrage intacte) |
| Diagnostic matériel | `tarkin-diag` ou `bash scripts/diagnostic.sh` |
| Réparer la clé (depuis ChromeOS) | `sudo bash scripts/repair-boot.sh`, `sudo bash scripts/repair-rootfs.sh /dev/sdX` |
| État de la clé (depuis ChromeOS) | `sudo bash scripts/check-usb.sh` |
| Retour à ChromeOS seul | `sudo bash uninstall.sh --disable-boot` (+ `--wipe-kali-part /dev/sdX` pour effacer) |
| Désinstallation | rien sur le stockage interne n'a été modifié ; effacez la clé si besoin |

### Limitations connues

- Le bureau GPU (Hyprland + `libmali` ChromeOS) est **expérimental** ; le chemin supporté
  est le bureau/terminal en rendu logiciel ([docs/GPU.md](docs/GPU.md)).
- Prise casque, micros et veille/réveil : **expérimentaux**, non testés sur le matériel.
- Vocabulaire de statut : `verified` / `works-on-reference` / `adapted-untested` /
  `experimental` / `non-functional` ([docs/HARDWARE.md](docs/HARDWARE.md)).
- L'installation se fait **sur le Chromebook lui-même** (elle re-signe le noyau ChromeOS de
  la machine) : impossible depuis un PC générique.

### Historique des versions

Voir [CHANGELOG.md](CHANGELOG.md). Version actuelle : **v1.0.0** (architecture de démarrage
épinglée à la référence v1.60, commit `f2dbc48`).

### Licence et provenance

MIT. Le mécanisme de démarrage est adapté du projet de référence ci-dessus (v1.60,
commit `f2dbc48fd962ce05dd353cef05f3e1dcdf581af1`). Voir [`LICENSE`](LICENSE) pour les
mentions de copyright et la liste des fichiers adaptés.
