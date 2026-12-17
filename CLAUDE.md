# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Étude Timer: a Flutter app (Windows, Linux, Android) that tracks study time per course (Pomodoro / Flow Zone timers, stats, planning, WebDAV sync). It is a rewrite of an older Electron 1.x app; reading that app's `data.json` was dropped on 2026-12-01 (no migration code in the app). README.md is the user-facing spec; `docs/superpowers/specs/` holds the dated design specs (historical, not kept in step with the code). Code comments and UI strings are in **French**, so keep writing new ones in French.

## Commands

```bash
./scripts/bootstrap.sh            # run `flutter create` (fills missing platform files only) and pub get
flutter run -d linux              # desktop dev run (or -d windows, or a connected Android device)
flutter analyze                   # strict analyzer + lints from analysis_options.yaml
flutter test                      # all tests (~420: lib/core unit tests + test/widgets/)
flutter test test/sync_test.dart  # one file
flutter test test/sync_test.dart --name "tombstone"   # tests whose name matches
./scripts/build_linux.sh          # → dist/EtudeTimer-linux-x64.tar.gz
./scripts/build_rpm.sh            # → dist/etude-timer-<version>.x86_64.rpm (installs to /opt/etude-timer; needs rpm-build)
./scripts/build_android.sh [--aab]  # builds APKs per ABI → dist/
python3 tool/make_icons.py        # regenerate every app icon (Android, Windows .ico, Linux PNG) from one drawing (needs Pillow)
```

Windows uses the matching `scripts/*.ps1`. The installer script is `installer/etude_timer.iss` (Inno Setup).

## Architecture

Three layers under `lib/`:

