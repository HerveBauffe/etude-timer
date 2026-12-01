# ECAM Timetable Import Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Drop Electron 1.x compatibility and the Android patch tool, then import the user's ECAM ICS timetable: exams become planning exams, and the course picker shows today's courses.

**Architecture:** Pure-Dart core modules (`ecam_transform.dart`, `timetable.dart`, `timetable_source.dart`, `exam_import.dart`) do the parsing, caching and exam planning; `DataStore` applies the planned changes; `AppController` downloads (parsing in `Isolate.run`), keeps the cache and exposes today's rows; the UI adds a Settings section, a linking screen and an "Aujourd'hui" block in the picker.

**Tech Stack:** Flutter/Dart; new packages `icalendar_parser` (^2.1.0, ICS → maps) and `rrule` (^0.2.18, recurrence expansion); existing `timezone` (^0.11.0, TZID); `dart:io` `HttpClient` for the download.

**Spec:** `docs/superpowers/specs/2026-12-01-ecam-timetable-design.md`

## Global Constraints

- `lib/core/` stays free of Flutter imports; every new core function takes an injectable `now`.
- Code comments and UI strings in French.
- Colours only via `GaletColors` / `courseColor` / `courseDot`; no hex outside `lib/ui/theme.dart`.
- Every synced entity/field takes part in `mergeData` (symmetric) and tombstones.
- The ICS URL never appears in `data.json`, logs, exceptions or UI error text.
- Parsing runs off the UI isolate. App start must not wait for the download.
- No data-format migration code; `AppData.currentVersion` stays 3.
- A deleted exam stays deleted: the import never writes an id present in `tombstones`.
- Run `flutter analyze` and `flutter test` green before each commit.

## Review Focus

1. **A recurring class with a `RECURRENCE-ID` override or `EXDATE`** (a moved or cancelled single occurrence) → the override replaces the occurrence, the excluded date is absent. Pinned in Task 4 (`recurrence override and exdate`).
2. **The feed returns HTML (expired token, login page) or an empty calendar** → previous cache kept, no exam deleted, error shown without the URL. Pinned in Task 5 and Task 7 (`empty fresh feed deletes nothing`).
3. **Two devices import the same exam, one with a stale cache** → one exam, newest feed wins, no flip-flop. Pinned in Task 7 (`stale feed does not undo newer import`, `two devices converge`).
4. **Exam already passed or happening today** → only exams with date ≥ today are created/updated/deleted; past imported exams are never touched. Pinned in Task 7 (`past exams untouched`).
5. **A linked course deleted by the user** → link counts as unlinked, no exam recreated, picker row greyed. Pinned in Task 7 (`deleted course is unlinked`) and Task 9 (`todayRows`).

---

## Part A — Cleanup

### Task 1: Remove Electron 1.x compatibility

**Files:**
- Modify: `lib/core/models.dart` (`_legacyStamp`, `Settings.fromJson(legacy:)`, `AppData.legacyWebdav`, `legacyLastSyncedAt`, `resolveQuadris`, header comment, `Course.fromJson` quadri)
- Modify: `lib/core/quadri.dart` (remove `_quadriPatterns`, `inferQuadriFromNames`)
- Modify: `lib/core/device_config.dart` (remove `migrateLegacy`), `lib/main.dart:46-47`
- Delete: `test/legacy_compat_test.dart`, `test/fixtures/legacy_electron_v1_1_0.json`
- Modify: `test/quadri_planning_test.dart` (drop `inferQuadriFromNames` and legacy groups), `test/store_test.dart:270-360` (drop legacy/migrateLegacy tests)
- Modify: `README.md`, `CLAUDE.md` (remove legacy mentions: "must keep reading that app's data.json", the fixture line, `normalize()` migration note)

**Interfaces:**
- Produces: `Course.fromJson` reads `quadri` with `_int(j['quadri'], 1).clamp(1, 2)`; entities read `updatedAt` with `_str(j['updatedAt'], epochIso)` (helper renamed `_stamp(j)`). `Settings.fromJson(Map)` has no `legacy` parameter (theme: keep the value if in `['dark','light','system']`, else `'dark'`).

