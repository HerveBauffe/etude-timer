# Study flow rework Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Midnight split of work blocks, planned revisions as course suggestions, Pomodoro without "study sessions", per-course "where I left off" markers, and a per-day merged history.

**Architecture:** Logic in `lib/core` (pure Dart, unit-tested): a midnight splitter used by `DataStore.addSession`, a `suggestedRevisions` query, a reshaped `PomodoroEngine` (no session layer, away reset), a new synced `Note` entity with a v3→v4 migration in `AppData.fromJson`, and a `dailyTotals` query. UI in `lib/ui` consumes them (course picker, planning screen, timer screen, history sheet).

**Tech Stack:** Flutter/Dart, `flutter test`, `flutter analyze`.

**Spec:** `docs/superpowers/specs/2026-12-14-study-flow-rework-design.md`

## Global Constraints

- `lib/core` imports no Flutter. Business logic goes there and is unit-tested (`test/helpers.dart`: `FakeClock`, `Device.create`).
- Every new entity or field takes part in `mergeData`, tombstones and `AppData.normalize()`; `mergeData` stays symmetric.
- No hex colours outside `lib/ui/theme.dart`; use `GaletColors` and `courseColor(...)`.
- Comments and UI strings in French.
- Breaks are never recorded as study time; only work sessions count in stats.
- Data format version becomes 4 (`AppData.currentVersion = 4`).
- README.md (user spec) and CLAUDE.md (architecture notes) updated in the task that changes the behaviour they describe.
- Each task ends with `flutter analyze` clean and `flutter test` green, then a commit (message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`).

## Review Focus

- A work block that spans two midnights (a very long or stale block) must give one piece per day, pieces summing exactly to `seconds`. → test in Task 1.
- A block ending exactly at 00:00:00 must produce one piece (no 0-second session on the next day). → test in Task 1.
- Restoring an old `session.json` saved by v2.4 with phase `breakEnded` or `cycleComplete` must not crash and must land at rest with a sensible block index. → test in Task 3.
- A v3 `data.json` arriving through sync after local notes were edited/ticked must not reopen or duplicate them. → test in Task 4.
- Editing a day's total to 0 in history must remove the day (no 0-second manual entry left). → test in Task 6.

---

## Step 1 of delivery: midnight split + planned revisions

### Task 1: Midnight split on save

**Files:**
- Create: `lib/core/day_split.dart`
- Modify: `lib/core/data_store.dart` (`addSession`, ~l.281-312)
- Test: `test/day_split_test.dart`, `test/store_test.dart`

**Interfaces:**
- Produces: `class DayPiece { final DateTime start; final DateTime end; final int seconds; }` and `List<DayPiece> splitAtMidnight(DateTime start, DateTime end, int seconds)` in `lib/core/day_split.dart`. Local `DateTime`s in, local out.
- `DataStore.addSession(...)` keeps its signature and now returns the **last** piece's `Session`.

- [ ] **Step 1: Write the failing tests** in `test/day_split_test.dart`:

```dart
test('23:00 → 00:10 : 60 min + 10 min', () {
  final p = splitAtMidnight(DateTime(2026, 12, 14, 23), DateTime(2026, 12, 15, 0, 10), 70 * 60);
  expect(p.map((e) => e.seconds), [3600, 600]);
  expect(p[0].end, DateTime(2026, 12, 15));
  expect(p[1].start, DateTime(2026, 12, 15));
});
test('même jour : une seule pièce', () {
  expect(splitAtMidnight(DateTime(2026, 12, 14, 10), DateTime(2026, 12, 14, 10, 25), 1500).length, 1);
});
test('fin à minuit pile : une seule pièce', () {
  expect(splitAtMidnight(DateTime(2026, 12, 14, 23), DateTime(2026, 12, 15), 3600).length, 1);
});
test('deux minuits : trois pièces, somme exacte', () {
  final p = splitAtMidnight(DateTime(2026, 12, 14, 22), DateTime(2026, 12, 16, 1), 27 * 3600 - 7);
  expect(p.length, 3);
  expect(p.fold<int>(0, (a, e) => a + e.seconds), 27 * 3600 - 7);
});
```

and in `test/store_test.dart`: `addSession` of a Pomodoro block 23:00→00:10 (mode `'pomodoro'`) creates 2 sessions with dates `2026-12-14` / `2026-12-15` and seconds 3600/600; `addManualTime` with a long duration stays one session.

- [ ] **Step 2: Run** `flutter test test/day_split_test.dart test/store_test.dart` → FAIL (`splitAtMidnight` undefined).
- [ ] **Step 3: Implement** `splitAtMidnight`: cut `[start, end]` at each local midnight strictly inside it; allocate `seconds` proportionally to each piece's wall-clock length, floor each, give the remainder to the last piece. If `end <= start`, return one piece. Then in `addSession`: when `kind == work` and `mode != null`, create one `Session` per piece (each `date = dateKey(piece.start)`, own `start`/`end`/`seconds`, new id), single `_touch()`. Manual time (`mode == null`) is never split.
- [ ] **Step 4: Run** the same tests → PASS; then `flutter test` and `flutter analyze`.
- [ ] **Step 5: Commit** `feat(core): split work blocks at local midnight`. README: in "Statistics", one sentence that a block crossing midnight counts on each day for its part.

### Task 2: Planned revisions as suggestions

**Files:**
- Modify: `lib/core/planning.dart`, `lib/ui/controller.dart`, `lib/ui/widgets/course_picker.dart`, `lib/ui/screens/planning_screen.dart`, `lib/ui/screens/timer_screen.dart`
- Test: `test/quadri_planning_test.dart`, `test/widgets/` (one widget test for the planning click)

**Interfaces:**
- Produces: `List<PlanItem> suggestedRevisions(AppData d, DateTime now, {Set<String>? courseIds})` in `planning.dart`: revisions with `done == false` and `date` in {today, tomorrow}, filtered by `courseIds`, sorted by date then `comparePlans`.
- Produces: `void AppController.openRevision(PlanItem p)`: switches to `AppView.timer`; selects `p.courseId` unless a work block is running (`busy`, redefined in Task 3; until then the current `busy`).

- [ ] **Step 1: Write failing tests**: `suggestedRevisions` returns today's and tomorrow's undone revisions, excludes done ones, exams, the day after tomorrow, yesterday, and courses outside `courseIds`; order today-before-tomorrow. Controller test: `openRevision` on an idle controller sets `selectedCourseId` and `view == AppView.timer`; while a Pomodoro work block runs, it only switches the view.
- [ ] **Step 2: Run** `flutter test test/quadri_planning_test.dart` → FAIL.
- [ ] **Step 3: Implement** `suggestedRevisions` and `openRevision`.
- [ ] **Step 4: UI**:
  - Course picker: a "Prévu" section above the recents, one row per suggestion (`<titre> · <cours>` and `aujourd'hui`/`demain` via `daysUntilLabel`), `courseIds: pickerListedIds(c)`; tap = `selectCourse`; disabled when `busy`.
  - Timer screen header: one chip "Révision prévue : <cours>" for the first suggestion whose course ≠ `activeCourseId`; tap selects it; shown only when `layout.chrome` is true; hidden when `busy`.
  - Planning screen: tapping a revision (month chip `_chip`, week card `_weekCard`, phone day list) calls `c.openRevision(p)`; exams still call `_edit(p)`. Editing a revision: a ✎ `IconButton` on week cards and phone list rows; on month chips, long-press and secondary click open `_edit(p)`.
- [ ] **Step 5: Widget test**: tapping a revision chip in the planning screen ends with `c.view == AppView.timer` and the course selected. Run `flutter test` and `flutter analyze` → PASS.
- [ ] **Step 6: Commit** `feat: suggest planned revisions, open the timer from the calendar`. README: Planning and Course selection sections.

## Step 2 of delivery: Pomodoro without sessions + markers

### Task 3: Pomodoro engine without session layer

**Files:**
- Modify: `lib/core/pomodoro.dart`, `lib/core/session.dart`, `lib/ui/controller.dart`, `lib/ui/app.dart`, `lib/ui/screens/timer_screen.dart`, `lib/ui/screens/settings_screen.dart`, `lib/ui/widgets/*` using `busy`
- Test: `test/engines_test.dart`, `test/session_test.dart`

**Interfaces:**
- `enum PomoPhase { idle, work, shortBreak, longBreak }` (`breakEnded`, `cycleComplete` removed). `idle` = at rest; `blockIndex` = number of the **next or current** block (1..N).
- New engine members: `static const awayResetSeconds = 30 * 60;` `DateTime? restSince` (when the last phase ended); `void stop()`. Removed: `endSession()`, `resetToIdle()`, `inSession`.
- Controller: `bool get busy => pomodoro.isWork || flow.isBusy` (course/mode lock); `bool get timerActive => pomodoro.isRunning || flow.isBusy` (Android Back rule `app.dart:108,249`, settings guard `settings_screen.dart:439`). `void stopPomodoro()`. Removed: `endPomodoroSession`, `newPomodoroCycle`. `activeCourseId` returns `pomodoro.courseId` only when `pomodoro.isWork`.

Rules (from spec, with the plan's calls):
- `startWork(course)`: if `phase == idle && restSince != null && now − restSince > 30 min` → `blockIndex = 1`. Starts block `blockIndex`.
- `skip()` during work: log, start short break, or long break if `blockIndex >= blocksBeforeLongBreak`. `skip()` during a break: advance index (`longBreak` → 1, else +1) and start work directly (unchanged).
- Break ends in `tick()`: advance index the same way, `phase = idle`, `restSince = now − (elapsedSeconds − totalSeconds)` (the scheduled end, even if the tick comes late); fire the same `PomoEvent`s.
- `stop()` during work: log the block, `phase = idle`, `restSince = now`, and advance the index as if its break had been taken (the stopped block counts as done; after block N → 1). `stop()` during a break: same as the break ending now.
- Snapshot: `toJson` adds `restSince`; `restore` maps unknown phases `breakEnded` → idle (index kept) and `cycleComplete` → idle with index 1.
- `SessionCoordinator._snapshot()`: pomodoro snapshot when `pomodoro.isRunning`; when idle with `restSince != null`, still saves a pomodoro snapshot (so the away rule survives a restart) and `planSession` returns `SessionPlan.inactive` for an idle pomodoro snapshot (no notification, no alarm). `restore()` on an idle snapshot restores the engine and returns `RestoreResult.none` without clearing.
- `shutdown()`: `if (pomodoro.isWork) pomodoro.stop();`.

- [ ] **Step 1: Write failing tests** (`engines_test.dart`, replacing the `cycleComplete`/`endSession` ones):
  - full cycle 25/5 ×3, 25/15 with defaults: after the long break ends, `phase == idle` and `blockIndex == 1`.
  - after a short break ends at T, start at T+29 min → block 2; at T+31 min → block 1.
  - `restSince` after a break ended while the app wasn't ticking (advance clock 2 h, then `tick()`) equals the scheduled end, so a start right after → block 1.
  - `stop()` in block 2 logs one `WorkLog`, `phase == idle`, next start (within 30 min) is block 3; `stop()` in block 4 → next is block 1.
  - `stop()` during a break → idle, index advanced.
  - `session_test.dart`: restoring a v2.4 snapshot with `"phase":"breakEnded","blockIndex":2` → idle, block 2, no crash; with `"cycleComplete"` → idle, block 1; an idle snapshot yields `SessionPlan.inactive`.
- [ ] **Step 2: Run** `flutter test test/engines_test.dart test/session_test.dart` → FAIL.
- [ ] **Step 3: Implement** engine, coordinator and controller changes above.
- [ ] **Step 4: UI**: remove "Nouveau cycle" and "Terminer la session d'étude"; main button at idle = `Démarrer le bloc $blockIndex/$n (${workMin} min)`; the left round button stays Skip (⏭); Stop is the first ⋯ menu item `Arrêter` (icon `Icons.stop_circle_outlined`, shown when `pomodoro.isRunning`, calls `c.stopPomodoro()`). `_CycleDots` and the phase label switch drop the removed phases. Course pill / picker / tree enabled during breaks (via new `busy`).
- [ ] **Step 5: Run** `flutter test` and `flutter analyze` → PASS.
- [ ] **Step 6: Commit** `feat(pomodoro): rolling cycle without study sessions, Stop, 30-min away reset`. README: rewrite the Pomodoro bullet (no "End study session"; Stop; restart at block 1 after 30 min away) and the Android Back-button line if its wording mentions sessions.

### Task 4: `Note` entity, migration, merge

**Files:**
- Modify: `lib/core/models.dart`, `lib/core/merge.dart`, `lib/core/data_store.dart`, `lib/core/stats.dart`, `lib/core/motivation.dart`, `lib/core/flow.dart`
- Test: `test/notes_test.dart` (new), `test/sync_test.dart`, `test/store_test.dart`, `test/motivation_test.dart`, `test/stats_test.dart`, `test/quadri_planning_test.dart`

**Interfaces:**
- Produces `class Note extends Entity { final String id; String courseId; String text; bool done; String createdAt; }` with `fromJson`/`toJson` (keys `id, courseId, text, done, createdAt, updatedAt`); `AppData.notes` (`List<Note>`, JSON key `notes`); `AppData.currentVersion = 4`.
- `SessionKind { work, brk }`; `Session.note` removed; `addSession` loses `kind: note` handling and `note:`; `FlowEngine.onWorkLogged` becomes `void Function(WorkLog log)` and `confirmReview({required bool withBreak})`.
- DataStore: `Note addNote(String courseId, String text)`, `void updateNoteText(String id, String text)` (empty after trim → `deleteNote`), `void setNoteDone(String id, bool done)`, `void deleteNote(String id)` (tombstone), `List<Note> openNotesFor(String courseId)` (not done, oldest `createdAt` first). Removed: `updateSessionNote`, `lastNoteFor`. `sessionsForCourse` returns work sessions only.
- `recentCourseIds` also considers open/edited notes' `updatedAt` as course activity (replaces the old note-session behaviour).

Migration (in `AppData.fromJson`, on the raw `sessions` list, every load and every merge input; idempotent):
- raw session with `kind == 'note'` → `Note(id: 'note-<sessionId>', courseId, text: note, createdAt: end, updatedAt: session updatedAt)`, session dropped (no tombstone);
- raw work session with non-empty `note` → same `Note`, session kept without the note;
- text: trim; newlines replaced by ` / ` (markers are one line);
- per course, among the notes created **by this migration**, the newest `createdAt` is `done: false`, the others `done: true`;
- a migrated id already present in raw `notes` is not overwritten.

- [ ] **Step 1: Write failing tests** (`notes_test.dart`): v3 JSON with two note-sessions and one Flow session carrying a note for course A → 3 notes, only the newest open, Flow session keeps its seconds; round-trip `toJson` has `version: 4`, `notes`, no `note` keys on sessions; parsing the same v3 JSON twice gives identical notes (ids `note-<id>`); `mergeData(v4LocalWithNoteTicked, v3RemoteSameData)` keeps the note ticked (local `updatedAt` newer) and yields no duplicates, both argument orders; a note deleted locally (tombstone) is not revived by a v3 remote; `normalize()` removes notes whose course is gone; a note edited after its course was deleted revives the course (add notes to `reviveParents` children). Store tests: `addNote`, `updateNoteText` to empty deletes, `openNotesFor` order and filtering.
- [ ] **Step 2: Run** `flutter test test/notes_test.dart` → FAIL.
- [ ] **Step 3: Implement**; update the existing tests that used `SessionKind.note`, `lastNoteFor` or `Session.note` (`store_test.dart:120-125`, `sync_test.dart:74`, `motivation_test.dart:29`, `stats_test.dart:61`, `quadri_planning_test.dart:336`) to the `Note` API.
- [ ] **Step 4: Run** `flutter test` and `flutter analyze` (UI compile errors from removed APIs are fixed minimally here: the controller's `addNote` calls `store.addNote`; the timer banner reads `openNotesFor(...).lastOrNull`; Flow review drops its note field until Task 5) → PASS.
- [ ] **Step 5: Commit** `feat(core): Note entity for resume markers, data format v4`. CLAUDE.md: models line (format version 4, `Note`), merge line (notes take part).

### Task 5: Markers on the timer screen

**Files:**
- Create: `lib/ui/widgets/markers_panel.dart`
- Modify: `lib/ui/layout.dart`, `lib/ui/screens/timer_screen.dart`, `lib/ui/controller.dart`
- Test: `test/layout_test.dart`, `test/widgets/markers_panel_test.dart`

**Interfaces:**
- Consumes: Task 4's DataStore note API.
- Produces: `class MarkersPanel extends StatefulWidget { MarkersPanel({required AppController c, required String courseId, bool emphasize = false}) }`; `TimerLayout timerLayoutFor(Size area, {int markerLines = 0, bool compact = false})` (replaces `hasNote`); header height `kHeaderShort + kMarkerRowHeight * (min(markerLines, 3) + 1)` when `note` is true (the `+1` row is "+ repère" or "+N"), `kHeaderShort` otherwise; `kMarkerRowHeight = 28`.

Behaviour: open markers of `activeCourseId`, max 3 rows then a "+N" row that expands in place; tap text → inline `TextField`, Enter or focus loss saves (`updateNoteText`), Esc cancels; ✓ → `setNoteDone(id, true)`; "+ repère" → inline new field, Enter → `addNote`. `emphasize` (true during a Pomodoro break and on the Flow review screen) draws the panel with the accent border from `GaletColors` and opens the first marker in edit mode once per break. ⋯ menu "Note" → "+ repère". Flow review screen embeds `MarkersPanel` where the note field was.

- [ ] **Step 1: Write failing tests**: layout: same thresholds as before (`note` true at h ≥ 660 desktop / 520 compact), header grows with `markerLines` and caps at 3 (+1); update existing `hasNote:` call sites in `layout_test.dart`. Widget: panel shows 2 markers, tapping ✓ on one leaves 1 and the store has it `done`; editing text + Enter updates the store; with 5 markers shows 3 rows + "+2".
- [ ] **Step 2: Run** `flutter test test/layout_test.dart test/widgets/markers_panel_test.dart` → FAIL.
- [ ] **Step 3: Implement**.
- [ ] **Step 4: Run** `flutter test` and `flutter analyze` → PASS. Run the app (`flutter run -d linux`), check a break shows the emphasized panel and the default window still shows the motivation cards with 0, 1 and 3 markers.
- [ ] **Step 5: Commit** `feat(ui): several resume markers per course on the timer screen`. README: Notes bullet rewritten (markers, edit in place, ✓), Pomodoro/Flow bullets no longer mention the end-of-session note.

## Step 3 of delivery: merged history

### Task 6: History grouped per day

**Files:**
- Modify: `lib/core/stats.dart`, `lib/core/data_store.dart`, `lib/ui/screens/timer_screen.dart` (history sheet ~l.714-830)
- Test: `test/stats_test.dart`, `test/store_test.dart`

**Interfaces:**
- Produces: `class DayTotal { final String date; final int seconds; }` and `List<DayTotal> dailyTotalsForCourse(AppData d, String courseId)` in `stats.dart` (work sessions only, newest date first, days with 0 s omitted).
- Produces: `void DataStore.setDayTotal(String courseId, String date, int seconds)`: deletes (tombstones) that course's work sessions of that date, then, if `seconds > 0`, `addManualTime` on that date; one `_touch()`. `void DataStore.deleteDay(String courseId, String date)` = `setDayTotal(..., 0)`.

- [ ] **Step 1: Write failing tests**: three sessions on two dates (one from a midnight split) → two `DayTotal`s with summed seconds, newest first; legacy `brk` sessions ignored. `setDayTotal(c, d, 5400)` leaves exactly one session on `d` with 5400 s and tombstones for the old ids; `setDayTotal(c, d, 0)` leaves none and creates no 0-second session; other courses and other dates untouched.
- [ ] **Step 2: Run** `flutter test test/stats_test.dart test/store_test.dart` → FAIL.
- [ ] **Step 3: Implement**; then the sheet: one row per `DayTotal` (`relativeDate`-style date + `formatMinutesLabel`), ✎ opens `promptDuration(initialMinutes:, initialDate:)` with the date fixed and calls `setDayTotal`; 🗑 confirms (existing confirm dialog helper) then `deleteDay`. Empty state unchanged.
- [ ] **Step 4: Run** `flutter test` and `flutter analyze` → PASS.
- [ ] **Step 5: Commit** `feat(ui): history merged per day`. README: "Manual time" bullet (✎ fixes a day's total); bump `pubspec.yaml` to `2.5.0+1` and the README title to v2.5.0; README tests line count.