- **`lib/core/`: pure Dart, no Flutter imports.** All business logic lives here so it can be unit-tested and run from Android's background isolate. Keep Flutter out of it.
  - `models.dart`: entities (`Folder` → `UE` → `Course`, plus `Session`, `Blocus`, `PlanItem`, `Note`) all extend `Entity`, which has an `updatedAt`. `AppData` holds the whole dataset, including `tombstones` and `settingsUpdatedAt`. JSON parsing is lenient (a missing or mistyped field takes its default); `AppData.normalize()` removes orphans. The data format version is 4. `Note` is a one-line resume marker per course (`done` when ticked). There is no migration code: the v3 → v4 notes migration was removed on 2026-12-14 once every device ran 2.5.0, so a v3 file is read as v4 (its old notes are lost).
  - `data_store.dart`: the only place that changes data. Edits go through the `_edit` helper, which stamps `updatedAt`, then `_touch()` writes atomically and notifies listeners. Deletes record a tombstone. Before each write, if `data.json` changed on disk (for example a Syncthing folder), it is merged in with `mergeData`. A failed write sets `writeError`, which the controller shows to the user. An unreadable file is copied to `.corrupt-<ts>`.
  - `merge.dart`: `mergeData` is a pure, **symmetric** merge (merge(a,b) == merge(b,a)) applied per entity, where the latest `updatedAt` wins. A newer tombstone deletes the entity; an edit made after a delete revives it. A deleted course or UE is also revived if one of its children (session, plan or note, or course) changed after the delete. Notes take part in the merge, tombstones and `normalize()`. Any new entity type or field must take part in the merge and in tombstones.
  - `sync.dart`: `SyncService` uploads through `webdav_client.dart` with ETag `If-Match`/`If-None-Match`, re-merging on conflict. Without an ETag it re-reads the file before the PUT. `sync()` throws if a sync is already running. The client refuses `http://` except for local or private addresses (`isPrivateHost`).
  - `pomodoro.dart` / `flow.dart`: timer state machines driven by the wall clock (an injectable `now`), not by counting ticks. That is why restoring a session recovers the exact elapsed time. Pomodoro has no study session: phases `idle`/`work`/`shortBreak`/`longBreak`, a rolling cycle, `stop()` (block counts as done) and `restSince` (more than `awayResetSeconds` = 30 min at rest → next start is block 1). `AppController.busy` (course lock) = a work block or Flow running; `timerActive` (mode lock, Android Back, data folder change) also covers a Pomodoro break.
  - `session.dart`: `SessionSnapshot` (persisted to `session.json`), `planSession` (which notification and alarm to show), and `SessionCoordinator`, which links the engines to a `SessionBackend`. An idle Pomodoro with `restSince` is still saved (so the 30-min rule survives a restart) but plans as `SessionPlan.inactive` and restores as `RestoreResult.none`; `saveOnClose()` keeps only that rest state at shutdown. It also enforces the stale-session caps (Pomodoro running more than 2 h past its target; Flow over 6 h, capped to 4 h).
  - `motivation.dart` (weekly pebbles vs goal, streak against the daily minimum, next-exam progress; built on `workSessions`) and `course_colors.dart` (pure-Dart `courseColorIndex(courseId)`, a palette index derived from the course id so it is identical on every device; the `Color` lookup `courseColor(...)` lives in `lib/ui/theme.dart`). The weekly goal and daily minimum are synced `Settings` fields (`settingsUpdatedAt` wins).
  - ECAM timetable: `ecam_transform.dart` (title rules ported from `../ecam-sync/src/ecam_sync/transform.py`; keep them in step), `timetable.dart` (hand-written ICS reader + `rrule` + `timezone`, the window [today−7 d, today+180 d[, `todayRows`, `suggestedQuadri`; instants are plain UTC `DateTime`, never `TZDateTime`), `timetable_source.dart` (HTTPS download, errors never contain the URL, `timetable.json` cache in the bootstrap dir, local only) and `exam_import.dart` (pure `planExamImport` → `DataStore.applyExamImport`; exam id `ecam-CODE-date`; a tombstoned id is never recreated; a hand-edited exam, detected by `importedFingerprint`, is never touched; only a fresh download newer than `feedFetchedAt` changes or removes exams). `TimetableLink` (id = ECAM code) is a synced entity. The ICS URL lives in `device.json` (`ecamIcsUrl`). `AppController.refreshTimetable` parses in `Isolate.run`.
  - `paths.dart` / `device_config.dart`: data folder resolution (default per-OS location, portable `EtudeTimerData/` next to the executable, or a custom folder via `location.json`). `device.json` holds per-machine settings (WebDAV credentials, quadri filter, ECAM link) and is **never synced or backed up**.
- **`lib/platform/`**: OS integration. `window_service.dart` (window_manager, desktop only), `alerts.dart` (sound/notify-send/vibration), and `session_android.dart` (`AndroidSessionBackend`: foreground-service notification with a native chronometer, exact alarms, and a top-level `@pragma('vm:entry-point')` background handler for Pause/Resume when the app is not in memory).
- **`lib/ui/`**: `AppController` (a `ChangeNotifier`) is the single app-state object. It owns the engines, `SyncService` and the session coordinator, and holds the UI state (view, mode, selected course, `QuadriFilter`). Its `tick` `ValueNotifier` is the only thing that rebuilds on every timer tick. `layout.dart` sets the breakpoints (< 600 dp phone with bottom nav, 600–900 dp side nav, ≥ 900 dp desktop layout) and the timer-screen shrink rules (desktop: disc scales down, never below 240 dp, to keep the cards → cards → markers and planets → disc scales → disc only; the header grows by `kMarkerRowHeight` per open marker, at most 3 plus one "+ repère"/"+N" row (`headerHeightFor`); phones use their own lower height thresholds; desktop course panel ≥ 1000 dp, rail ≥ 720 dp, drawer below). `theme.dart` holds the Galet theme (dark default, light, system) and the `GaletColors` `ThemeExtension`, the only source of UI colours. The course picker (`widgets/course_picker.dart`: Ctrl+K, sections Aujourd'hui / Prévu / Récents, recents on Alt+1…3) is shown as `CoursePickerPanel` next to the timer when `ShellLayout.coursePanel` is true, otherwise as a sheet; the per-day history (`setDayTotal` / `deleteDay`) is under ⋯ → Historique. `widgets/markers_panel.dart` (`MarkersPanel`) lists a course's open markers on the timer screen and the Flow review, edited in place; `emphasize` (Pomodoro break, Flow review) opens the first one once; ⋯ → « + repère » reaches it through `AppController.requestNewMarker`. French strings come from a hand-written `fr_localizations.dart` delegate, not `flutter_localizations`. Charts and the heatmap are drawn with `CustomPaint`.

`main.dart` wires everything together: it resolves paths (app-private storage on Android), takes the single-instance lock on desktop (`single_instance.dart`), loads the store and device config, sets up the Android session backend (the app stays usable if this fails), then calls `controller.restoreSession()` and `controller.start()`.

## Constraints

- **Packages are allowed** (rule lifted 2026-12-01): prefer a well-maintained package to hand-written parsing, recurrence or time-zone code. Size still matters in proportion: no bloated app for a timer, and the app must stay fast and responsive (heavy parsing off the UI isolate). The hand-written WebDAV client works and stays; charts and French strings stay hand-written.
- Fonts are allowed as assets (Fraunces, Bricolage Grotesque, Atkinson Hyperlegible Next, OFL, in `assets/fonts/`; no `google_fonts` package). Measured size cost: about +0.5 MB archive on Linux.
- No hex colours outside `lib/ui/theme.dart`: use `GaletColors` (`Theme.of(context).extension<GaletColors>()`) and `courseColor(...)`.
- The version shown in Réglages is read at start-up by `package_info_plus` (`AppController.appVersion`): bump it only in `pubspec.yaml`, never in code.
- The timer must stay light to run (it is left on for hours): one rebuild per second, aligned on the displayed second (`AppController._scheduleTick`), only the disc rebuilds (`tick`), and the disc sits in a `RepaintBoundary` with its blurred shadows in their own layers. No continuous animation (`repeat()`, pulsing halo) on the timer screen: it forces 60 frames per second.
- Breaks are never recorded as study time. Only work sessions count in stats.
- Tests use `test/helpers.dart` (`FakeClock`, `Device.create` with a temporary data dir).
- The platform folders (`android/`, `linux/`, `windows/`) are tracked in git. Changes to the Android manifest, Gradle setup or backup rules are made directly in `android/` (the old `tool/patch_android.dart` was removed on 2026-12-01). The Android namespace/applicationId is `be.etudetimer.etude_timer` (changed from `com.example.etude_timer`; an old install is a different app).
