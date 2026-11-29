# REPO-ANALYSIS.md — Analyse du dépôt de référence (Phase 1, ACTION 1)

Dépôt analysé : `codebutnotnerd/boot-arch-linux-on-CM1406-asus-without-using-ssh` — **v1.60**,
cloné et inspecté fichier par fichier (2026-11-29). Licence MIT. Basé sur le projet
zoan37/lenovo-slim3-chromebook-omarchy (autre carte de la famille **skywalker**).

## 1. Ce que le dépôt démontre réellement (avec preuve interne)

| Fait démontré | Preuve dans le dépôt | Statut |
|---|---|---|
| La carte est `google,tarkin` + `mediatek,mt8189` (modèle « Google Tarkin board ») | `notes/tarkin-findings.md` — sortie `compatible` collectée **sur l'appareil** (VT2) | CONFIRMÉ |
| Kernel ChromeOS **6.6.147** en image **FIT** contenant `mt8189-skywalker-tarkin.dtb` + overlays (touchscreen, kb-cm1406, rétroéclairage…) | `notes/tarkin-findings.md` | CONFIRMÉ |
| Un kernel ChromeOS **repacké avec les devkeys** (`futility vbutil_kernel --repack`, `--flags 0`) démarre via depthcharge sur ce CM1406 | `scripts/set-cmdline.sh`, `scripts/preflight-tarkin.sh`, notes « First successful boot (2026-11-10) » | CONFIRMÉ |
| `--flags 0x1` **fige** le boot sur tarkin (leçon coûteuse) | notes « First successful boot » | CONFIRMÉ |
| USB boot en Developer Mode : `crossystem dev_boot_external` **ou** `dev_boot_usb`=1 **et** `dev_boot_signed_only=0`, puis **Ctrl+U** à l'écran dev-mode | `scripts/lib-chromeos.sh` (`tarkin_enable_usb_boot`), README étape 4 | CONFIRMÉ |
| Un rootfs Linux **indépendant** (Arch Linux ARM) sur USB fonctionne : PID 1, ext4 rw, Wi-Fi, pacman | README « Works on my CM1406 », notes | CONFIRMÉ |
| Wi-Fi **MT7925** PCIe (`14c3:7925` derrière un pont `14c3:8189`), firmware `mediatek/mt7925/*` | notes, `preflight-tarkin.sh`, `install/install-usb.sh` (téléchargement firmware) | CONFIRMÉ |
| GPU **Mali-G57** piloté par **KBase** (`/dev/mali0`, r54p1-12eac0) + userspace **libmali.so.0.54.1** copié depuis les partitions ChromeOS ; EGL 1.5 / GLES 3.2 / Zink-Vulkan validés par sondes sur l'appareil | `install-hyprland.sh`, `docs/REFERENCE.md` « GPU (Mali-G57) », notes 2026-11-16 | CONFIRMÉ |
| Audio carte `mt8189_rt5650` (codec Realtek RT5650), profils UCM2 ChromeOS réutilisables, haut-parleurs joués | `rootfs/usr/share/alsa/ucm2/mt8189_rt5650/`, REFERENCE.md « Audio » | CONFIRMÉ (HP) / PARTIAL (jack, mics) |
| Pavé tactile Elan **I2C-HID `04F3:31C6`**, rebind `hid-multitouch` requis + quirks pression 15:10 | `rootfs/etc/modules-load.d/tarkin-input.conf`, `local-overrides.quirks`, REFERENCE.md | CONFIRMÉ |
| eMMC `mmcblk0` 116 Go : p1 STATE (chiffré), p2/p4 kernels 32 Mo, p3/p5 roots 4 Go, p12 EFI 64 Mo ; slot actif p5 → kernel p4 | notes « Verified on the device » | CONFIRMÉ (sur l'appareil de l'auteur) |
| Outils disponibles sur ChromeOS VT2 : `cgpt, futility, bsdtar, dtc, mkfs.ext4, chroot, curl` ; absents : `python3, git, dumpimage, mosys` | notes | CONFIRMÉ |
| Suspend **non fonctionnel** ; décodage vidéo matériel **non disponible** ; kernel **jamais remplacé** | README « Doesn't work », REFERENCE.md | CONFIRMÉ (limite) |

