# Features — audit fixes

One section per fix, filled in as each task is committed (see `PROGRESS.md`).

## F7: Dependency versions pinned (`pubspec.lock` committed)
- **Problem:** `pubspec.lock` was git-ignored, so every fresh checkout resolved the newest package versions (77 changed on a test run); a plugin release could break the build without any code change.
- **Change:** removed `pubspec.lock` from `.gitignore` and committed it.
- **Files:** `.gitignore`, `pubspec.lock`.
- **Test:** none needed (build config).
- **User impact:** reproducible builds; update dependencies on purpose with `flutter pub upgrade`.
