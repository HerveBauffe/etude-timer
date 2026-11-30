# Progress — audit fixes

Branch: `audit-fixes`. Baseline: 158 tests passing, `flutter analyze` clean.
Plan: one sub-agent per task, in order; each task = one commit. Details of each fix in `FEATURES.md`.

| Task | Finding | Status | Commit | Tests | Notes |
|---|---|---|---|---|---|
| T1 | F7 commit `pubspec.lock` | ✅ | 7331230 | 158 | done inline (one-line change) |
| T2 | F1 desktop session lost on crash | ✅ | c941259 | 159 | crash gap counts as time (documented) |
| T3 | F2 hidden write errors | ✅ | 0a4241d | 160 | |
| T4 | F16 synced-folder overwrite | ✅ | e30528a | 163 | outside changes show after next local write |
| T5 | F3 delete-parent vs new-child | ✅ | 16ad5b2 | 167 | revived course brings back its old sessions too |
| T6 | F4 http password | ✅ | 48d2c93 | 169 | hostnames over http refused (use IP or https) |
| T7 | F5 no-ETag overwrite | ✅ | dd4e784 | 171 | race narrowed, not closed (no ETag) |
| T8 | F6 missing data folder | ✅ | 212fa98 | 171 | warning only; no auto-merge of the two files |
| T9 | F8 final sync silently skipped | ✅ | d3a61e1 | 172 | close can take up to ~10 s |
| T10 | F17 edit resets start to noon | ✅ | 218210a | 173 | |
| T11 | F9 + F10 Android ID | ✅ | de870f5 | 173 | debug APK builds; new app on phones (sync first) |
| T12 | F11–F15 lean cleanup | ✅ | (see git log) | 174 | 153 lines removed, 83 added; setPlanDone left as is |

Legend: ⏳ to do · 🔄 in progress · ✅ done · ❌ failed (see notes)

## Result
All 12 tasks done (17 findings). 174 tests passing (+16 vs baseline), `flutter analyze` clean, Android debug APK builds.
Not done automatically: the manual checks from the plan (kill -9 during a Flow session, read-only data dir, two instances on one synced folder) and an install on a real phone.