## 2. Chaîne d'installation du dépôt (mécanisme exact)

1. **Deux terminaux** : crosh (Ctrl+Alt+T, téléchargements/dézip, pas de sudo) vs **VT2**
   (Ctrl+Alt+Refresh, sudo possible, clavier QWERTY).
2. `install/go.sh` : trouve le tarball Arch Linux ARM (≈790 Mo, miroirs ALARM, md5),
   trouve le stick USB, propose la reprise d'une install interrompue, demande la
   confirmation typée du périphérique (`CONFIRM_ERASE`).
3. `install/install-usb.sh` :
   - **repack kernel** : `futility vbutil_kernel --repack kernel.bin --oldblob <kernel actif p2|p4>`
     avec `/usr/share/vboot/devkeys/kernel.keyblock` + `kernel_data_key.vbprivk`,
     cmdline `root=PARTUUID=%U/PARTNROFF=1 rootwait rw noinitrd net.ifnames=0 lsm=...`,
     **`--flags 0`**, puis `--verify`, écriture, **relecture + re-vérification** ;
   - **GPT** : `cgpt create`, p1 kernel (secteur 8192, 131072 secteurs, `-S 1 -T 1 -P 15`), p2 data (reste) ;
   - **rootfs** : `mkfs.ext4 -L ALARM`, extraction du tarball, copie de `/lib/modules/$(uname -r)`
     et `/lib/firmware` **depuis le ChromeOS en cours** (le kernel reste celui de ChromeOS !) ;
   - `crossystem dev_boot_external|dev_boot_usb=1` + `dev_boot_signed_only=0`.
4. **Boot** : redémarrer, à l'écran « OS verification OFF » → **Ctrl+U**.
5. **Premier boot** : service systemd qui installe la pile GPU (libmali patchée
   `GLIBC_ABI_DT_RELR` via LIEF) et le son UCM, sans écran de login (`cage`+`foot`).

## 3. Ce que le dépôt ne démontre PAS

- **Aucun démarrage depuis l'eMMC interne** : tout le pipeline vise le stick USB ;
  l'eMMC est systématiquement refusé (garde-fous `tarkin_is_safe_usb_disk`).
- Aucun remplacement du kernel (celui de ChromeOS est réutilisé, `tarkin-update`
  bloque les paquets kernel).
- Pas de suspend, pas de décodage vidéo matériel, pas d'accélération vidéo.
- XFCE+SDDM expérimental ; GDM casse ; v1.60 non encore testée sur le matériel.

## 4. Réutilisable pour kali-cm1406

| Élément | Réutilisation |
|---|---|
| Méthode de repack devkeys + flags 0 + relecture | **directement** (`scripts/configure-boot.sh`) |
| Flags crossystem + Ctrl+U | directement |
| Copie modules + firmware du kernel ChromeOS | directement |
| UCM2 `mt8189_rt5650`, quirks libinput, rebind hid-multitouch | portage direct (Debian/kali) |
| Pile GPU libmali/KBase (EGL, Zink) | portage différée (patch glibc — Debian 13 ≥ glibc 2.36 supporte DT_RELR nativement → **PROBABLE : patch non requis**) |
| Garde-fous (refus eMMC, détection « stick in use », confirmation typée) | inspirés et adaptés |
| sysctl panique/reboot (panic=10), logind sans suspend | repris |

## 5. À adapter / développer indépendamment

- Rootfs **Kali ARM64** (debootstrap `kali-rolling` ou tarball officiel vérifié) — le dépôt utilise Arch/pacman.
- `apt` au lieu de `pacman`, sources Kali signées, jamais de contournement de signature.
- **Démarrage interne** : écrire le kernel repacké dans un slot kernel **interne** avec
  priorité GPT et `tries=1` — non couvert par le dépôt (protocole : docs/BOOT.md).
- Rétrécissement de STATE pour créer des partitions internes Kali — non couvert.
