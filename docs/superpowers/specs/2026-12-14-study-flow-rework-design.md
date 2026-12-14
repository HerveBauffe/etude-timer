# Study flow rework: midnight split, planned revisions, Pomodoro without sessions, markers, merged history

Date: 2026-12-14. Status: approved.

## Intent

The app should fit how the user actually studies: short Pomodoro runs that often get interrupted, picking a
course back up at several places at once. Five changes, shipped in three steps (see Delivery).

1. **Midnight split.** A block that crosses local midnight counts on each day for the part done that day
   (23:00 → 00:10 = 60 min on day 1 + 10 min on day 2).
2. **Planned revisions as suggestions.** Revisions planned for today and tomorrow show as suggested courses;
   clicking a revision in the calendar opens the timer with its course selected.
4. **Merged history.** One row per course per day with the total. Block detail is not shown.
5. **Markers ("where I left off").** Several plain-text markers per course, all visible on the timer screen,
   editable in place, ticked off when that part is finished.
6. **Pomodoro without "study sessions".** A rolling 4-block cycle that restarts on its own after 30 min away;
   no start/end of a session.

## Goals, non-goals, anti-goals

- Goals: the five items above, synced across devices like the rest of the data, with tests in `test/`.
- Non-goals: no motivation changes in this round (an "easy start" 10-min block, a "for later" distraction pad
  and a "days started" streak were discussed and dropped by the user); no change to the streak card, the
  weekly pebbles, Flow Zone's timing, or the stats screen beyond what the midnight split implies.
- Anti-goals: no clutter. The timer screen must not get busier when idle; markers stay compact.
  Notes are plain text: no page field, no rich text, no checklist-inside-a-note.

## Constraints

Those of CLAUDE.md: business logic in `lib/core` (pure Dart, tested); every new entity or field takes part in
`mergeData` and tombstones; colours only via `GaletColors`; French UI strings and comments; README.md is the
user-facing spec and must be updated.

## Approaches considered

- **Where markers live.** (a) *Chosen:* a new synced `Note` entity. (b) Keep notes as
  0-second sessions with a `done` flag: less change, but editing text on a "session" is awkward and every stats
  function must keep filtering notes out.
- **Midnight split.** (a) *Chosen:* split when the block is saved, into two sessions; all date-based code keeps
  working unchanged. (b) Store one session and split in every calculation: data stays intact, but each
  day-based computation must remember to split.
- **Pomodoro workflow.** Considered: (A) choose short/long at each break; (B) rolling cycle that resets after a
  gap; (C) break length earned from block length. *Chosen:* B, with the normal timings.
- **History.** Merge in storage vs merge for display. *Chosen:* display only; blocks stay in `data.json`
  (sync and the midnight split need them).

## Design

### 1. Midnight split

- A pure function in `lib/core` splits a work interval `[start, end]` at each local midnight it crosses and
  allocates `seconds` to the pieces in proportion to their wall-clock length (rounded so the pieces sum to
  `seconds`). Today `start = end − seconds`, so the proportion is exact; the rule also covers any future case
  where they differ.
- `DataStore.addSession` (work blocks from Pomodoro and Flow, including restored/capped ones) saves one session
  per piece, each with its own `date`, `start`, `end`. Manual time entries (one date chosen by the user) are not
  split.
- Pieces are independent sessions after saving (edit, delete, sync as usual).

### 2. Planned revisions as suggestions

- Suggestions = revisions (`PlanItem`, kind revision, `done == false`) dated today or tomorrow, for courses
  visible under the current quadrimester filter, not archived. Computed in `lib/core/planning.dart`, no new data.
- Shown in the course picker (Ctrl+K) in a "Prévu" section above the recent courses (title + "aujourd'hui" /
  "demain"), and as one small chip on the timer screen ("Révision prévue : <cours>") when a suggestion exists for
  a course other than the selected one (builder's call on exact placement; it must not appear when idle-screen
  space is short, following `layout.dart` shrink rules).
- Planning screen: clicking a *revision* (month chip, week card, phone day list) switches to the timer tab with
  its course selected. Editing moves to a ✎ on the item (plus the existing long-press/secondary path if any).
  Exams keep opening the edit dialog.
