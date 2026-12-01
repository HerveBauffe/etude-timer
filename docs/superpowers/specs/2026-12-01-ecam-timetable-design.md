# ECAM timetable import — design

Date: 2026-12-01 · Status: draft, awaiting approval

## Intent

The user's ECAM timetable (a personal ICS feed: daily classes and exams) is already pushed to a dedicated Google
Calendar by the separate `../ecam-sync` tool, which runs on a home server. Étude Timer should read the same
timetable so that:

1. **exams are detected automatically** and appear as planning exams (countdown, "next exam" motivation card,
   planning calendar) without typing them in;
2. **the course picker suggests today's courses**, i.e. the courses the user had class in today, so reviewing
   the day's classes is one tap away.

## Goals

- Download the ECAM ICS directly from the app (no dependency on the home server or on Google).
- Link each ECAM course code (`TH2C`) once to one of the user's courses; the link is synced across devices.
- Create, update and remove planning exams from the feed, converging across the three devices (Linux, Windows,
  Android) without duplicates.
- An "Aujourd'hui" section in the course picker.

## Non-goals

- Pushing anything to Google Calendar. `ecam-sync` keeps doing that on the server, unchanged.
- Showing classes in the planning calendar views (not requested; may come later).
- A "review nudge" notification after class (considered and rejected by the user).
- A "today" card on the timer screen (the picker section replaces it).
- Weekly goal adjustment or blocus detection from the timetable (rejected as not useful).

## Anti-goals (would make this a failure even if it works)

- Duplicate exams after a sync between devices, or exams that come back after the user deleted them.
- Losing or deleting exams because a download failed or returned an empty/garbled file.
- The ICS link (it contains a secret token) leaking: into `data.json`, WebDAV, logs, or error messages.
- A slower app start or a janky UI: parsing must not block the UI isolate.
- A large size jump from dependencies (packages are allowed, but "not a 150 MB app for a timer").

## Constraints

- Business logic in `lib/core/` (pure Dart, no Flutter imports), testable with `FakeClock`.
- Every synced entity/field takes part in `mergeData` (symmetric, latest `updatedAt` wins) and tombstones.
- UI strings and code comments in French. Colours only through `GaletColors` / `courseColor`.
- Packages are allowed (CLAUDE.md updated 2026-12-01); the existing `timezone` dependency is already present.

## Approaches considered

| | Where the timetable lives | Trade-off |
|---|---|---|
| A | Everything (classes + exams + links) in `data.json`, synced | One device fetches for all, link pasted once; but hundreds of class entries per term go through merge and tombstones and get rewritten on every feed change, for data the app can rebuild in a second. |
| B | Everything local per device | Simplest; but the user links courses three times, and each device creating its own exams produces duplicates. |
| **C (chosen)** | **Split:** classes in a local cache, links and exams synced | Only what the user edits is synced. Cost: the ICS link is pasted once per device. |

Also considered and rejected: reading the Google Calendar (needs OAuth with 7-day token expiry for an unpublished
app, or a service-account key on every device) and merging `ecam-sync` into the app (same Google auth problem,
plus Google would only update when the app is open, and three devices would write concurrently). The user chose
to keep Google on the server and have the app read ECAM directly.

## Design

### Configuration (per device, never synced)

- `device.json` gains `ecamIcsUrl` (string, may be empty). Like the WebDAV password, it never leaves the device.
- Settings get an **"Horaire ECAM"** section: the link field (masked once saved), "Actualiser" button, time of the
  last successful refresh, last error if any, and a **"Lier les cours"** button with a badge counting codes that
  are neither linked nor ignored.
