# Planning : vue glissante, mise en évidence, glisser-déposer — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Vue « Mois » glissante (semaine passée + courante + 3 suivantes) avec mois complets aux flèches, mise en évidence des révisions du cours d'un examen touché, et glisser-déposer des révisions entre jours.

**Architecture:** Fonctions pures dans `lib/core/planning.dart` (`rollingWeeks`) et `DataStore.movePlan` ; tout le reste dans `lib/ui/screens/planning_screen.dart` (état `_month`, `_focusExamId`, `Draggable`/`DragTarget`). `PlanningScreen` reçoit une horloge injectable pour les tests.

**Tech Stack:** Flutter (`Draggable`, `LongPressDraggable`, `DragTarget`), `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-20-planning-rolling-highlight-drag-design.md`

## Global Constraints

- Pas de couleur hexadécimale hors `lib/ui/theme.dart` (utiliser `scheme`, `GaletColors`, `courseColor`).
- Chaînes et commentaires en français.
- Pas d'animation continue ; pas de nouveau champ de donnée ni de paquet.
- Vue « Semaine » : navigation inchangée.
- Les examens ne sont jamais déplaçables.

## Review Focus

- Fenêtre glissante à cheval sur deux années (fin décembre → janvier) : titre « 7 déc. – 10 janv. » et dates correctes (test Task 1 + Task 2).
- Aujourd'hui un dimanche ou un lundi : la semaine « courante » est bien lundi→dimanche contenant aujourd'hui (test Task 1).
- Déposer une révision sur son propre jour ou hors cible : rien n'est déplacé, l'édition s'ouvre seulement sur téléphone (appui long) (test Task 4).
- Mise en évidence active, puis changement de vue (Semaine ↔ Mois) : elle reste cohérente ou se désactive sans erreur (test Task 3).
- Révision faite (`done`) déplacée : reste faite (test Task 1, `movePlan`).

---

### Task 1: `rollingWeeks` et `DataStore.movePlan`

**Files:**
- Modify: `lib/core/planning.dart`, `lib/core/data_store.dart`
- Test: `test/quadri_planning_test.dart` (ou nouveau `test/planning_test.dart`), `test/store_test.dart`

**Interfaces:**
- Produces: `List<List<DateTime>> rollingWeeks(DateTime today)` — 5 lignes de 7 jours, du lundi de la semaine précédant celle de `today` au dimanche de la 3ᵉ semaine suivante.
- Produces: `void movePlan(String id, String date)` dans `DataStore` — change seulement `date` d'une **révision** via `_edit` (ignore les examens et les ids inconnus ; ne change rien si la date est identique).

- [ ] **Step 1: Write the failing tests**
  - `rollingWeeks : dimanche 20/12/2026` → 5 lignes ; `first.first == DateTime(2026,12,7)`, `last.last == DateTime(2027,1,10)` ; chaque ligne commence un lundi.
  - `rollingWeeks : lundi 14/12/2026` → `first.first == DateTime(2026,12,7)`.
  - `movePlan déplace une révision et garde done` : révision `done: true` au 2026-12-20 → `movePlan(id, '2026-12-22')` → date `2026-12-22`, `done` vrai, `updatedAt` changé.
  - `movePlan ignore un examen` : examen → date inchangée.
- [ ] **Step 2: Run** `flutter test test/quadri_planning_test.dart test/store_test.dart` — Expected: FAIL (fonctions absentes).
- [ ] **Step 3: Implement** les deux fonctions (réutiliser `startOfWeek`).
- [ ] **Step 4: Run** les mêmes tests — Expected: PASS ; `flutter analyze` → `No issues found!`
- [ ] **Step 5: Commit** `feat(planning): rolling five-week window and movePlan`

### Task 2: vue « Mois » glissante + mois complets aux flèches

**Files:**
- Modify: `lib/ui/screens/planning_screen.dart`
- Test: `test/widgets/planning_rolling_test.dart` (nouveau, même échafaudage que `planning_revision_test.dart`)

**Interfaces:**
- Consumes: `rollingWeeks(today)`.
- Produces: `PlanningScreen({required AppController c, DateTime Function()? now})` — `now` par défaut `DateTime.now`, utilisé partout où l'écran lit la date du jour (`_today`, prochain examen).
- État : `DateTime? _month` — null = vue glissante, sinon le 1ᵉʳ du mois complet affiché. `_anchor` ne sert plus qu'à la vue Semaine.

- [ ] **Step 1: Write the failing widget tests** (horloge fixée au 2026-12-20 12:00, 1280×920)
  - `vue mois par défaut : fenêtre glissante` : texte `7 déc. – 10 janv.` présent ; une révision datée 2027-01-08 est visible, une datée 2026-12-01 ne l'est pas.
  - `› ouvre janvier puis février` : tap tooltip `Mois suivant` → `Janvier 2027` ; encore → `Février 2027`.
  - `‹ ouvre décembre puis novembre` : depuis la vue glissante → `Décembre 2026`, puis `Novembre 2026`.
  - `Aujourd'hui revient à la vue glissante` : après › , tap `Aujourd'hui` → `7 déc. – 10 janv.`.
  - `téléphone (400×800) : même fenêtre, jour choisi = aujourd'hui` : titre glissant présent et `dim. 20 déc.` (format actuel `weekdaysFrShort` + jour + mois) affiché sous la grille.