Keep: `Session` tolerance for old `break` rows (harmless), the merge tie-break `_hasCustomGoals`, the `.corrupt-<ts>` path.

- [ ] **Step 1:** Delete the legacy tests/fixture listed above; adjust `test/quadri_planning_test.dart` and `test/store_test.dart`.
- [ ] **Step 2:** Make the model/device/main changes. `grep -rn "legacy\|Legacy\|inferQuadri\|resolveQuadris\|migrateLegacy" lib test` returns nothing (except `Session` comment if kept).
- [ ] **Step 3:** Run `flutter analyze && flutter test` → all pass.
- [ ] **Step 4:** Commit `refactor: drop Electron 1.x data compatibility`.

### Task 2: Remove `tool/patch_android.dart`

Verified on 2026-12-01: running it on the tracked `android/` changes nothing.

**Files:**
- Delete: `tool/patch_android.dart`, `test/android_test.dart`
- Modify: `scripts/bootstrap.sh:16-18`, `scripts/bootstrap.ps1:17-18`, `scripts/build_android.sh:10-11`, `scripts/build_android.ps1:11-12` (remove the calls and their comments; `bootstrap.sh` header comment: android/ is tracked, `flutter create` only fills missing files)
- Modify: `README.md` (lines ~78, 111-126, 153, 265), `CLAUDE.md` (commands list, Constraints: "Changes to the Android manifest or Gradle setup are made directly in `android/`")

- [ ] **Step 1:** Delete and edit as listed. `grep -rn patch_android --exclude-dir=docs .` returns nothing.
- [ ] **Step 2:** `flutter analyze && flutter test` → pass.
- [ ] **Step 3:** Commit `chore: drop the Android patch tool, android/ is tracked`.

## Part B — Timetable

### Task 3: ECAM title rules (`ecam_transform.dart`)

Port of `../ecam-sync/src/ecam_sync/transform.py`, same regexes and constants.

**Files:**
- Create: `lib/core/ecam_transform.dart`
- Test: `test/ecam_transform_test.dart`

**Interfaces:**
- Produces:
  - `String cleanTitle(String line)`
  - `String? courseCodeOf(String summary)` — `COURSE_CODE` = `^\s*(?:®-)?([A-Z0-9]{4})[-:]`
  - `({String code, String name, String? kind})? examOf(String summary, String description)` — exam when `summary` matches `EXAM_SUMMARY` = `^\s*([A-Z0-9]{4}):(.+?)(?:\[[^\]]*\])?\s*$`; `kind` = `'écrit'` if the description's first line contains `[ECRIT]`, `'oral'` if `[ORAL]` (case-insensitive), else null
  - `Map<String, String> courseNamesOf(Iterable<String> summaries)` (sorted input, first name wins)
  - `(String title, String description) transformTexts(String summary, String description, [Map<String, String> names = const {}])`
  - `const fallbackTitle = '(sans titre)'`, `genericTitles` set as in Python.

- [ ] **Step 1: Write the failing tests** — port every case of `../ecam-sync/tests/test_transform.py` verbatim (same inputs/expected values), plus:

```dart
test('examOf', () {
  expect(examOf('TH2C:Thermo', 'TH2C:Thermo[ECRIT]\\ \nEns:E'), (code: 'TH2C', name: 'Thermo', kind: 'écrit'));
  expect(examOf('OM1C:Outils', 'OM1C:Outils[ORAL]'), (code: 'OM1C', name: 'Outils', kind: 'oral'));
  expect(examOf('®-TH2C-T1-G3', 'Act:théorie'), isNull);
});
test('courseCodeOf', () {
  expect(courseCodeOf('®-TH2C-T1-G3'), 'TH2C');
  expect(courseCodeOf('TH2C:Thermo'), 'TH2C');
  expect(courseCodeOf('<a href="https://example.test/">Personnaliser</a>/-XX3B-G2'), isNull);
});
```

- [ ] **Step 2:** `flutter test test/ecam_transform_test.dart` → FAIL (missing file).
- [ ] **Step 3:** Implement the five functions.
- [ ] **Step 4:** Tests pass.
- [ ] **Step 5:** Commit `feat(core): port ECAM title rules`.