- Error messages never contain the URL (mirror `ecam-sync`'s `SourceError` rule).

### Download and parsing

- Fetch when the app starts (after the cached timetable is shown), every 6 hours while it stays open, and on
  "Actualiser". *(6 h is the designer's call.)*
- HTTPS required; `http://` refused (the link is a secret). Size cap (5 MB) and a "starts with `BEGIN:VCALENDAR`"
  check, like `ecam-sync`. Timeout ~30 s.
- Parsing happens off the UI isolate (`Isolate.run` or equivalent).
- Use packages for the ICS format and recurrence expansion (RRULE, COUNT/UNTIL, EXDATE), and the existing
  `timezone` package for `TZID` (feed uses `Europe/Paris`). Package choice is the builder's, subject to: well
  maintained, pure Dart, small. Skip all-day events and `STATUS:CANCELLED`, like `ecam-sync`.
- Window kept: from 7 days ago to ~180 days ahead.
- Port `ecam-sync`'s title rules (`src/ecam_sync/transform.py`) to Dart in `lib/core/`: first line of
  `DESCRIPTION` becomes the title, `Act:` removed, trailing `\ ` junk removed, whitespace collapsed; generic titles
  (`théorie`, `exercices`, `labo`, `tp`, `td`…) prefixed with the course name. The Python tests in
  `../ecam-sync/tests/test_transform.py` and `tests/data/sample.ics` (fictitious data) are the reference cases.
- **Course code** of an event: `COURSE_CODE` regex on the original `SUMMARY` (`®-TH2C-…`, `TH2C:…`). Events
  without a code are kept (shown, not linkable).
- **Course names** per code come from exam summaries `CODE:Name[…]` across the whole file (not just the window),
  falling back to the code.
- The result is written to `timetable.json` next to `session.json` (device-local, not synced, not backed up):
  the list of events in the window (start, end, title, code) plus the code → name table and the fetch time.
- **Failure handling:** on any download or parse failure, keep the previous `timetable.json` and do not touch
  exams. A file with zero events while the cache had events is treated as a failure (no exam removal), like
  `ecam-sync`'s empty-source guard.

### Course links (synced)

- New synced entity `TimetableLink` in `AppData` (`timetableLinks`): `id` = the ECAM code (so all devices
  converge on the same entity), `courseId` (nullable), `ignored` (bool), `updatedAt`. Takes part in `mergeData`
  and tombstones like the other entities.
- A link whose course no longer exists counts as unlinked.
- **Linking screen** ("Lier les cours", reached from Settings and from an unlinked row in the picker): one row per
  code found in the cache, showing the ECAM name and code, with three actions: link to an existing course (opens
  the course picker), create a course (prefilled with the ECAM name; the user picks the UE; quadri inferred from
  the class dates: classes mostly Sept–Jan → Q1, Feb–Jun → Q2, editable), or ignore. Codes stay listed so a
  choice can be changed. New, undecided codes are listed first.

### Exams (synced, as `PlanItem`)

- An event is an exam when its `SUMMARY` matches `CODE:Name` (the `EXAM_SUMMARY` regex) — in practice these carry
  `[ECRIT]` / `[ORAL]`.
- Only exams on or after today are imported, and only for linked codes. Exams for undecided codes wait until the
  code is linked (linking triggers an import from the cache, no new download needed); ignored codes are skipped.
- Created as `PlanItem(kind: exam)`: course = linked course, date and `time` (start, `HH:mm`) from the event,
  title = course name + type, e.g. "Thermo (écrit)", "Thermo (oral)".
- **Identity:** deterministic id from code + date (e.g. `ecam-TH2C-2027-01-12`), so two devices importing the
  same exam write the same entity and the merge collapses them. A time change in the feed updates the existing
  exam. Two exams of the same code on the same day are assumed not to happen (if they do, the earlier one wins
  and the case is logged).
- `PlanItem` gains, all synced and merged with the item:
  - `importKey` (the code + date key, null for hand-made items);
  - `importedFingerprint` (a hash of the fields the import last wrote: course, date, time, title);
  - `feedFetchedAt` (fetch time of the feed that last wrote the item).
- **A deleted exam stays deleted (user's decision).** Whether the user or the import removes it, it is a normal
  delete with a tombstone, and the import never writes an id that has a tombstone. If ECAM drops an exam and
  later puts it back (or moves it to another day and back, which changes the id), it does not come back; the
  user can re-add it by hand.
- **Only fresh downloads change existing exams (designer's call).** Updates and removals run only right
  after a successful download and parse, never from the cache alone, and only when that feed's fetch time is
  newer than the item's `feedFetchedAt`. A device with a stale cache (offline laptop) therefore cannot undo a
  newer device's changes, and devices don't flip-flop. Creating missing exams may run from the cache (e.g. right
  after linking a code).
- **Update:** if the fresh feed's version differs *and* the stored fields still match the fingerprint (user did
  not edit), update the item, its fingerprint and `feedFetchedAt`. If the user edited it, leave it alone.
- **Removal:** an imported, unedited future exam missing from a fresh feed is deleted (tombstone).
- **Changing a link (designer's call):**
  - relinking a code to another course moves its future imported, unedited exams to the new course;
  - ignoring or unlinking a code deletes its future imported, unedited exams (relinking does not bring them back);
  - deleting the linked course drops its exams as `deleteCourse` already does; the link then counts as unlinked.
- **Accepted edge case:** if device B, not yet synced, updates an exam (or its course) that device A deleted,
  B's newer `updatedAt` revives it, and `reviveParents` may revive the deleted course. This needs ECAM to change
  that exam in the short window before B syncs; accepted rather than complicating the merge.
- **No format migration in the app (user's decision).** The new fields are optional in JSON; no version guard.
  An older build rewriting `data.json` would drop them, so all three devices are updated together before the
  ECAM link is set (README note). The user's existing `data.json` is converted by hand, once, outside the app.
- Imported exams go through the same `DataStore._edit` path as hand edits (stamping, atomic write, disk merge).

### Course picker: "Aujourd'hui" section

```
┌ Choisir un cours ─────────────────────── Ctrl+K ┐
│ 🔍 Rechercher…                                  │
│ Aujourd'hui                                     │
│  ● Thermo – théorie                             │
│  ● Signals and systems                          │
│  ○ Projet atelier                     (non lié) │
│ Récents   [Alt+1 Analyse] [Alt+2 Méca] [Alt+3 …]│
│ ── UE Mathématiques ──                          │
│  ● Analyse                                      │
└─────────────────────────────────────────────────┘
```

- Above "Récents". Lists today's classes from the cache, **without time or location** (user's request).
- One row per course: a linked course with several classes today appears once (labelled with the course name).
  Unlinked or code-less events appear once per distinct title.
- Includes classes already over (reviewing them is the point). Order: classes already ended first (earliest
  first), then the rest. *(Designer's call.)*
- Tapping a linked row selects the course exactly like a normal row (updates recents). An unlinked row is greyed
  out; tapping it opens the linking screen on that code. Code-less rows are greyed and inert.
- Ignored codes are not shown. The section ignores the Q1/Q2 filter. Hidden when there are no classes today or
  no ECAM link configured. Hidden while the user types in the search field.
- Course colour dot via `courseDot` / `courseColor` as elsewhere.

### Docs and tests

- README: new "ECAM timetable" section (setup, what is synced, privacy of the link).
- CLAUDE.md: mention `timetable.json`, `TimetableLink`, the import module.
- Tests in `lib/core` style with `FakeClock`: title rules (port the Python cases), code/name extraction, exam
  detection, recurrence and DST using a fictitious ICS fixture, exam import (create, update, user-edited
  untouched, removal, tombstone respected, two devices converging via `mergeData`), link merge, failure
  handling (no exam removal on failed/empty download), and the URL never appearing in error text.

## Left to the builder

- Choice of ICS / RRULE packages (or a small hand-written parser if no package fits the size/maintenance bar).
- HTTP client: `dart:io` `HttpClient` like the WebDAV client, or a package.
- Exact module split in `lib/core/` (e.g. `timetable.dart`, `ecam_transform.dart`, `exam_import.dart`).
- Layout of the linking screen within the Galet theme and the three layout breakpoints.
- Where the 6-hourly refresh timer lives in `AppController`.

## Related, separate work

The user also decided (2026-12-01) to drop Electron 1.x `data.json` compatibility and `tool/patch_android.dart`
(edit `android/` directly). That is an independent cleanup, designed and done separately, **before** this feature
(designer's call): this feature then adds its fields without the legacy parsing paths, and the Android backup
exclusion of `timetable.json` goes straight into `android/app/src/main/res/xml/` instead of the patch tool.

Cleanup scope (approved with this document):
- Remove Electron 1.x support: legacy field fallbacks (`_legacyStamp` and friends), the legacy part of
  `AppData.normalize()` (including `Course.quadri` inference in `quadri.dart` if nothing else uses it), the
  `legacy_electron_v1_1_0.json` fixture and its tests, legacy notes in README/CLAUDE.md. No migration code: a
  file the app can't read goes through the existing `.corrupt-<ts>` path. The user's own `data.json` is converted
  by hand to the current format.
- Remove `tool/patch_android.dart`, its test and its calls in `scripts/bootstrap.sh` / `build_android.*`, after
  checking that everything it patches is already present in the tracked `android/` folder. Update CLAUDE.md.
