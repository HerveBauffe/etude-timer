# Cartes du jour, temps étudié dans le Planning, espacement des Stats : plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Refaire les trois cartes sous le minuteur (carte du jour, tas de galets du jour, examen), montrer le temps étudié par cours dans le Planning, et corriger l'espacement des titres des Stats.

**Architecture:** Deux nouveaux calculs purs dans `lib/core/` (galets du jour dans `motivation.dart`, répartition du temps d'un jour dans `day_study.dart`), testés unitairement ; puis les widgets `lib/ui/` les affichent. Aucune donnée nouvelle, rien dans la synchro.

**Tech Stack:** Flutter / Dart, `flutter_test`, `CustomPaint`.

**Spec:** `docs/superpowers/specs/2026-12-20-today-cards-planning-studied-design.md`

## Global Constraints

- Branche `feat/today-cards` depuis `main` ; rien n'est poussé.
- Code, commentaires et textes d'interface en français. Ne pas lancer `dart format`.
- `lib/core/` sans import Flutter.
- Aucune couleur hex hors de `lib/ui/theme.dart` : `GaletColors` et `courseColor(...)`.
- Pas d'animation continue sur l'écran minuteur ; seul le disque se reconstruit à chaque seconde (les cartes ne dépendent pas de `tick`).
- Les pauses ne comptent jamais : seulement `SessionKind.work`.
- Un galet = un bloc de travail complet (`settings.workMin`), comme `weeklyPebbles`.
- Plafond du tas : `cap = ceil(1,3 × objectifEnBlocs / 7)` (20 h, blocs de 25 → 48 → 9).
- Cartes au bureau : 112 dp (comme aujourd'hui), jusqu'à 150 dp quand la fenêtre est plus haute, seulement une fois le disque à 420. Téléphone : 100 dp fixe.
- Après chaque tâche : `flutter analyze` sans erreur et `flutter test` vert.
- Essai manuel : jamais sur `~/.config/etude-timer/data.json` (voir la passation : bundle copié hors de `build/` avec un `EtudeTimerData/` vide).

## Review Focus

1. Deux révisions du même cours le même jour, dont une cochée en premier par ordre alphabétique : le temps doit aller à la non cochée (sinon la carte du jour reste vide). Test dans la tâche 2.
2. Révision sans estimation à côté d'une révision estimée : aucun temps compté deux fois, les parts s'additionnent au total du jour. Test dans la tâche 2.
3. Semaine très en retard (`toPace` > plafond) : le tas ne dépasse pas le plafond, le texte garde le vrai nombre. Tests dans les tâches 1 et 4.
4. Petite fenêtre (cartes à 112 dp) : le contenu de la carte du jour tient sans débordement (étiquettes en capitales masquées sous 130 dp). Test dans la tâche 4.
5. Filtre de quadri : un cours masqué ne doit apparaître ni dans le tas, ni dans les lignes « étudié » du Planning, ni dans le total du jour. Test dans la tâche 5.

---

### Task 1: Galets du jour (`lib/core/motivation.dart`)

**Files:**
- Modify: `lib/core/motivation.dart` (après `weeklyPebbles`)
- Test: `test/motivation_test.dart` (nouveau `group('todayPebbles')`)

**Interfaces:**
- Produces:
  ```dart
  class TodayPebbles {
    final List<String> courseIds; // un id de cours par galet gagné aujourd'hui (ordre de weeklyPebbles)
    final int toPace;             // vrai nombre de blocs à faire aujourd'hui (= blocksToStayOnPace)
    final int dashed;             // galets en pointillés dessinés = min(toPace, max(0, cap − done))
    final bool oneMore;           // dashed == 0 : un galet « Un de plus ? » au sommet
    final int weekDone;           // galets de la semaine (weeklyPebbles.courseIds.length)
    final int weekGoal;           // weeklyPebbles.goal
  }
  TodayPebbles todayPebbles(Iterable<Session> work, DateTime now,
      {required int goalMinutes, required int blockMinutes});
  int pebbleCap(int goalBlocks); // ceil(1,3 × goalBlocks / 7), au moins 1 ; entier : (13 * goalBlocks + 69) ~/ 70
  ```
  Égalité par valeur (`==`/`hashCode`), comme `Streak`.

- [ ] **Step 1: Tests** (horloge `now` du fichier = mardi 2026-12-01 14 h, helper `sess`)
  - `pebbleCap` : `pebbleCap(48) == 9`, `pebbleCap(24) == 5`, `pebbleCap(3) == 1`, `pebbleCap(0) == 1`.
  - « galets gagnés aujourd'hui, en retard, plafonnés » : séances A lun. 50 min, A mar. 30 min, B mar. 25 min ; `goalMinutes: 1200, blockMinutes: 25` → `courseIds == ['A', 'B']`, `toPace == 10`, `dashed == 7`, `oneMore == false`, `weekDone == 4`, `weekGoal == 48`.
  - « dans le rythme : un de plus » : A mar. 75 min, `goalMinutes: 60` → `courseIds == ['A','A','A']`, `toPace == 0`, `dashed == 0`, `oneMore == true`.
  - « plafond atteint mais en retard » : A mar. 250 min (10 galets aujourd'hui), `goalMinutes: 1200` (plafond 9) → `toPace == 4`, `dashed == 0`, `oneMore == true`.
  - « lundi : seulement les séances du jour » : horloge lundi 2026-11-30 ; séances dim. 29 (60 min) et lun. 30 (50 min) → `courseIds.length == 2`.
  - « une pause ne donne pas de galet » : séance `kind: SessionKind.brk` mar. 60 min seule → `courseIds` vide.
- [ ] **Step 2:** `flutter test test/motivation_test.dart` → échec (symboles absents).
- [ ] **Step 3:** Implémenter. `done` = galets de `weeklyPebbles(work, now)` moins galets de `weeklyPebbles(work sans les séances dont date == dateKey(now), now)`, par cours (différence des comptes par id, dans l'ordre de `courseIds` de la semaine) ; `toPace` = `blocksToStayOnPace` de l'appel complet ; `cap = pebbleCap(goal)`.
- [ ] **Step 4:** `flutter test test/motivation_test.dart` → vert.
- [ ] **Step 5:** Commit `feat(core): today's pebbles with a cap on the pile`.

### Task 2: Répartition du temps d'un jour (`lib/core/day_study.dart`)

**Files:**
- Create: `lib/core/day_study.dart`
- Test: `test/day_study_test.dart`

**Interfaces:**
- Produces:
  ```dart
  /// date AAAA-MM-JJ → (id de cours → secondes de travail). Pauses ignorées.
  Map<String, Map<String, int>> secondsByDateAndCourse(Iterable<Session> work);

  class PlanFill { final PlanItem plan; final int seconds; }
  class DayStudy {
    final List<PlanFill> fills;                               // révisions du jour, ordre de [plans]
    final List<({String courseId, int seconds})> unplanned;   // cours étudiés sans révision ce jour, secondes décroissantes puis id
    final int totalSeconds;                                   // somme de tout [byCourse]
  }
  /// [plans] : éléments du jour déjà filtrés et triés (plansOn) ; les examens sont ignorés.
  /// [byCourse] : secondesByDateAndCourse(...)[date] (vide si absent).
  DayStudy dayStudy(List<PlanItem> plans, Map<String, int> byCourse);

  /// Révision mise en avant sur la carte du jour : première non cochée, sinon dernière cochée ;
  /// [others] = nombre des autres révisions du jour. Null s'il n'y a aucune révision.
  ({PlanItem plan, int others})? todayRevision(List<PlanItem> plans);
  ```

- [ ] **Step 1: Tests** (révisions construites avec `PlanItem(...)` ; temps en minutes × 60)
  - « deux révisions du même cours remplies dans l'ordre » : R1 est. 60, R2 est. 120, 150 min → 60 et 90 min.
  - « la cochée passe après la non cochée » : « A » cochée est. 60, « B » non cochée est. 60, 90 min → B 60, A 30.
  - « le surplus va à la dernière non cochée servie » : une révision est. 60, 100 min → 100.
  - « sans estimation : prend le reste après les estimées » : « A » est. 60, « B » sans estimation, 100 min → A 60, B 40 ; somme des parts == 6000.
  - « seulement sans estimation » : deux révisions sans estimation, 50 min → la première non cochée 50, l'autre 0.
  - « cours non prévus, tri décroissant » : révision du cours A ; temps A 30, B 20, C 40 → `unplanned` = C 40, B 20 ; `totalSeconds` == 90 min.
  - « examen ignoré » : un examen du cours A et 30 min de A → `fills` vide, A dans `unplanned`.
  - `secondsByDateAndCourse` : deux séances du même cours le même jour s'additionnent, une pause est ignorée.
  - `todayRevision` : [cochée « A », non cochée « B », non cochée « C »] → B, others 2 ; toutes cochées → la dernière ; aucune révision (examen seul) → null.
- [ ] **Step 2:** `flutter test test/day_study_test.dart` → échec.
- [ ] **Step 3:** Implémenter. Répartition par cours (algorithme fixé par la spec) :
  ```
  restant = byCourse[cours] ; parts = 0 pour chaque révision du cours
  passe 1 : révisions non cochées AVEC estimation, ordre de plans : part = min(restant, est*60)
  passe 2 : révisions cochées AVEC estimation, idem
  si restant > 0, il va entièrement à la première trouvée de :
    première non cochée SANS estimation ; dernière non cochée AVEC estimation ;
    première cochée SANS estimation ; dernière cochée AVEC estimation
  ```
  Un cours avec des révisions n'apparaît jamais dans `unplanned`.
- [ ] **Step 4:** `flutter test test/day_study_test.dart` → vert.
- [ ] **Step 5:** Commit `feat(core): split a day's study time over its revisions`.

### Task 3: Hauteur variable des cartes et teinte du jour (`layout.dart`, `theme.dart`)

**Files:**
- Modify: `lib/ui/layout.dart` (`TimerLayout`, `timerLayoutFor`)
- Modify: `lib/ui/screens/timer_screen.dart` (la rangée de cartes prend `layout.cardsHeight`)
- Modify: `lib/ui/theme.dart` (`GaletColors`)
- Test: `test/layout_test.dart`, `test/theme_test.dart`

**Interfaces:**
- Produces:
  - `const double kCardsMaxHeight = 166;` (cartes de 150 + marge 16) ; `kCardsHeight` (128) et `kCompactCardsHeight` (112) inchangés et gardent leur rôle dans les seuils.
  - `TimerLayout.cardsHeight` (double, hauteur de la rangée affichée, marge comprise ; 0 sans cartes), dans `==`, `hashCode`, `toString`.
  - Bureau : `cardsHeight = kCardsHeight + clamp(available − kDiscMax, 0, kCardsMaxHeight − kCardsHeight)` où `available` est la hauteur laissée au disque avec la rangée de 128 ; le disque est calculé ensuite avec la vraie hauteur de rangée (il reste à 420 dans ce cas). Téléphone : `kCompactCardsHeight`.
  - `Color GaletColors.dayTint(int level)` : niveau 0 → `panel` ; niveaux 1–4 → `Color.lerp(panel, chart, t)` avec `t` = 0,06 / 0,10 / 0,14 / 0,18.

- [ ] **Step 1: Tests**
  - Les tests existants de `layout_test.dart` restent verts sans changement de valeurs (les `TimerLayout(...)` construits à la main reçoivent `cardsHeight`).
  - « fenêtre par défaut : cartes à 112 » : `timerLayoutFor(Size(904, 736), markerLines: 1).cardsHeight == kCardsHeight`.
  - « fenêtre haute : cartes jusqu'à 150 » : avec `markerLines: 1`, hauteur `hdr1 + kControlsHeight + kDiscMax + kCardsHeight + 20` → `cardsHeight == kCardsHeight + 20`, `discSize == kDiscMax` ; hauteur 1200 → `cardsHeight == kCardsMaxHeight`, `discSize == kDiscMax`.
  - « 3 repères, 904 × 666 : cartes toujours affichées » : `cards` vrai, `cardsHeight == kCardsHeight`.
  - Téléphone : `timerLayoutFor(Size(400, 800), compact: true).cardsHeight == kCompactCardsHeight`.
  - `theme_test.dart` : `dayTint(0) == panel` ; `dayTint(4) != dayTint(1)` ; pour sombre et clair.
- [ ] **Step 2:** `flutter test test/layout_test.dart test/theme_test.dart` → échec.
- [ ] **Step 3:** Implémenter ; `timer_screen.dart` utilise `layout.cardsHeight` pour la rangée.
- [ ] **Step 4:** Les deux fichiers et `test/widgets/timer_screen_test.dart` → vert.
- [ ] **Step 5:** Commit `feat(ui): timer cards grow with the window, day tint colour`.

### Task 3 bis: Place gagnée autour du disque (`layout.dart`, `timer_screen.dart`)

Spec, section 2 bis. À faire juste après la tâche 3 (même fonction `timerLayoutFor`).

**Files:**
- Modify: `lib/ui/layout.dart` (`timerLayoutFor`, nouvelle constante)
- Modify: `lib/ui/screens/timer_screen.dart` (`_body` : espace du disque, ligne des repères)
- Test: `test/layout_test.dart`, `test/widgets/timer_screen_test.dart`

**Interfaces:**
- Produces:
  - `const double kDiscFootprint = 376 / 420;` hauteur réservée = `discSize * kDiscFootprint`.
  - `timerLayoutFor(Size area, {int markerLines = 0, bool compact = false, bool markersRow = true})` : `markersRow: false` (aucun cours choisi) → l'en-tête vaut `kHeaderShort` même quand `note` est vrai.
  - `TimerLayout.discSpace` (double) : hauteur réservée au disque (`discSize * kDiscFootprint`), dans `==`/`hashCode`/`toString`.
  - Calcul : la hauteur disponible `available` (comme aujourd'hui) devient la hauteur réservée ; `discSize = clamp(min(kDiscMax, w, available / kDiscFootprint), …)` avec les mêmes bornes qu'aujourd'hui ; les tests de seuil (`cards`) comparent `available` à `kDiscMinWithCards * kDiscFootprint` ; l'excédent pour les cartes (tâche 3) = `available − kDiscMax * kDiscFootprint`.
  - `timer_screen.dart` : le disque est posé dans un `SizedBox(height: layout.discSpace)` avec `OverflowBox` centré à `layout.discSize` (pas de découpe), et la zone des repères n'est pas construite quand `course == null` ; `timerLayoutFor(..., markersRow: course != null)`.

- [ ] **Step 1: Tests**
  - Ajuster les valeurs en dur de `layout_test.dart` qui dépendent de la hauteur du disque (attendre `discSpace`/`discSize` recalculés avec `kDiscFootprint`), sans changer ce que chaque test vérifie.
  - « fenêtre par défaut : disque plus grand qu'avant » : `timerLayoutFor(Size(904, 736), markerLines: 1).discSize > 736 - hdr1 - kControlsHeight - kCardsHeight`.
  - « sans cours : pas de ligne de repères » : `timerLayoutFor(Size(904, 736), markersRow: false).discSize > timerLayoutFor(Size(904, 736), markerLines: 0).discSize`.
  - « 3 repères, 904 × 666 : cartes affichées, disque ≥ 205 » : `cards` vrai, `discSize >= 205`.
  - `timer_screen_test.dart` : à 1280 × 920 sans cours, `find.text('+ repère')` absent ; après `c.selectCourse(...)`, présent ; `tester.takeException()` null dans les deux cas.
- [ ] **Step 2:** échec. **Step 3:** implémenter. **Step 4:** `flutter test test/layout_test.dart test/widgets/` → vert.
- [ ] **Step 5:** Commit `feat(ui): reclaim the disc margin and the empty marker row`.

### Task 4: Les trois cartes (`widgets/motivation_cards.dart`)

**Files:**
- Modify: `lib/ui/widgets/motivation_cards.dart` (réécrit les cartes ; `_JarPainter` remplacé par `_PilePainter`, `_StreakCard` supprimée)
- Create: `lib/ui/widgets/plan_actions.dart`
- Modify: `lib/ui/screens/planning_screen.dart` (`_add` utilise `plan_actions.dart`)
- Test: `test/widgets/motivation_cards_test.dart` (tests existants des cartes galets/série adaptés ou remplacés)

**Interfaces:**
- Consumes: `todayPebbles`, `pebbleCap` (tâche 1) ; `secondsByDateAndCourse`, `dayStudy`, `todayRevision` (tâche 2) ; la rangée reçoit sa hauteur de `TimerLayout.cardsHeight` (tâche 3) ; les cartes s'adaptent à la hauteur reçue (`LayoutBuilder`) ; `studyStreak`, `examProgress` existants.
- Produces:
  ```dart
  /// Ouvre la boîte « nouvel élément » du planning et crée l'élément. Renvoie sa date, ou null
  /// (annulé, ou aucun cours visible : message « Aucun cours en … » comme aujourd'hui).
  Future<String?> addPlanWithDialog(BuildContext context, AppController c,
      {required PlanKind kind, required String date});
  ```
  Clés de widgets : `ValueKey('card-today')`, `ValueKey('card-week')`, `ValueKey('card-exam')`.

Contenu des cartes : voir la spec, section 2 (textes exacts : « AUJOURD'HUI », « Rien de prévu aujourd'hui », « Planifier », « Encore N bloc(s) pour tenir tes 20 h », « Dans le rythme. Un de plus ? », « Semaine : 23 sur 48 », « PROCHAIN EXAMEN »). Ordre bureau : jour (flex 160), semaine (100), examen (100) ; sans examen, jour et semaine seulement. Téléphone : liste horizontale, largeurs 300 / 240 / 240.

- [ ] **Step 1: Tests widgets** (helper `_pump` existant ; ajouter un paramètre `plans` si besoin)
  - « carte du jour : révision prévue, remplissage et ▶ » : révision « Chapitre 3 » du cours Algèbre aujourd'hui (mar. 1/12) est. 60, 30 min d'Algèbre aujourd'hui → textes « Chapitre 3 », « 30 min faites » ; tap sur l'info-bulle « Réviser Algèbre » → `c.selectedCourseId` = Algèbre.
  - « carte du jour : +1 » : deux révisions aujourd'hui → texte « +1 ».
  - « carte du jour sans révision : temps du jour et Planifier » : aucune révision ; 30 min d'Algèbre aujourd'hui → « Rien de prévu aujourd'hui », ligne contenant « Algèbre » et « 30 min » ; tap « Planifier » ouvre un `AlertDialog`/`Dialog` (la boîte du planning).
  - « carte semaine : galets du jour et vrai nombre » : données du helper (3 galets de semaine, 1 galet aujourd'hui) → « 1 galet », texte contenant « Encore 4 blocs pour tenir tes 10 h », « Semaine : 3 sur 24 ».
  - « carte semaine : en retard, texte non plafonné » : objectif 20 h (`settings.weeklyGoalMinutes = 1200`), mardi, sans séance (`withData: false`) → texte contenant « Encore 14 blocs » (le tas en dessine 9 ; le texte suffit au test).
  - « carte examen » : examen dans 12 jours → « 12 jours » et le nom ; pas de `card-exam` sans examen.
  - « téléphone : ordre jour, semaine, examen » (compact).
  - « aucun débordement » : rangée de 112 dp (cartes enveloppées dans `SizedBox(height: 112)`), de 150 dp, et téléphone 400 de large (100 dp) : `tester.takeException()` est null ; à 112, « AUJOURD'HUI » absent ; à 150, présent.
- [ ] **Step 2:** `flutter test test/widgets/motivation_cards_test.dart` → échec.
- [ ] **Step 3:** Implémenter `plan_actions.dart` (logique déplacée de `_PlanningScreenState._add` : options de cours visibles, `promptPlan`, `c.store.addPlan`) puis les cartes. Le tas : `_PilePainter(colors, dashed, oneMore, …)`, rangées de largeur décroissante depuis le bas, rotation déterministe par indice comme `_JarPainter`, galets réduits si le tas ne tient pas, jamais sous 60 % de leur taille. `_PlanningScreenState._add` appelle `addPlanWithDialog` puis garde son déplacement sur la date créée.
- [ ] **Step 4:** `flutter test test/widgets/` → vert (les tests du planning `planning_revision_test.dart` couvrent le `_add` déplacé).
- [ ] **Step 5:** Commit `feat(ui): today, week-pile and exam cards under the timer`.

### Task 5: Planning, vue mois au bureau

**Files:**
- Modify: `lib/ui/screens/planning_screen.dart` (`_monthBody`, `_monthCellBody`, `_chip`)
- Test: `test/widgets/planning_studied_test.dart` (nouveau ; helper `pumpPlanning`, aujourd'hui = dim. 20/12/2026)

**Interfaces:**
- Consumes: `secondsByDateAndCourse`, `dayStudy` (tâche 2) ; `heatLevel` (stats.dart) ; `GaletColors.dayTint` (tâche 3).

Calcul `secondsByDateAndCourse(workSessions(data, courseIds: c.visibleIds))` **une fois** par `build`, passé aux cases. Seulement pour `day <= today` ; jours futurs inchangés. Puce remplie : fond `courseColor(id)` à ~0,3 d'opacité sur la fraction `seconds / (estimatedMinutes*60)` (bornée à 1) ; libellé « Titre · 3 h 10 / 6 h », ou « Titre · 3 h 10 » sans estimation, ou titre seul si 0 s. Lignes « cours non prévus » : pastille, `c.store.courseById(id)?.name`, temps à droite. Limite 3 éléments (puces + lignes), puis « +N autre(s) ». Total du jour à droite du numéro (`formatMinutesLabel`), rien si 0. Fond : `dayTint(heatLevel(total ~/ 60))` si non survolé et total > 0.

- [ ] **Step 1: Tests**
  - « révision passée remplie » : révision « Slides 1-5 » le 19/12 est. 360, séance du cours 190 min le 19 → texte « Slides 1-5 · 3 h 10 / 6 h » ; total « 3 h 10 » dans la case.
  - « cours non prévu » : 60 min d'un autre cours le 17/12 sans révision → ligne avec son nom et « 1 h ».
  - « jour futur inchangé » : révision le 22/12 est. 60 et (impossible d'avoir du temps futur) → libellé de la puce inchangé (« Titre · 1 h » comme aujourd'hui).
  - « limite de 3 éléments, lignes comprises » : 2 révisions + 2 cours non prévus le 18 → « +1 autre ».
  - « filtre de quadri » : cours du Q2 avec 60 min le 17, filtre Q1 → ni ligne, ni total ce jour-là.
- [ ] **Step 2:** `flutter test test/widgets/planning_studied_test.dart` → échec.
- [ ] **Step 3:** Implémenter.
- [ ] **Step 4:** `flutter test test/widgets/` → vert (glisser-déposer et mise en évidence inchangés).
- [ ] **Step 5:** Commit `feat(ui): studied time per course in the Planning month view`.

### Task 6: Planning, vue semaine et liste du téléphone

**Files:**
- Modify: `lib/ui/screens/planning_screen.dart` (`_weekBody`, `_weekCard`, `_compactMonthBody`)
- Test: `test/widgets/planning_studied_test.dart`

Même calcul que la tâche 5. `_weekCard` reçoit les secondes de sa révision (`PlanFill`) : barre de remplissage fine sous le sous-titre et « 3 h 10 / 6 h » dans le sous-titre (jours passés et aujourd'hui). Sous les cartes du jour : lignes des cours non prévus (même widget que la tâche 5, extrait en méthode commune) et « Total : 2 h 05 » si > 0. Le « — » d'un jour vide reste seulement s'il n'y a ni élément ni temps. Téléphone : la liste du jour choisi sous le calendrier compact reçoit la même chose ; les cases compactes ne changent pas.

- [ ] **Step 1: Tests**
  - « vue semaine : remplissage et cours non prévus » (1280 × 920, passer en vue semaine) : mêmes données que la tâche 5 → « 3 h 10 / 6 h » et la ligne du cours non prévu.
  - « téléphone : liste du jour choisi » (400 × 800) : taper le 19 → « 3 h 10 / 6 h » visible.
- [ ] **Step 2:** échec. **Step 3:** implémenter. **Step 4:** `flutter test test/widgets/` → vert.
- [ ] **Step 5:** Commit `feat(ui): studied time in the Planning week view and phone day list`.

### Task 7: Espacement des titres des Stats

**Files:**
- Modify: `lib/ui/screens/stats_screen.dart` (`section(...)` dans `build`)
- Test: `test/widgets/stats_screen_test.dart`

- [ ] **Step 1: Test** « titre et boutons séparés » (1280 × 920) : pour « Temps par cours », `t.getTopRight(find.text('Temps par cours')).dx + 12 <= t.getTopLeft(find.byType(SegmentedButton<String>)).dx`, et le bord droit du `SegmentedButton` est à moins de 30 px du bord droit de la carte de section. Même vérification à 400 de large : soit sur la même ligne avec ≥ 12 px, soit le bouton passe en dessous (son `dy` > celui du titre).
- [ ] **Step 2:** échec. **Step 3:** donner toute la largeur à l'en-tête de section (le `Wrap` dans un `SizedBox(width: double.infinity)`, `spacing: 12`). **Step 4:** vert.
- [ ] **Step 5:** Commit `fix(ui): space between Stats section titles and their controls`.

### Task 8: Finitions

- [ ] `flutter analyze` → « No issues found! » ; `flutter test` → tout vert.
- [ ] `CLAUDE.md` : dans la description de `motivation.dart`, mentionner `todayPebbles` (tas du jour plafonné) et le nouveau `day_study.dart` (répartition du temps d'un jour sur ses révisions, utilisé par la carte du jour et le Planning).
- [ ] `docs/superpowers/handoff-2026-12-20.md` : point B « FAIT sur `feat/today-cards` (à essayer puis fusionner) », sans autre réserve.
- [ ] Essai manuel sur un dossier de données vide copié (règles de la passation) : cartes à 1120 × 760 (112 dp) et fenêtre agrandie (jusqu'à 150 dp), Planning vue mois avec quelques séances.
- [ ] Commit `docs: today cards and studied time in Planning`.
- [ ] Relecture finale de toute la branche par un sous-agent neuf (modèle le plus capable), corriger Critical/Important.