### Task 4: ICS parsing (`timetable.dart`)

**Files:**
- Modify: `pubspec.yaml` (add `icalendar_parser: ^2.1.0`, `rrule: ^0.2.18`)
- Create: `lib/core/timetable.dart`
- Create: `test/fixtures/ecam_sample.ics` — copy of `../ecam-sync/tests/data/sample.ics` (fictitious data) plus three events: a weekly class with `EXDATE` on its 2nd occurrence, a `RECURRENCE-ID` override moving its 3rd occurrence to 14:00, and an `[ORAL]` exam `OM1C:Outils` on 2027-01-15 10:00.
- Test: `test/timetable_test.dart`

**Interfaces:**
- Produces:

```dart
class TimetableEvent {
  final DateTime start, end;   // UTC
  final String title;          // after transformTexts
  final String? code;          // courseCodeOf(original SUMMARY)
  final ({String code, String name, String? kind})? exam;
  Map<String, Object?> toJson(); factory TimetableEvent.fromJson(Map<String, Object?>);
}
class Timetable {
  final String fetchedAt;              // ISO UTC
  final List<TimetableEvent> events;   // sorted by start, end, title
  final Map<String, String> names;     // code → name (courseNamesOf on the whole file), fallback: code
  Set<String> get codes;               // all non-null codes in events
  String nameOf(String code);
  Map<String, Object?> toJson(); factory Timetable.fromJson(Map<String, Object?>);
}
class TimetableException implements Exception { final String message; } // never contains the URL
Timetable parseTimetable(String ics, {required DateTime now, required String fetchedAt});
```

Window: `[local midnight of now − 7 days, local midnight of now + 180 days)`. Skip `STATUS:CANCELLED` and all-day (`VALUE=DATE`) events. `TZID` resolved with `package:timezone` (call `initializeTimeZones()` from `package:timezone/data/latest_10y.dart` at the top of `parseTimetable`, idempotent, so it works inside `Isolate.run`); floating times = `Europe/Brussels`; `Z` = UTC. Recurrences via `rrule`'s `RecurrenceRule.fromString` + `getInstances`, minus `EXDATE`, with `RECURRENCE-ID` overrides replacing their occurrence. Any parse error → `TimetableException('Fichier ICS illisible')`. If `icalendar_parser` does not expose `EXDATE`/`RECURRENCE-ID`, read those properties from the unfolded raw lines of the VEVENT.

- [ ] **Step 1: Write the failing tests** (`now = DateTime(2026, 11, 3, 9)`, `tz` Europe/Brussels):
  - `window`: the 2025 exams are absent; ST1C 2026-12-01 exam present with local start 13:30.
  - `weekly recurrence`: "Signals and systems" on 2026-11-04, 11, 18 at local 08:30.
  - `cancelled and all-day skipped`: no "Cours annulé", no "Congé".
  - `generic titles use names from the whole file`: "Thermo – théorie" (name from the 2025 exam), "ZZ9C – exercices".
  - `recurrence override and exdate`: the added weekly class has no 2nd occurrence; its 3rd starts at 14:00 local.
  - `exam detection`: ST1C → `exam.kind == 'écrit'`, OM1C → `'oral'`; classes have `exam == null`.
  - `codes`: contains `XX3T`, `TH2C`, `ZZ9C`, `ST1C`, `OM1C`; the `<a href…>` events have `code == null`.
  - `json round trip`: `Timetable.fromJson(t.toJson())` equals field by field.
  - `garbage rejected`: `parseTimetable('<html>…', …)` throws `TimetableException`.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** `flutter pub get`, implement.
- [ ] **Step 4:** Tests pass; `flutter build linux --release` size of `build/linux/x64/release/bundle` grows by < 1 MB vs. `main` (note the number in the commit message).
- [ ] **Step 5:** Commit `feat(core): parse the ECAM timetable`.

### Task 5: Download, cache and device setting

