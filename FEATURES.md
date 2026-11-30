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
