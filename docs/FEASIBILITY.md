# FEASIBILITY.md — Verdict de faisabilité (Phase 2, ACTION 6)

**Date : 2026-11-29. Verdict : l'objectif « Kali ARM64 principal sur eMMC » est
RÉALISABLE par l'architecture A (boot ChromeOS conservé, kernel repacké devkeys),
avec un verrou de sécurité jusqu'à démonstration du boot interne. Aucun remplacement
de firmware n'est possible ou nécessaire.**

## 1. Verdicts par architecture

| Architecture | Verdict | Base |
|---|---|---|
| **A — Kali sur eMMC, boot ChromeOS conservé** | **PROBABLE (forte) → CONFIRMÉ après le test de boot interne** | mécanisme devkeys/depthcharge démontré sur le CM1406 (USB) par le dépôt de référence ; sélection interne par priorité GPT = mécanisme standard vboot (docs ChromiumOS) |
| B — Bootloader ARM64 alternatif | BLOQUÉE | pas de bootloader alternatif documenté pour tarkin ; DT tarkin absent du kernel mainline (mt8189.dtsi + Genio EVK uniquement) |
| C — Remplacement firmware | IMPOSSIBLE / INTERDITE | aucun firmware ARM64 alternatif pour ce SoC ; MrChromebox ne supporte pas les Chromebooks ARM MediaTek ; brick sans récupération |

## 2. Les trois indépendances (rappel du cahier des charges)

1. **Indépendance du rootfs** : Kali kali-rolling arm64 sur sa propre partition, APT
   officiel, XFCE, user+sudo → atteinte dès le test USB (Phase 4).
2. **Indépendance du système d'exploitation** : Kali ne s'appuie plus sur ChromeOS au
   quotidien (kernel ChromeOS conservé = firmware-like, comme le dépôt de référence) →
   atteinte en Phase 4/5.
3. **Indépendance de la chaîne de démarrage** : ne plus dépendre du bootloader
   ChromeOS → **non visée** (exclue avec l'archi B/C) ; documentée comme limite assumée.

## 3. Critères de réussite finaux (état actuel)

| # | Critère | État |
|---|---|---|
| 1 | Modèle de carte identifié | PARTIAL — tarkin CONFIRMÉ (famille) ; HWID de CET appareil à collecter VT2 |
| 2 | SoC confirmé | PASS — MT8189 / Kompanio 540 |
| 3 | Système ARM64 | PASS — aarch64 (ASUS + dépôt) |
| 4 | Rootfs Kali fonctionnel | PARTIAL — pipeline prêt (debootstrap kali-rolling), à exécuter |
| 5 | Kernel compatible | PARTIAL — kernel ChromeOS réutilisé + modules/firmware copiés (méthode prouvée sur Arch) |
| 6 | Mécanisme de démarrage validé | PARTIAL — devkeys/Ctrl+U CONFIRMÉ (USB) ; boot interne à démontrer (protocole tries=1) |
| 7 | Kali démarre depuis l'eMMC | BLOCKED — Phase 5 verrouillée |
| 8 | ChromeOS non nécessaire au quotidien | BLOCKED — dépend de #7 |
| 9 | Stockage interne accessible | PROBABLE — eMMC montable depuis Kali USB (`ro,noload` démontré sur les partitions ChromeOS) |
| 10 | Wi-Fi | PROBABLE — MT7925 confirmé fonctionnel (dépôt) ; à re-mesurer sur Kali |
| 11 | Clavier | PROBABLE — confirmé sur boot USB du dépôt |
| 12 | Pavé tactile | PROBABLE — rebind hid-multitouch + quirks (méthode à porter sous Debian) |
| 13 | Environnement graphique | PROBABLE — XFCE/llvmpipe v1 ; GPU libmali = v2 |
| 14/15 | Redémarrage / extinction | PROBABLE — systemd standard ; suspend exclu |
| 16 | Procédure de récupération | PASS — `recovery.sh plan` + repli automatique tries=1 + recovery USB ChromeOS |

La présence de fichiers Kali sur l'eMMC ne prouvera rien : seul un boot réel
vaut PASS (règle du projet). Aucun statut n'a été transformé en PASS par déduction.

## 4. Risques principaux et parades

| Risque | Niveau | Parade |
|---|---|---|
| Boot figé (keyblock flags ≠ 0) | éliminé | `--flags 0` codé en dur dans configure-boot.sh |
| Kernel Kali interne ne boot pas | faible | `-S 0 -T 1` → repli automatique ChromeOS |
| STATE rétréci casse ChromeOS | faible→moyen | resize offline depuis Kali USB, sauvegarde dd préalable, recovery USB |
| Perte de données personnelles | réel | sauvegarde Files/Drive **avant** dev-mode et avant migration |
| Dev-mode = vérification affaiblie | assumé | `uninstall.sh --disable-boot` / `recovery.sh harden` |
| Wi-Fi monitor/injection indisponible | à mesurer | tests Phase 4, pas de promesse (COMPATIBILITY.md) |

## 5. Décisions techniques majeures (hypothèse→preuve→conclusion)

1. **Hypothèse** : carte tarkin/MT8189. **Preuve** : `notes/tarkin-findings.md` du dépôt
   (sortie collectée sur un CM1406 réel) + fiche ASUS (Kompanio 540, Mali-G57 MC2) +
   SBCwiki (Kompanio 540 = MT8189). **Conclusion** : hypothèse VALIDÉE, à re-mesurer
   sur l'appareil (`identify-board.sh`).
2. **Hypothèse** : kernel ChromeOS réutilisable pour Kali. **Preuve** : le dépôt
   démarre Arch (glibc/userspace différents) avec le même kernel + modules copiés.
   **Conclusion** : méthode portée vers kali-rolling (PROBABLE, test Phase 4).
3. **Hypothèse** : boot interne possible sans flashage. **Preuve** : vérification devkeys
   démontrée sur la même chaîne depthcharge + sélection GPT par priorité (docs ChromiumOS
   *Disk Format*). **Conclusion** : PROBABLE — protocole de démonstration sans risque
   (slot inactif, tries=1) défini dans BOOT.md §3-2.