**Files:**
- Create: `lib/core/timetable_source.dart`
- Modify: `lib/core/paths.dart` (`static const timetableFileName = 'timetable.json'`, `String get timetableFile` in `bootstrapDir`)
- Modify: `lib/core/device_config.dart` (`String ecamIcsUrl = ''`, load/save key `ecamIcsUrl`)
- Modify: `android/app/src/main/res/xml/backup_rules.xml`, `data_extraction_rules.xml` (exclude `etude-timer/timetable.json` in every section)
- Test: `test/timetable_source_test.dart`

**Interfaces:**
- Produces:
  - `Future<String> downloadIcs(String url, {Duration timeout = const Duration(seconds: 30)})` — `https` only, except `http` to `localhost`/`127.0.0.1` (tests); 5 000 000-byte cap; body (UTF-8, BOM stripped) must start with `BEGIN:VCALENDAR` after trimming; failures throw `TimetableException` with French messages: `'Lien ECAM invalide (https requis)'`, `'Le serveur du calendrier a répondu HTTP <code>'`, `'Téléchargement impossible'`, `'Fichier anormalement gros'`, `'La réponse n\'est pas un calendrier ICS'`.
  - `Timetable? loadTimetableCache(AppPaths p)` (null if missing/unreadable), `void saveTimetableCache(AppPaths p, Timetable t)` (atomic tmp+rename).

- [ ] **Step 1: Write the failing tests** using a loopback `HttpServer`: 200 ICS → text; 200 with BOM → accepted; 403 → message `contains('HTTP 403')`; HTML → `'La réponse n\'est pas un calendrier ICS'`; `http://example.test/x?token=SECRET` → invalid-link error; **for every error, `e.toString()` does not contain `'SECRET'` nor the path**; cache round trip; unreadable cache → null; `DeviceConfig` saves and reloads `ecamIcsUrl`.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Tests pass.
- [ ] **Step 5:** Commit `feat(core): download and cache the ECAM timetable`.

### Task 6: Synced data — `TimetableLink` and import fields on `PlanItem`

**Files:**
- Modify: `lib/core/models.dart`, `lib/core/merge.dart`, `lib/core/data_store.dart`
- Test: `test/timetable_link_test.dart`

**Interfaces:**
- Produces:

```dart
class TimetableLink extends Entity {   // id = ECAM code
  String? courseId; bool ignored;      // JSON: id, courseId, ignored, updatedAt
}
// AppData: final List<TimetableLink> timetableLinks;  JSON key 'timetableLinks' (missing → [])
// PlanItem: String? importKey; String? importedFingerprint; String? feedFetchedAt;  (JSON, optional)
// DataStore:
void setTimetableLink(String code, {String? courseId, bool ignored = false}); // upsert, removes a tombstone on the code
```

`mergeData`: `timetableLinks: mergeList(ca.timetableLinks, cb.timetableLinks)`. Links are not cleaned by `normalize()` (a link to a missing course just counts as unlinked).

- [ ] **Step 1: Write the failing tests:** JSON round trip of the three `PlanItem` fields and of a link; `mergeData(a,b)` equals `mergeData(b,a)` (canonical JSON) with conflicting links; newest link wins; `setTimetableLink` upserts and stamps `updatedAt`.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Pass.
- [ ] **Step 5:** Commit `feat(core): synced timetable links and import fields`.

### Task 7: Exam import (`exam_import.dart`)

**Files:**
- Create: `lib/core/exam_import.dart`
- Modify: `lib/core/data_store.dart` (`applyExamImport`)
- Test: `test/exam_import_test.dart`

**Interfaces:**
- Consumes: `Timetable`, `TimetableLink`, `PlanItem` import fields.
- Produces:

```dart
String examId(String code, String date) => 'ecam-$code-$date';
String examFingerprint(PlanItem p) => '${p.courseId}|${p.date}|${p.time ?? ''}|${p.title}';
class ExamImportPlan { final List<PlanItem> create; final List<PlanItem> update; final List<String> delete; bool get isEmpty; }
ExamImportPlan planExamImport(AppData d, Timetable t, {required DateTime now, required bool fresh});
// DataStore:
void applyExamImport(ExamImportPlan plan); // one _touch(); creates/updates stamp updatedAt; delete = remove + _tomb
```

