# RECOVERY.md — Récupération et préservation de l'appareil

Généré et maintenu par `scripts/recovery.sh plan` (copie horodatée dans output/).
**Principe : le firmware n'est jamais modifié → l'appareil reste toujours récupérable
par la procédure officielle ChromeOS.**

## Niveau 1 — Revenir à ChromeOS (rien à réparer)

Sans USB, ou `Ctrl+D` à l'écran dev-mode. Rendre ChromeOS à nouveau par défaut :
`uninstall.sh --disable-boot` (priorité GPT à 0 pour la partition interne KERN-KALI si elle existe, `dev_boot_signed_only=1`).

## Niveau 2 — Le kernel Kali ne démarre pas

Écrit avec `-S 0 -T 1` : depthcharge consomme 1 tentative puis **retombe automatiquement
sur le kernel ChromeOS** (mécanisme standard de vboot : bits tries/successful). Depuis
ChromeOS VT2 : `cgpt show /dev/mmcblk0`, puis `cgpt add -i <slot_kali> -P 0`.
Rétablissement byte-for-byte : `dd if=build/backups/kern-slot-…img of=<slot>`.

## Niveau 3 — Rootfs interne cassé, boot OK

Démarrer ChromeOS ; réparer la partition Kali depuis Kali USB (fsck/chroot) ; ou refaire
l'écriture du rootfs (install-usb.sh) puis le kernel interne.

## Niveau 4 — ChromeOS cassé (état usine)

1. Sur **un autre ordinateur** (ou un autre ChromeOS) : extension « Chromebook Recovery
   Utility », modèle **ASUS Chromebook CM14 (CM1406)**, clé USB ≥ 8 Go.
2. Démarrer le CM1406 en recovery : **Esc+Refresh+Power** (insérer la clé).
3. La recovery **ré-image tout le disque** : Kali et ChromeOS écrasés, données perdues —
   d'où la sauvegarde préalable obligatoire. Le firmware, lui, n'est pas reflashé et
   reste fonctionnel.

## Debug d'un boot raté (pstore/ramoops)

Leçon du dépôt de référence : après un freeze/panic, un **reset à chaud** conserve
`/sys/fs/pstore/console-ramoops-0` ; un appui long Power l'efface.

```sh
# Depuis ChromeOS VT2 après le retour :
ls -la /sys/fs/pstore
sudo tail -n 80 /sys/fs/pstore/console-ramoops-0
```

Le rootfs Kali inclut `kernel.panic=10` + `hung_task` réglé (sysctl du dépôt de
référence repris) pour rebasculer automatiquement.

## Checklist « avant toute écriture interne » (9 conditions)

Voir la bannière de `scripts/install-internal.sh` et `scripts/verify.sh check-internal-gate`
: identité carte, cartographie partitions, chaîne de boot comprise, boot interne démontré,
test USB réussi, sauvegardes vérifiées (sha256), USB de récupération ChromeOS prête, plan
de récupération documenté, autorisation humaine explicite.
