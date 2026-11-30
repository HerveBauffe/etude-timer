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

## F4: No unencrypted WebDAV password to public hosts
- **Problem:** `http://` URLs were accepted for any host; with Basic auth the Nextcloud/WebDAV password travelled in clear text.
- **Change:** new `isPrivateHost(host)` (literal host only, no DNS). `WebDavClient._base()` refuses `http://` unless the host is localhost/`*.localhost`, 127/8, 10/8, 172.16/12, 192.168/16, 100.64/10 (Tailscale), `::1` or fc00::/7; clear French error otherwise. Invalid-URL message corrected.
- **Files:** `lib/core/webdav_client.dart`, `test/webdav_test.dart`.
- **Tests:** `http:// refusé vers une adresse publique, sans aucun appel réseau ; https:// accepté`, `isPrivateHost : adresses locales/privées acceptées, le reste refusé (sans DNS)`.
- **User impact:** a home server over http works with its IP (LAN or Tailscale 100.x); names like `nas.lan` or `*.ts.net` need https (e.g. `tailscale cert`). An existing http URL to a public host now fails sync with an explicit message.

## F5: Servers without ETag no longer allow blind overwrites
- **Problem:** if the WebDAV server sent no ETag, the upload PUT had no condition, so a concurrent upload from another device could be overwritten.
- **Change:** in `WebDavClient.write()`, when `basedOn.etag == null`, re-read the file just before the PUT; if it changed or disappeared, throw `RemotePreconditionFailed` (sync then re-reads and re-merges). Narrows the race window; servers with ETag are unaffected.
- **Files:** `lib/core/webdav_client.dart`, `test/webdav_test.dart` (fake server gains `sendEtag`).
- **Tests:** `serveur sans ETag : modification concurrente détectée avant l'envoi (pas d'écrasement)`, `serveur sans ETag : mise à jour sans changement concurrent acceptée`.
- **User impact:** safer sync on minimal WebDAV servers (e.g. some `rclone serve webdav` setups).

## F6: Warning when the custom data folder is missing
- **Problem:** if `location.json` pointed to a folder that wasn't there at startup (USB stick, network share), the app silently used the default folder; new sessions landed in the wrong file.
- **Change:** `AppPaths.resolveDataDir()` still falls back, but records `missingDataDir`; `AppController.start()` shows « Dossier de données introuvable : … ». The pointer is kept, so the folder is used again once the drive is back.
- **Files:** `lib/core/paths.dart`, `lib/ui/controller.dart`, `test/store_test.dart`.
- **Tests:** extended `pointeur vers un dossier disparu : retour au défaut` and `dossier personnalisé : copie, pointeur, retour au défaut`.
- **User impact:** you know immediately to plug the drive in and restart. Sessions recorded meanwhile stay in the default folder's `data.json` (not merged automatically).

## F8: The final sync on close is never reported as done when it was skipped
- **Problem:** `SyncService.sync()` returned a normal-looking outcome when another sync was running; on close, if the periodic sync took > 2 s, the final sync was skipped but logged as « terminée », and the session just saved wasn't uploaded.
- **Change:** `sync()` now throws `SyncException('Synchronisation déjà en cours.')` in that case. `shutdown()` waits up to 5 s (was 2 s) for a running sync before the final one (5 s timeout), so closing is bounded at ~10 s; a still-running sync is logged as « synchro finale abandonnée ».
- **Files:** `lib/core/sync.dart`, `lib/ui/controller.dart`, `test/sync_test.dart`.
- **Test:** `synchro déjà en cours : la seconde lève une erreur au lieu de paraître réussie`.
- **User impact:** the close log tells the truth; unsent work is uploaded at the next start. Closing can take up to ~10 s on a slow server (was ~7 s).

## F17: Changing a session's length keeps its start time
- **Problem:** the ✎ dialog always sends the date back, and `updateSessionTime` then moved the start to 12:00, reordering the history and possibly showing the wrong note in the « Reprise » banner.
- **Change:** `updateSessionTime` re-anchors to noon only when the date really changes (or the stored start is unreadable); otherwise it keeps the start and sets `end = start + seconds`.
- **Files:** `lib/core/data_store.dart`, `test/store_test.dart`.
- **Test:** `corriger la durée sans changer la date garde l'heure de début`.
- **User impact:** fixing a duration no longer changes when the session happened.

## F9 + F10: Final Android application ID
- **Problem:** the app ID was still `com.example.etude_timer` (rejected by Google Play, and changing it later strands more installs); a second unused `MainActivity.kt` (`be/etudetimer`) sat next to the real one.
- **Change:** `namespace` and `applicationId` set to `be.etudetimer.etude_timer` (matches `bootstrap.sh --org`, Linux `APPLICATION_ID`, notification port name); the `com/example` MainActivity deleted, the `be/etudetimer` one is now the real one. `CLAUDE.md` updated.
- **Files:** `android/app/build.gradle.kts`, `android/app/src/main/kotlin/com/example/…/MainActivity.kt` (deleted), `CLAUDE.md`.
- **Test:** `flutter build apk --debug` succeeds; `aapt dump badging` shows `package: be.etudetimer.etude_timer`, launchable activity `be.etudetimer.etude_timer.MainActivity`.
- **User impact:** Android treats it as a **new app**. On the phone: sync with WebDAV in the old app first, install the new APK, configure WebDAV and sync, then uninstall the old app.

## F11–F15: Cleanup and device.json permissions
- **F11:** removed `DataStore.dirty` (written, never read) and `replaceAll(markDirty:)`.
- **F12:** removed unused `DataStore.pruneTombstones` (`mergeData` already prunes tombstones > 1 year).
- **F13:** removed `renameCourse`; callers use `updateCourse(id, name:)`.
- **F14:** new `DataStore._edit(list, id, change)` helper (find, change, stamp `updatedAt`, save) used by 10 methods; `setPlanDone` kept as is (revision-only rule).
- **F15:** `DeviceConfig.save()` creates the temp file, sets it to 600, then writes the password into it (Linux/macOS), so `device.json` is never briefly world-readable.
- **Files:** `lib/core/data_store.dart`, `lib/core/sync.dart`, `lib/core/device_config.dart`, `lib/ui/widgets/tree_panel.dart`, `test/store_test.dart`, `test/sync_test.dart`, `CLAUDE.md`.
- **Test:** `device.json (mot de passe en clair) est en 600, fichier temporaire compris` (guards the final mode; the brief window itself isn't observable in a test).
- **User impact:** none visible; about 70 fewer lines to maintain.
