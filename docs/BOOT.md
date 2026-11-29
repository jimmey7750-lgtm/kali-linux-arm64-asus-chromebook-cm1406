# BOOT.md — Chaîne de démarrage et architectures (Phase 2, ACTIONS 5 et 6)

## 1. Chaîne de démarrage du CM1406 (ARM64 — aucun lien avec les x86 Chromebooks)

```
Boot ROM MediaTek
  └─ coreboot (stock, signé, WRITABLE SANS aucun flashage de notre part)
       └─ depthcharge (bootloader ChromiumOS, payload coreboot)
            └─ vboot2 (Verified Boot) ── Developer Mode : Ctrl+D (ChromeOS) / Ctrl+U (USB)
                 └─ sélection d'une partition GPT de TYPE kernel
                    GUID FE3A2A5D-4F32-41A7-B725-ACCC3285A309
                    tri par attributs : priority (bits 51-48), tries (55-52), successful (56)
                 └─ vérification du kernel : clé officielle, ou clés devkeys si
                    dev_boot_signed_only=0 (mode développeur)
                 └─ kernel FIT : kernel + DTB mt8189-skywalker-tarkin.dtb + overlays
                 └─ cmdline → root=PARTUUID=…
```

Sources : dépôt de référence (méthode exécutée sur le CM1406, CONFIRMÉ) ;
`chromium.googlesource.com/chromiumos/docs` — *Disk Format* (attributs GPT kernel,
bits 51-48/55-52/56, GUID kernel) ; projet `depthcharge-tools` (même modèle).

Points clés **démontrés sur cet appareil** :
1. depthcharge accepte un kernel signé **devkeys** (`kernel.keyblock` +
   `kernel_data_key.vbprivk`) dès que `dev_boot_signed_only=0`.
2. Le keyblock doit garder **`--flags 0`** (0x1 = boot figé sur tarkin).
3. Le repack `--oldblob` conserve le FIT/DTB d'origine : **aucune construction de DT
   n'est nécessaire** — le kernel ChromeOS et son DT sont réutilisés tels quels.
4. depthcharge ne distingue pas « disque interne » et « USB » pour la vérification du
   kernel : seule la sélection de la partition diffère (interne = priorité GPT,
   USB = Ctrl+U). **C'est ce qui rend l'architecture A crédible.**

## 2. Comparatif des architectures (ACTION 5)

| Critère | **A — eMMC, boot ChromeOS conservé** | B — Bootloader ARM64 alternatif | C — Remplacement firmware |
|---|---|---|---|
| Faisabilité | **PROBABLE (forte)** — mécanisme USB identique démontré ; partie interne à démontrer une fois | **BLOQUÉE** | **IMPOSSIBLE/INTERDITE** |
| Compatibilité matérielle | démontrée (kernel+DT stock réutilisés) | non démontrée : pas de DT tarkin mainline (seul `mt8189.dtsi` + cartes Genio EVK) | n/a |
| Dépendances | devkeys VT2, cgpt, futility, test USB réussi | u-boot/depthcharge-tools + DT complet tarkin (inexistant) | firmware alternatif inexistant |
| Modifications | rétrécir STATE + 2 nouvelles partitions + 1 slot kernel repacké | tout le flash | flash firmware |
| Risque de brick | **faible** (slot kernel `tries=1` → repli auto ; ChromeOS intact ; récupération USB officielle) | élevé (non évalué) | élevé → irrécupérable sans SPI externe |
| Récupération | Ctrl+D / priorité GPT / USB récupération ChromeOS | inconnue | recovery USB ChromeOS uniquement si firmware intact |
| Maturité | méthode éprouvée côté USB par le dépôt de référence | aucune sur tarkin | aucune (MrChromebox : **non supporté sur ARM MediaTek**) |

**Conclusion : l'architecture A est la seule voie raisonnable.** Les architectures B et C
sont exclues tant qu'aucune preuve de compatibilité n'existe (règle n° 1 du projet).

## 3. Architecture A — déroulé cible

1. **USB d'abord (Phase 4)** : Kali complet sur stick (kernel devkeys, rootfs kali-rolling).
   Boot Ctrl+U, validation Wi-Fi/écran/clavier/touchpad/audio. *Un boot USB réussi ne
   prouve PAS l'installation interne.*
2. **Démonstration du boot interne (sûre)** — depuis ChromeOS VT2 :
   - sauvegardes dd + sha256 de p2 et p4 ;
   - écrire le kernel repacké (cmdline pointant vers le rootfs du stick USB) dans le slot
     kernel **inactif** (ex. p2 si l'actif est p4), `cgpt add -i 2 -S 0 -T 1 -P 15` ;
   - redémarrer : si le kernel ne démarre pas, **tries=1 épuise le compteur** et
     depthcharge retombe sur le kernel ChromeOS actif (repli automatique intégré) ;
   - si le boot interne est atteint → `verify.sh attest boot-internal-demonstrated`.
3. **Migration interne (Phase 5, verrouillée)** : depuis Kali USB booté, rétrécir STATE,
   créer `KERN-KALI` + `ROOT-KALI`, copier le rootfs, écrire le kernel interne
   (root=PARTUUID interne), priorités : ChromeOS 10 / Kali 15 (S=0,T=1 au premier boot,
   puis `cgpt add -S 1` après boot réussi). ChromeOS reste bootable (Ctrl+D).
4. **Repli permanent** : `uninstall.sh --disable-boot` (priorité 0 sur la partition KERN-KALI + `dev_boot_signed_only=1`).

## 4. Ce qui reste à démontrer (honnêteté technique)

- Le boot interne d'un kernel devkeys sur CET appareil (étape 2 ci-dessus) : **PROBABLE**,
  car la vérification devkeys est déjà démontrée sur la même chaîne de boot (USB), et la
  sélection par priorité GPT est le mécanisme standard de vboot — mais **non mesuré ici**.
- Le comportement de depthcharge avec 3 partitions kernel (stock ×2 + Kali) : sans preuve
  contraire connue, gardé en PROBABLE ; le test `tries=1` l'établit sans risque.
