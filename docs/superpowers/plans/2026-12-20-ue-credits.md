# Crédits ECTS sur l'UE — plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** un champ facultatif « crédits » (ECTS) sur l'UE, affiché sur l'écran Cours, avec le total des crédits affichés sous chaque dossier.

**Architecture:** champ `int? credits` sur `UE` (fusion par entité existante, rien à changer dans `merge.dart`), écriture `DataStore.setUECredits`, calcul pur `folderCredits` dans `lib/core/catalog.dart`, puis entrée de menu + boîte numérique + texte « N ECTS » dans `courses_screen.dart`.

**Tech Stack:** Flutter / Dart, flutter_test.

**Spec:** `docs/superpowers/specs/2026-12-20-ue-credits-design.md`

## Global Constraints

- Code et interface en français ; pas de `dart format` ; pas de couleur hexadécimale hors `lib/ui/theme.dart`.
- `lib/core/` reste sans import Flutter.
- Crédits : entier, 1–60, null = non renseigné ; JSON tolérant (absent, non numérique ou ≤ 0 → null ; arrondi ; > 60 → 60).
- Format de données : reste en version 4.
- Total dossier : UE non archivées, dans le dossier ou ses sous-dossiers, visibles (`ueVisible`) avec le filtre de quadri en cours ; rien d'affiché si 0.
- Texte affiché : « 5 ECTS » (espace insécable non exigé).

## Review Focus

- Saisie « 0 », « 75 » ou vide dans la boîte : 0/vide retirent les crédits, 75 devient 60 (test store Task 1 + test widget Task 2).
- `credits` de type texte ou négatif dans `data.json` (édition à la main, autre appareil) : lu comme null, sans plantage (test JSON Task 1).
- Fusion entre deux appareils : la modification de crédits la plus récente gagne dans les deux sens (test merge Task 1).
- UE archivée ou masquée par le filtre Q2 dans un dossier : exclue du total (test `folderCredits` Task 1).
- Sous-dossier imbriqué : ses UE comptent dans le total du dossier parent (test `folderCredits` Task 1).

---

### Task 1: modèle, écriture et total (cœur)

**Files:**
- Modify: `lib/core/models.dart` (classe `UE`)
- Modify: `lib/core/data_store.dart` (près de `renameUE`, l. ~219)
- Modify: `lib/core/catalog.dart`
- Test: `test/credits_test.dart` (nouveau)

**Interfaces:**
- Produces: `UE.credits` (`int?`, paramètre nommé `credits` du constructeur) ; `void DataStore.setUECredits(String id, int? credits)` ; `int folderCredits(AppData d, String folderId, QuadriFilter f)` dans `catalog.dart`.

- [ ] **Step 1: Write the failing tests** dans `test/credits_test.dart` (patron de `test/store_test.dart` : `FakeClock`, `Device.create`) :
  - `'JSON : crédits lus, absents, invalides'` : `UE.fromJson({'id':'u','name':'A','credits':5}).credits == 5` ; `5.4` → 5 ; absent → null ; `'5'` → null ; `0` → null ; `-3` → null ; `99` → 60 ; `UE(id:'u', name:'A', credits: 5).toJson()['credits'] == 5`.
  - `'setUECredits : borne, efface, estampille'` : `setUECredits(ue.id, 5)` → 5 et `updatedAt` change (avancer `clock`) ; `75` → 60 ; `0` → null ; `null` → null ; relu depuis le disque après rechargement du store (patron de store_test pour recharger) → 5.
  - `'fusion : la modification la plus récente gagne, symétrique'` : deux devices partagent une UE (même id, copier via JSON), A met 5 puis, plus tard, B met 8 → `mergeData(a, b, now:)` et `mergeData(b, a, now:)` donnent tous deux 8.
  - `'folderCredits : sous-dossiers, archives, filtre'` : dossier Année › sous-dossier Q1 ; UE P (5 crédits, cours Q1) dans Q1, UE M (3 crédits, cours Q2) dans Année, UE X (4 crédits, archivée) dans Année, UE sans crédits dans Q1. `folderCredits(d, annee, QuadriFilter.both) == 8` ; `q1` filtre → 5 ; `q2` → 3 ; `folderCredits(d, q1Folder, both) == 5` ; dossier vide → 0.

