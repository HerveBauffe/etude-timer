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

## F16: Synced data folders no longer overwrite the other machine's changes
- **Problem:** with `data.json` in a Syncthing/Nextcloud-client folder, the app rewrote the whole file from memory on each change and erased whatever the sync tool had brought in from another computer.
- **Change:** `mergeData` moved to `lib/core/merge.dart` (re-exported by `sync.dart`). `DataStore` remembers the text it last read/wrote; before each write, if the file changed on disk it merges that version (`mergeData`, same rules as WebDAV sync: newest wins, deletions kept). An unreadable file is copied to `.corrupt-<ms>` first. Settings tip reworded (synced folder works; WebDAV preferred for simultaneous use).
- **Files:** `lib/core/merge.dart` (new), `lib/core/sync.dart`, `lib/core/data_store.dart`, `lib/ui/screens/settings_screen.dart`, `test/store_test.dart`.
- **Tests:** `les ajouts des deux machines sont conservés`, `une suppression de A n'est pas ressuscitée par B`, `fichier illisible copié en .corrupt puis écrasé`.
- **User impact:** both machines' sessions are kept. Limitation: changes from the other machine appear on screen only after the next local change (or restart).

## F3: A deletion on one device no longer erases newer study time from another
- **Problem:** deleting a course (or UE) on device A, then logging a session on it (or adding a course under it) on offline device B: on sync the parent's tombstone won and `normalize()` deleted B's newer children.
- **Change:** `mergeData` merges sessions/plans first; a course tombstone is dropped if a live session/plan on it is newer than the deletion, then a UE tombstone is dropped if a live course under it is newer or was revived. Only when the parent still exists on one side. Stays pure and symmetric.
- **Files:** `lib/core/merge.dart`, `test/sync_test.dart`.
- **Tests:** `cours supprimé, puis séance ajoutée plus tard ailleurs…`, `UE supprimée, puis cours ajouté plus tard ailleurs…`, `cours supprimé, seules de vieilles séances ailleurs : il reste supprimé`, `symétrique aussi quand une séance récente ressuscite un cours supprimé`.
- **User impact:** offline study time is never lost to a deletion elsewhere. Side effect: when a course comes back, its older sessions that the other device still had come back too (they had no tombstone of their own).