Rules (from the spec, in order):
- Desired exams: `t.events` with `exam != null`, local date ≥ today, link exists for `exam.code`, `!ignored`, `courseId` names an existing course. Same code+date twice → earliest start wins. Desired fields: `id = examId`, `kind = exam`, `courseId`, `date` (local `yyyy-MM-dd`), `time` (local `HH:mm`), `title = kind == null ? name : '$name ($kind)'` (`name = t.nameOf(code)`), `importKey = '$code|$date'`, `feedFetchedAt = t.fetchedAt`, `importedFingerprint = examFingerprint(desired)`.
- Never create or update an id present in `d.tombstones`.
- Missing desired item → `create` (fresh or not).
- Existing imported item (`importKey != null`, date ≥ today) is **edited** when `examFingerprint(item) != item.importedFingerprint`; edited items are never updated or deleted.
- Link-driven (fresh or not): unedited item whose code's link now points to another existing course → `update` with the new `courseId` (keep date/time/title, refresh fingerprint); code ignored, link missing/tombstoned, or course missing → `delete`.
- Feed-driven (only when `fresh` and `compareIso(t.fetchedAt, item.feedFetchedAt ?? epochIso) > 0`): unedited item whose desired fields differ → `update`; unedited item with no desired counterpart → `delete`. If `t.events` is empty, skip all feed-driven deletions.

- [ ] **Step 1: Write the failing tests** (FakeClock `2026-11-03 09:00`, timetable built in code):
  - `creates exams for linked codes only` (unlinked → nothing; ignored → nothing; title "Thermo (écrit)", time "13:30").
  - `linking later creates from cache` (`fresh: false`).
  - `fresh feed updates time` / `stale feed does not undo newer import` (older `fetchedAt` → no update).
  - `user-edited exam untouched` (change `time` by hand → no update, no delete).
  - `missing from fresh feed is deleted and tombstoned`; `not deleted from cache-only run`.
  - `empty fresh feed deletes nothing`.
  - `deleted exam stays deleted` (user deletes → next import does not recreate).
  - `relink moves exam`; `ignore deletes unedited exams`; `deleted course is unlinked` (no create, existing imported exams of that code deleted only if they still exist).
  - `past exams untouched` (imported exam dated yesterday absent from feed → not deleted).
  - `same code same day keeps earliest`.
  - `two devices converge`: two `Device`s import the same timetable, `mergeData` both ways → one exam per id, identical canonical JSON.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Pass.
- [ ] **Step 5:** Commit `feat(core): import ECAM exams into the planning`.

### Task 8: Controller wiring and today's rows

**Files:**
- Modify: `lib/core/timetable.dart` (add `todayRows`)
- Modify: `lib/ui/controller.dart`
- Test: `test/timetable_test.dart` (todayRows), `test/timetable_controller_test.dart`

**Interfaces:**
- Produces:

```dart
// timetable.dart
class TodayRow { final String label; final String? courseId; final String? code; final bool ended; }
List<TodayRow> todayRows(Timetable? t, AppData d, DateTime now);
// AppController
Timetable? timetable; String? timetableError; bool timetableRefreshing;
int get undecidedCodes;                       // codes in timetable with no link (ignored counts as decided)
Future<void> refreshTimetable();              // no-op if device.ecamIcsUrl empty or already running
void setEcamUrl(String url);                  // saves device.json, then refreshTimetable()
void linkCode(String code, {String? courseId, bool ignored = false}); // setTimetableLink + planExamImport(fresh: false)
```

`todayRows`: events whose local date is today; ignored codes dropped; linked (existing course) events grouped per `courseId` (label = course name); others grouped per title (`courseId` null, `code` kept if any); a row is `ended` when its last event of the day has ended; order: ended rows first by earliest start, then the rest by earliest start.

`refreshTimetable`: `downloadIcs` → `Isolate.run(() => parseTimetable(...))` → `saveTimetableCache` → `planExamImport(fresh: true)` → `applyExamImport` → `timetableError = null`. On `TimetableException`: keep `timetable`, set `timetableError = e.message`, no import. If the new timetable has zero events while the previous one had events: treat as failure (`'Le calendrier reçu est vide ; l\'ancien est conservé.'`). In `start()`: `timetable = loadTimetableCache(paths)`, then `unawaited(refreshTimetable())`, and a `Timer.periodic(Duration(hours: 6))` cancelled in `dispose()`. The download function is injectable in the constructor (`Future<String> Function(String url)? downloadIcs`) for tests.

