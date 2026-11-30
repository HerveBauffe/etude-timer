# Features — audit fixes

One section per fix, filled in as each task is committed (see `PROGRESS.md`).

## F7: Dependency versions pinned (`pubspec.lock` committed)
- **Problem:** `pubspec.lock` was git-ignored, so every fresh checkout resolved the newest package versions (77 changed on a test run); a plugin release could break the build without any code change.
- **Change:** removed `pubspec.lock` from `.gitignore` and committed it.
- **Files:** `.gitignore`, `pubspec.lock`.
- **Test:** none needed (build config).
- **User impact:** reproducible builds; update dependencies on purpose with `flutter pub upgrade`.

## F1: Desktop timer survives a crash
- **Problem:** on desktop the running Pomodoro/Flow session lived only in memory; a crash, kill or power cut lost the whole block.
- **Change:** `main.dart` now always creates `SessionStore(session.json)` and uses `NoopSessionBackend` on desktop, so `SessionCoordinator` saves the session at every state change and `restoreSession()` brings it back at startup. `shutdown()` clears `session.json` after logging the work, so a clean close never restores (and double-counts) it.
- **Files:** `lib/main.dart`, `lib/ui/controller.dart`, `test/session_test.dart`.
- **Test:** `bureau (NoopSessionBackend) : la séance Flow survit à un arrêt brutal du processus`.
- **User impact:** after a crash, the session reappears on restart. Limitation: time is clock-based, so the time between the crash and the restart counts too, within the existing caps (Flow > 6 h → 4 h and paused; Pomodoro > 2 h overtime → capped to target). Pause or fix the duration (✎) if needed.

## F2: Save errors are shown to the user
- **Problem:** `DataStore._writeToDisk` swallowed every write error (disk full, read-only folder, USB stick removed); the app looked saved but changes vanished on restart.
- **Change:** `DataStore.writeError` holds the last write error (cleared on the next successful write). `AppController` shows it once per failure episode, on change and at startup (covers a failure during the initial `load()`).
- **Files:** `lib/core/data_store.dart`, `lib/ui/controller.dart`, `test/store_test.dart`.
- **Test:** `écriture impossible : erreur signalée, données gardées en mémoire, puis rétablie` (skipped on Windows / as root).
- **User impact:** a message « Impossible d'enregistrer … » appears instead of silent data loss.
