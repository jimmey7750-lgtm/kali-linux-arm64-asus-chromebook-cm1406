# HARDWARE.md — Identité matérielle CM1406 (Phase 1, ACTIONS 2 et 4)

Chaque ligne porte un statut : **CONFIRMÉ** (source/test), **PROBABLE**, **NON VÉRIFIÉ**,
**IMPOSSIBLE**, **BLOQUÉ**. Aucune supposition : ce qui manque est listé avec la
commande exacte à exécuter dans le bon environnement.

## 1. Identité de la carte (ACTION 4)

| Question | Réponse | Statut | Preuve |
|---|---|---|---|
| Carte = `google,tarkin` ? | **OUI** | CONFIRMÉ (sur l'appareil de l'auteur du dépôt de référence) | `notes/tarkin-findings.md` : `compatible` = `google,tarkin` + `mediatek,mt8189`, modèle « Google Tarkin board » |
| SoC = MT8189 ? | **OUI** — Kompanio 540 = MT8189 | CONFIRMÉ | dépôt de référence + ASUS (CM1406 = « MediaTek Kompanio 540 », Mali-G57 MC2) + SBCwiki (« Kompanio 540 … Chromebook SKU under the MT8189 part number ») |
| GPU = Mali-G57 ? | **OUI** — Mali-G57 MC2, driver kernel **KBase** (r54p1-12eac0), userspace **libmali.so.0.54.1** | CONFIRMÉ | ASUS + sondes EGL sur l'appareil (GL_RENDERER=Mali-G57, /dev/mali0) |
| Wi-Fi = MT7925 ? | **OUI** — PCIe `14c3:7925` derrière pont `14c3:8189` ; BT probablement USB `13d3:3602` | CONFIRMÉ (Wi-Fi) / PROBABLE (BT) | `lspci` collecté sur l'appareil, notes du dépôt |
| Kernel ChromeOS | 6.6.147, image **FIT** avec `mt8189-skywalker-tarkin.dtb` + overlays | CONFIRMÉ (unité de l'auteur) | notes du dépôt |
| HWID, révision carte, capacité eMMC **de CET appareil** | — | **NON VÉRIFIÉ** | à collecter : `crossystem hwid`, `lsblk` en VT2 |
| SKU | 0x1005 (4101), groupe FIT `google,tarkin-sku4101/4103/4104/4106` | CONFIRMÉ (unité de l'auteur) | notes |
| Écran | CSW 0x143f, 1920×1200 (+1600×1200) | CONFIRMÉ (unité de l'auteur) | EDID collecté |
| Pavé tactile | Elan I2C-HID `04F3:31C6` ; overlays `tarkin-touchscreen` existent (variante tactile) | CONFIRMÉ pavé / NON VÉRIFIÉ tactile sur CET appareil | notes + DT |
| Audio | carte ALSA `mt8189_rt5650` (codec Realtek RT5650) ; ampli exact non établi | CONFIRMÉ carte / NON VÉRIFIÉ ampli | notes |
| Batterie / EC | `sbs-10-000f` ; EC sur SPI, USB-C via UCSI | CONFIRMÉ | notes |
| Stockage | eMMC `mmcblk0` 116 Go (128 Go classe), **UFS non utilisé** (`ufshci` présent dans le DT mais inactif) | CONFIRMÉ (unité de l'auteur) | notes |
| Partitions ChromeOS | p1 STATE (chiffré), p2/p4 KERN 32 Mo, p3/p5 ROOT 4 Go, p12 EFI 64 Mo ; actif = p5 → p4 | CONFIRMÉ (unité de l'auteur) | notes |

⚠️ Les données « unité de l'auteur » sont des preuves de **famille** (tarkin/MT8189),
pas des mesures de **votre** appareil : la Phase 1 doit les recollecter sur le CM1406
(c'est le rôle de `scripts/identify-board.sh` + `scripts/hardware-report.sh`).

## 2. Qu'est accessible depuis quel environnement (ACTION 2)

| Donnée | Crostini | VT2 (chronos, dev-mode) | Remarques |
|---|---|---|---|
| kernel guest, DT de la VM crosvm | ✔ (⚠️ décrit la VM, pas la carte) | ✔ DT hôte réel | ne pas confondre |
| CPU/mémoire réseau conteneur | ✔ | ✔ | |
| eMMC `/dev/mmcblk0`, partitions | ✘ | ✔ | `cgpt show /dev/mmcblk0` |
| `crossystem` (HWID, mainfw_type, flags) | ✘ | ✔ | dev-mode requis |
| devkeys `/usr/share/vboot/devkeys/` | ✘ | ✔ | signature du kernel |
| Wi-Fi réel (PCIe), BT, audio hôte | ✘ (virtio) | ✔ | |
| DMI `/sys/class/dmi/id/` | ✘ | vide sur ARM | pas de DMI sur Chromebooks MediaTek |
| `python3`/`git` | ✔ | ✘ (absents de ChromeOS) | construire dans Crostini |

## 3. Commandes de collecte VT2 (à exécuter puis renvoyer)

Voir `scripts/hardware-report.sh` (section « accessible depuis VT2 »). Résumé :

```sh
# VT2 : Ctrl+Alt+Refresh, login chronos, puis : sudo bash
crossystem hwid mainfw_type devsw_boot dev_boot_external dev_boot_usb dev_boot_signed_only
rootdev -s -d; rootdev -s
cgpt show /dev/mmcblk0
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,PARTLABEL /dev/mmcblk0
futility vbutil_kernel --verify /dev/mmcblk0p4 | head -20   # après avoir confirmé le slot actif via cgpt
ls /usr/share/vboot/devkeys/
lspci -nn | grep -i 14c3; lsusb | grep -iE '13d3|0e8d'
cat /proc/asound/cards; ls /lib/firmware/mediatek/mt7925/
tr '\0' ' ' < /proc/device-tree/compatible; echo
```

Les commandes `scripts/detect-environment.sh` et `scripts/identify-board.sh`
encapsulent ces sondes et marquent explicitement ce qui est masqué par Crostini.