- [ ] **Step 1: Write the failing tests:** `todayRows` cases (grouping, ended-first order, ignored dropped, deleted course → `courseId == null`, empty when no timetable); controller: fake download → exams created and cache file written; fake download throws → error set, cache kept, no exam deleted; empty feed after a full one → error, nothing deleted; `linkCode` creates exams without download.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Pass.
- [ ] **Step 5:** Commit `feat: refresh the ECAM timetable from the app`.

### Task 9: Settings section and linking screen

**Files:**
- Modify: `lib/ui/screens/settings_screen.dart` (new `_EcamSection` after `_GoalsSection`)
- Create: `lib/ui/screens/timetable_links_screen.dart`
- Test: `test/widgets/timetable_links_test.dart`

**Interfaces:**
- Consumes: Task 8 controller API, `CoursePickerBody` (pick an existing course), `store.addCourse(name, ueId, quadri:)`.
- Produces: `class TimetableLinksScreen extends StatelessWidget { const TimetableLinksScreen({required AppController c, String? focusCode}); }`, opened with `Navigator.push(MaterialPageRoute(...))`.

`_EcamSection` (title `'Horaire ECAM'`, subtitle `'Le lien reste sur cet appareil ; il n\'est jamais synchronisé.'`): obscured text field + `'Enregistrer'`; `'Actualiser'` button (disabled while refreshing); `'Dernière mise à jour : …'`; error text in `g.danger`-style colour from `GaletColors`; `'Lier les cours'` button with a badge = `undecidedCodes` when > 0.

Linking screen: one row per code in `timetable.codes`, undecided first then by name: name, code, current state (`'Non lié'`, course name, `'Ignoré'`), actions `'Lier…'` (picker in a dialog/bottom sheet), `'Créer'` (dialog: name prefilled with `nameOf(code)`, UE dropdown, quadri prefilled: 1 if most of the code's events fall in Sep–Jan, else 2), `'Ignorer'`. `focusCode` scrolls to/highlights that code.

- [ ] **Step 1: Write the failing widget tests:** the section shows the badge count; tapping `'Ignorer'` on a code calls `linkCode(ignored: true)` (state shows `'Ignoré'`); `'Créer'` creates a course in the chosen UE with the prefilled name and links it.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement within the Galet theme and the three layout breakpoints.
- [ ] **Step 4:** Pass.
- [ ] **Step 5:** Commit `feat(ui): ECAM settings and course linking screen`.

### Task 10: "Aujourd'hui" in the course picker, docs

**Files:**
- Modify: `lib/ui/widgets/course_picker.dart` (`_CoursePickerBodyState.build`, before `'Récents'`)
- Modify: `README.md` (new "ECAM timetable" section: setup, link kept per device, what is synced, exams deleted stay deleted, update all devices before setting the link), `CLAUDE.md` (architecture: the four new core modules, `timetable.json`, `TimetableLink`)
- Test: `test/widgets/course_picker_test.dart`

Section shown only when the search is empty and `todayRows(...)` is non-empty. Header `'Aujourd\'hui'` styled like `'Récents'`. Rows reuse `_CourseRow` for linked rows (tap → `_select(courseId)`); unlinked rows: grey label + `'(non lié)'`, tap opens `TimetableLinksScreen(focusCode: code)`; code-less rows: grey, inert. No time or location shown. Ignores the Q1/Q2 filter.

- [ ] **Step 1: Write the failing widget tests:** with a controller whose `timetable` has today two classes of a linked course and one unlinked event: `'Aujourd\'hui'` visible, linked course listed once, tapping it selects it; unlinked row shows `'(non lié)'`; typing in search hides the section; no timetable → no section.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement and update docs.
- [ ] **Step 4:** `flutter analyze && flutter test` → all pass; `flutter run -d linux` and check the picker and Settings by eye.
- [ ] **Step 5:** Commit `feat(ui): today's classes in the course picker`.