- Suggestions disappear only when the revision is ticked done by hand (user decision); studying the course does
  not tick it.
- Clicking a revision while a work block is running switches to the timer tab and leaves the running block
  alone (course changes are locked during a work block, see §6).

### 4. Merged history (⋯ → Historique)

- One row per day for the course: date + total (work only; legacy breaks hidden; notes no longer appear here).
  Newest first.
- ✎ on a day sets that day's total: the day's sessions for that course are deleted (tombstoned) and replaced by
  one manual entry (`mode: null`) of the new duration on that date. 🗑 deletes all of that day's sessions for the
  course (with confirmation).

### 5. Markers

- New synced entity **`Note`**: `id`, `courseId`, `text` (one plain line), `done`,
  `createdAt`, `updatedAt`. In `AppData.notes`; part of `mergeData`, tombstones and `normalize()` (orphans whose
  course is gone are removed). Data format version → **4**.
- Session `note` field and `SessionKind.note` disappear. **Migration when reading data older than v4**: every
  session of kind note, and every work session with a non-empty `note`, becomes a `Note` with id
  `note-<sessionId>` (deterministic, so two devices migrating the same data converge), `updatedAt` = the
  session's. Per course, the newest becomes open, the others `done`. Note-sessions are dropped from `sessions`
  (not tombstoned); work sessions keep their time and lose the note text. The migration lives in
  `AppData.fromJson`, so it also applies to v3 files read during sync; re-reading v3 data from an old device is
  idempotent for the same reason. (Designer's call: all devices are expected to be upgraded; no version
  block or warning for v3 clients.)
- Timer screen: the selected course's open markers replace the "Note de reprise" banner, each line editable in
  place (tap → text field → Enter), ✓ to tick done, and "+ repère" to add. Show up to 3 lines and a "+N" that
  expands; `layout.dart` header height must account for the marker count. Done markers are hidden (not shown
  anywhere in v1).
- After a work block ends (Pomodoro skip into break or Stop, Flow stop): no modal. During the break, the marker
  list is shown with focus on it (e.g. first marker ready to edit). The Flow review screen's note field is
  replaced by the same marker list.
- "Note" in the ⋯ menu becomes "+ repère" (adds a marker for the selected course).

### 6. Pomodoro without sessions

- Cycle unchanged: `workMin` / `shortBreakMin` × (`blocksBeforeLongBreak` − 1), then `longBreakMin`
  (defaults 25/5, 4 blocks, 15). Settings stay adjustable.
- After the long break, the next block is Bloc 1/N directly: phase `cycleComplete`, "Nouveau cycle",
  `endSession`, `resetToIdle` and "Terminer la session d'étude" are removed.
- **Away reset:** the engine records when the last phase ended (a break's *scheduled* end, i.e. segment start +
  duration, not the tick that noticed it; or the moment a block was logged). On Start, if that was more than
  30 min ago, the block index goes back to 1. 30 min is a constant, not a setting. Persisted in the snapshot.
- A work block in progress while the user is away keeps running in overtime as today (it is not "away").
- Snapshot compatibility: a saved `cycleComplete` restores as `breakEnded` with block 1.
- **Stop** (user decision): a Stop button during a work block saves the block and returns to rest (`idle`),
  like Flow's "Arrêter". The block index is kept: the next Start continues the cycle, or restarts at Bloc 1/N if
  more than 30 min passed since the stop. A running break can also be stopped (back to rest, cycle kept).
  `idle` and `breakEnded` are both "at rest": no foreground notification, `session.json` cleared; only the block
  index and the last-phase-end time are kept (persisted so the away rule survives a restart). `shutdown()` uses
  Stop where it used `endSession()`.
- **Course changes** (designer's call): locked only while a work block runs (running or paused). During a break
  and at rest the course can be changed; the next block uses it. `AppController.busy` and the Android Back rule
  follow "a work block or a break is running/paused".

## Delivery

Three steps, each a working, tested, committed state: (1) midnight split + planned revisions; (2) Pomodoro
without sessions + markers (`Note` entity, migration); (3) merged history.
README.md updated in each step.

## Left to the builder

Exact widgets and placement within the Galet theme; wording of French
strings; how the "+N" marker expansion looks; test breakdown.
