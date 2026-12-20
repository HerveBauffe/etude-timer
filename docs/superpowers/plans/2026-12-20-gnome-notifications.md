# Notifications GNOME Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Une seule notification par fin de phase sous GNOME, rattachée à Étude Timer et remplaçant la précédente, sans mise au premier plan de la fenêtre sous Linux.

**Architecture:** `AlertService.notify` construit les arguments de `notify-send` (indice `desktop-entry`, `--print-id`, `--replace-id`) et garde le dernier id ; le lanceur de processus devient injectable pour les tests. `AppController._alert` n'appelle plus `bringToFront` sous Linux.

**Tech Stack:** Dart/Flutter, `notify-send` (libnotify ≥ 0.7.10 pour `-p`/`-r`), `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-20-gnome-notifications-design.md`

## Global Constraints

- Indice exact : `--hint=string:desktop-entry:be.etudetimer.etude_timer` (APPLICATION_ID de `linux/CMakeLists.txt`).
- Urgence `critical` (la bannière reste à l'écran jusqu'à fermeture, choix de l'utilisateur).
- Windows garde `bringToFront` ; Android inchangé.
- Commentaires en français.

## Review Focus

- `notify-send` ancien qui refuse `--print-id` (code ≠ 0) → on relance sans `-p`/`-r`, la notification part quand même (test Task 1).
- Sortie de `--print-id` vide ou non numérique → pas de `--replace-id` la fois suivante, pas d'exception (test Task 1).
- `notify-send` absent (exception du lanceur) → aucune exception remontée (test Task 1).
- Deux alertes rapprochées : la seconde remplace la première grâce à l'id de la première (test Task 1).
- Pendant `_restoring`, toujours aucune alerte (comportement existant, inchangé).

---

### Task 1: `AlertService.notify` — indice, remplacement, repli

**Files:**
- Modify: `lib/platform/alerts.dart`
- Test: `test/alerts_test.dart` (nouveau)

**Interfaces:**
- Produces: `typedef ProcessRunner = Future<ProcessResult> Function(String exe, List<String> args);`
  `AlertService({ProcessRunner? run, bool? linux})` — par défaut `Process.run` et `Platform.isLinux`. `playSound` utilise le même `run`.

- [ ] **Step 1: Write the failing tests** (`test/alerts_test.dart`, faux lanceur qui enregistre les appels et renvoie des `ProcessResult` scriptés)

  - `notify envoie l'indice desktop-entry et --print-id` : premier appel = `notify-send` avec args contenant `--app-name=Étude Timer`, `--hint=string:desktop-entry:be.etudetimer.etude_timer`, `--urgency=critical`, `--print-id`, puis `title`, `body` en dernier ; aucun `--replace-id`.
  - `la notification suivante remplace la précédente` : 1er résultat stdout `'42\n'` ; 2e appel contient `--replace-id=42`.
  - `repli sans -p/-r si notify-send les refuse` : 1er résultat exitCode 1 → 2e appel sans `--print-id` ni `--replace-id`, avec l'indice et `title`/`body`.
  - `sortie non numérique : pas de --replace-id ensuite` : stdout `''` puis 2e notify → pas de `--replace-id`.
  - `notify-send absent : pas d'exception` : le lanceur lève `ProcessException` → `notify` se termine normalement.
  - `hors Linux : aucun appel` : `AlertService(linux: false)` → 0 appel.

- [ ] **Step 2: Run tests to verify they fail**

  Run: `flutter test test/alerts_test.dart`
  Expected: FAIL (constructeur sans paramètres `run`/`linux`).

- [ ] **Step 3: Implement in `lib/platform/alerts.dart`**

  Champ `int? _lastId`. Arguments : `--app-name=Étude Timer`, l'indice, `--urgency=critical`, `--print-id`, `--replace-id=$_lastId` si non null, `title`, `body`. Code 0 → `_lastId = int.tryParse(stdout.trim())`. Code ≠ 0 → une relance sans `--print-id`/`--replace-id` (et `_lastId = null`). Timeout 5 s conservé ; toute exception avalée. Mettre à jour le commentaire de classe (plus de mise au premier plan sous Linux).

- [ ] **Step 4: Run tests to verify they pass**

  Run: `flutter test test/alerts_test.dart && flutter analyze`
  Expected: PASS, `No issues found!`

- [ ] **Step 5: Commit**

  ```bash
  git add lib/platform/alerts.dart test/alerts_test.dart
  git commit -m "fix(linux): notifications grouped under the app and replaced, no duplicate"
  ```

### Task 2: plus de mise au premier plan sous Linux + essai GNOME

**Files:**
- Modify: `lib/ui/controller.dart:664-670` (`_alert`)

- [ ] **Step 1: Implement** — dans `_alert`, appeler `window.bringToFront()` seulement si `!Platform.isLinux` ; commentaire : sous GNOME, le focus refusé produit une notification « est prêt » en double, et la notification suffit.

- [ ] **Step 2: Run the suite**

  Run: `flutter analyze && flutter test`
  Expected: `No issues found!`, tous les tests passent.

- [ ] **Step 3: Essai réel sous GNOME** — `flutter run -d linux`, Réglages : durée de travail minimale (ou pause courte), lancer un bloc, passer sur une autre fenêtre. Attendu : une seule notification « … min atteintes », listée sous Étude Timer ; à la fin de la pause, « Pause terminée » remplace la précédente ; la fenêtre ne passe pas au premier plan.

- [ ] **Step 4: Commit**

  ```bash
  git add lib/ui/controller.dart docs/superpowers/specs/2026-12-20-gnome-notifications-design.md docs/superpowers/plans/2026-12-20-gnome-notifications.md
  git commit -m "fix(linux): phase end no longer brings the window to the front"
  ```