- [ ] **Step 2: Run** `flutter test test/credits_test.dart` — Expected: FAIL (compilation : `credits` / `setUECredits` / `folderCredits` inconnus).

- [ ] **Step 3: Implement.** `UE` : champ `int? credits`, normalisé par une fonction privée `int? _credits(Object? v)` dans models.dart (`v is num` → `round()`, ≤ 0 → null, `clamp(1, 60)`), utilisée aussi par le constructeur pour que le store et le JSON bornent pareil ; clé `'credits'` dans `toJson`. `setUECredits` via `_edit(data.ues, id, (u, _) => u.credits = ...)`. `folderCredits` : même parcours des descendants que `folderVisible`, somme des `credits ?? 0` des UE `!archived && ueVisible(d, u, f)`.

- [ ] **Step 4: Run** `flutter test test/credits_test.dart` puis `flutter test` — Expected: tout PASS.

- [ ] **Step 5: Commit** `feat(core): ECTS credits on UEs and folder total`.

### Task 2: écran Cours

**Files:**
- Modify: `lib/ui/widgets/dialogs.dart` (`promptText`, `_TextDialog`)
- Modify: `lib/ui/screens/courses_screen.dart` (`_tile`, `_ueTiles`, `_folderTiles`)
- Test: `test/widgets/courses_credits_test.dart` (nouveau)

**Interfaces:**
- Consumes: `UE.credits`, `DataStore.setUECredits`, `folderCredits` (Task 1).
- Produces: `promptText(..., bool digitsOnly = false)` : `TextInputType.number` + `FilteringTextInputFormatter.digitsOnly`, max 2 chiffres (`LengthLimitingTextInputFormatter(2)`).

- [ ] **Step 1: Write the failing tests** (patron de `test/widgets/stats_screen_test.dart` : `MaterialApp(theme: buildTheme(Brightness.dark), home: Scaffold(body: CoursesScreen(c: c)))`, fenêtre 1280×900) :
  - `'UE et dossier affichent leurs crédits'` : dossier « 2026-2027 » contenant UE « Physique » (5 crédits, un cours) et UE « Chimie » (3 crédits) → `find.text('5 ECTS')`, `find.text('3 ECTS')`, `find.text('8 ECTS')` trouvés une fois chacun ; une UE sans crédits n'affiche aucun « ECTS ».
  - `'menu Crédits… : saisir, puis vider'` : UE sans crédits ; ouvrir son menu ⋯ (même façon que le reste de l'écran l'ouvre : `find.byTooltip` ou l'icône du `_menu`, voir code), taper « Crédits… », `enterText(find.byType(TextField), '6')`, valider → `store.data.ues.single.credits == 6` et `'6 ECTS'` affiché ; rouvrir, champ pré-rempli « 6 », vider, valider → `credits == null`.

- [ ] **Step 2: Run** `flutter test test/widgets/courses_credits_test.dart` — Expected: FAIL.

- [ ] **Step 3: Implement.**
  - `_tile` : nouveau paramètre `String? trailingInfo`, affiché avant le badge en `labelSmall` couleur `onSurfaceVariant`, marge droite 8.
  - `_ueTiles` : `trailingInfo: u.credits == null ? null : '${u.credits} ECTS'` ; entrée de menu `('credits', 'Crédits…', Icons.school_outlined)` placée juste après « Renommer » ; action → `promptText(context, title: "Crédits de l'UE", message: 'Crédits ECTS (laisser vide pour retirer).', label: 'Crédits', initial: u.credits?.toString() ?? '', confirmLabel: 'Enregistrer', allowEmpty: true, digitsOnly: true)` ; `null` (annulé) → rien ; sinon `setUECredits(u.id, int.tryParse(texte))`.
  - `_folderTiles` : `trailingInfo` = `'$n ECTS'` si `folderCredits(d, f.id, c.quadri) > 0`.
  - Les UE archivées (`_archiveTiles`) n'affichent pas de crédits (*choix : la liste d'archives reste sobre*).

- [ ] **Step 4: Run** `flutter test test/widgets/courses_credits_test.dart`, `flutter test`, `flutter analyze` — Expected: tout PASS, aucun problème d'analyse.

- [ ] **Step 5: Commit** `feat(ui): edit and show UE credits, folder total on the Cours screen`.