- [ ] **Step 2: Run** `flutter test test/widgets/planning_rolling_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement**
  - Lignes affichées : `_month == null ? rollingWeeks(today) : monthGrid(_month)`. En vue glissante, toutes les cases ont le fond « dans le mois » ; en mois complet, règle actuelle.
  - `_shift(delta)` en vue Mois : depuis glissante, `delta>0` → mois suivant le mois courant, `delta<0` → mois courant ; sinon ±1 mois.
  - Titre glissant : `'${a.day} ${monthsFrShort[a.month-1]} – ${b.day} ${monthsFrShort[b.month-1]}'` (format exact des abréviations existantes, ex. « déc. »/« janv. » — vérifier `monthsFrShort` et ajuster le test à sa forme réelle).
  - « Aujourd'hui » : `_month = null`, `_anchor = _selected = today`.
  - `_effectiveSelected` / `_defaultDay` : en vue glissante, le jour choisi s'il est dans la fenêtre, sinon aujourd'hui.
- [ ] **Step 4: Run** les tests de la tâche + `flutter test test/widgets/planning_revision_test.dart` — Expected: PASS.
- [ ] **Step 5: Commit** `feat(planning): rolling month view, full months on the arrows`

### Task 3: mise en évidence des révisions du cours d'un examen

**Files:**
- Modify: `lib/ui/screens/planning_screen.dart`
- Test: `test/widgets/planning_focus_test.dart` (nouveau)

**Interfaces:**
- État : `String? _focusExamId` ; cours mis en évidence = `courseId` de cet examen (null si l'examen n'existe plus).
- Produces (pour Task 4) : `bool _dimmed(PlanItem p)` — vrai si une mise en évidence est active et `p` n'est ni l'examen choisi ni une révision de son cours.

- [ ] **Step 1: Write the failing widget tests** (cours A avec examen « Exam A » + révision « Rév A », cours B avec révision « Rév B », tous dans la fenêtre)
  - `toucher un examen estompe les autres cours` : tap `Exam A` → l'`Opacity` ancêtre de `Rév B` a `opacity < 1`, celle de `Rév A` vaut 1 ; aucun dialogue ouvert (`find.byType(AlertDialog)` vide).
  - `retoucher l'examen désactive` : 2ᵉ tap → toutes les opacités à 1.
  - `toucher une case vide désactive sans créer` : mise en évidence active, tap sur une case vide → opacités à 1, aucun dialogue.
  - `appui long sur un examen ouvre l'édition` : `longPress(Exam A)` → dialogue de plan affiché.
  - `passer en vue Semaine garde la mise en évidence` : active, tap `Semaine` → pas d'exception ; opacité de `Rév B` < 1 si visible.
- [ ] **Step 2: Run** `flutter test test/widgets/planning_focus_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** — tap examen : bascule `_focusExamId` (autre examen → bascule dessus) ; `onLongPress`/`onSecondaryTap` examen → `_edit`. Éléments : `Opacity(opacity: _dimmed(p) ? 0.3 : 1)` ; révision du cours choisi : contour 1,5 dp `GaletColors.of(context).ink` ; examen choisi : même contour. Tap sur case : si mise en évidence active → la désactiver seulement, sinon comportement actuel. S'applique aux puces (mois), cartes (semaine, liste compacte) et pastilles de la grille compacte (estompées si tous les éléments du jour sont estompés).
- [ ] **Step 4: Run** tests de la tâche + Task 2 — Expected: PASS.
- [ ] **Step 5: Commit** `feat(planning): tapping an exam highlights its course's revisions`

### Task 4: glisser-déposer des révisions

**Files:**
- Modify: `lib/ui/screens/planning_screen.dart`
- Test: `test/widgets/planning_drag_test.dart` (nouveau)

**Interfaces:**
- Consumes: `DataStore.movePlan(id, date)`, `_dimmed`.
- Données de glissement : `PlanItem` (seulement `!isExam`).

- [ ] **Step 1: Write the failing widget tests** (horloge 2026-12-20, révision « Rév » au 2026-12-21)
  - `bureau : glisser une révision sur un autre jour la déplace` (1280×920) : `t.drag` / gesture de la puce `Rév` vers le centre de la case du 23 → `store` : date `2026-12-23`.
  - `bureau : clic droit ouvre toujours l'édition` : `tap(buttons: kSecondaryButton)` → dialogue.
  - `téléphone : appui long puis dépôt sur un autre jour déplace` (400×800, vue Semaine ou liste compacte vers une case de la grille compacte) : `startGesture` → attendre `kLongPressTimeout` → `moveTo` case du 23 → `up` → date `2026-12-23`.
  - `téléphone : appui long relâché sur place ouvre l'édition` : même geste sans déplacement → date inchangée, dialogue ouvert.
  - `un examen ne se glisse pas` : glisser « Exam » vers un autre jour → date inchangée.
- [ ] **Step 2: Run** `flutter test test/widgets/planning_drag_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement**
  - Bureau (largeur ≥ 720, pas compact) : révisions enveloppées dans `Draggable<PlanItem>` ; téléphone : `LongPressDraggable<PlanItem>` à la place de `onLongPress` ; `onDragEnd`/`onDraggableCanceled` sans dépôt accepté → `_edit(p)` sur téléphone seulement.
  - `feedback` : la puce ou carte elle-même dans un `Material` à largeur fixe (pas d'animation continue) ; `childWhenDragging` : opacité 0,4.
  - Chaque case de jour (mois, grille compacte, ligne Semaine) dans un `DragTarget<PlanItem>` : `onWillAcceptWithDetails` → `!p.isExam && p.date != dateKey(day)` ; survol → fond `GaletColors.of(context).selected` ; `onAcceptWithDetails` → `c.store.movePlan(p.id, dateKey(day))`.
- [ ] **Step 4: Run** `flutter analyze && flutter test` — Expected: `No issues found!`, tout passe.
- [ ] **Step 5: Essai réel** `flutter run -d linux` (données portables, voir notifications) : glisser une révision, mise en évidence, flèches.
- [ ] **Step 6: Commit** `feat(planning): drag revisions between days`
