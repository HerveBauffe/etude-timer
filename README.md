Application Vibe-coded.

# Étude Timer (Flutter edition, v2.5.0)

App for Windows/Linux **and Android** (phone and tablet) that tracks study time per course, with two timer methods
(Pomodoro, Flow Zone), statistics (heatmap, graphs, weekly/monthly summary, exam-cram periods) and
data sync over WebDAV (Nextcloud or any other server).

This is a rewrite of the Electron version (1.x) in **Flutter**, with the goal of a much smaller
package and a simpler interface (the "Galet" design: dark theme by default, light or system theme on request). All features
of 1.1.0 are kept; existing `data.json` files are read as-is.

## Features

- **Organization**: folders (year, semester…) → course unit (UE) → course. Create / rename / delete at
  every level, move a UE to another folder, archive finished UEs (history is kept; "Archives" section).
- **Quadrimesters**: each course belongs to **one** quadrimester (Q1 or Q2); a UE can span both (its
  span is derived from its courses). A **Q1 / Q2 / Q1+Q2 toggle** in the side bar, just above the sync
  button, filters the courses shown in every screen (timer, courses, planning, statistics, motivation cards). The choice
  is remembered per computer (`device.json`).
- **Courses tab**: manage and reorganize folders, UEs and courses (create, rename, change a course's
  quadrimester, move a course to another UE, archive, delete, "Study this course").
- **Timer tab**: a large timer disc (digits in Fraunces) with two small "planet" bubbles showing when
  the current phase started and when it is planned to end, and an overtime halo once the Pomodoro
  target is passed. The disc shrinks gracefully with the window: on desktop it first scales down (to about 270 px) to keep the motivation cards, then the cards hide, then the markers and planets, then the disc scales down, and finally only the disc remains (tap it to pause). On desktop the course panel shows from 1000 px, a narrow rail from
  720 px and a drawer below that.
- **Course selection**: a searchable course picker (**Ctrl+K**) with your recent courses (**Alt+1 … Alt+3**
  pick the first three). Each course has its own colour, derived from the course id, so it is the same
  on every device. On phones the course pill and the recents live in the top bar. The history is under
  **⋯ → Historique**. Revisions planned for today or tomorrow appear in a **Prévu** section above the
  recents, and as a "Révision prévue" chip in the timer header.
- **Motivation cards**: three cards on the timer screen. *Weekly pebbles* compares your week to a weekly
  goal; *streak* counts consecutive days reaching a daily minimum; *next exam* shows progress toward the
  next exam. The weekly goal and the daily minimum are two settings, synced like the other settings.
- **Statistics tab**: only recoloured for the Galet theme; same sections, same order.
- **Theme**: dark (default), light or system. The bundled fonts are Fraunces (timer digits), Bricolage
  Grotesque (titles) and Atkinson Hyperlegible Next (body text).
- **Planning**: calendar with **month** and **week** views. A **revision** has a title, a course and an
  optional estimated work duration; an **exam** has a title, a course, a date and a time. Revisions
  can be ticked as done; the next exam is shown with a countdown. Tapping a revision opens the timer on
  its course (the course does not change while a block is running); to edit it, use the pencil button
  (week and phone lists) or long-press / right-click (month view). Exams still open the editor.
- **Pomodoro**: adjustable work block (default 25 min), short/long breaks (long break after N blocks).
  Each phase is started manually. When the target is reached you get a sound + desktop notification +
  the window comes to the front, **but the timer keeps running** (overtime) so your real study time is
  recorded. **Pause/Resume** (not counted as a break) and **Skip** (jump straight to the next phase).
  Breaks are never recorded. The cycle rolls on: after the long break the next block is block 1 again
  (no study session to end). **Stop** (⋯ menu, first item) saves the running block and returns to rest;
  the stopped block counts as done, so the next Start continues the cycle. It can also stop a break.
  After **more than 30 min at rest**, the next Start restarts at block 1 (this survives a restart of
  the app). The course can be changed during a break and at rest; it is locked only while a work block
  runs. During a break the course's markers are highlighted, with the first one ready to edit.
- **Flow Zone**: free stopwatch. On stop you get a review screen (with the course's markers, ready to
  edit) and an earned break (adjustable % of the time worked) that you can start or skip.
- **Markers**: short one-line "where I left off" notes per course ("page 12"), synced. A course can have
  several; its open markers are listed under the course title on the timer screen (3 lines, then "+N"
  to unfold the rest). Tap a marker to edit it in place (Enter or clicking elsewhere saves, Esc cancels,
  an empty text deletes it), tick ✓ when that part is finished (it disappears), and add one with
  "+ repère" (also in the ⋯ menu, with or without a timer). Markers are not study sessions and never
  appear in the history.
- **Manual time**: "Temps" button to add duration + date after the fact; the history shows one row per
  day (the day's total, e.g. 25 + 75 min → 100 min); ✎ fixes that day's total (the date stays), 🗑 deletes the day.
  If two devices fix the same day's total while offline, each keeps its own manual entry and both
  survive the sync, so the day shows their sum: fix it once more afterwards.
- **Statistics**: today/week/month cards, yearly heatmap, minutes-per-day line chart (30/90/365 days),
  monthly total with ISO-week breakdown, per-course filter, and **study time per course** (all time /
  this month / this week). Only work time counts. Everything follows the quadrimester filter. A timed block that crosses midnight counts on each day for its part.
- **Blocus (exam-cram periods)**: named date ranges; for the filtered course, one independent total per
  blocus next to the total over the whole period. Several blocus can coexist; deleting one never deletes
  study time.
- **WebDAV sync**: at startup, at a regular interval, on close (5 s max) and on demand. See below.
- **Data location**: default per-OS folder, **portable mode**, or any folder you choose.
- **Single instance**: launching the app twice brings the existing window to the front.

## Android (phone and tablet)

The same code base builds for Android. The layout adapts to the screen:

| Width | Layout |
|---|---|
| < 600 dp (phone) | top bar with the course pill (opens the course picker), recents, the **Q1 / Q2 / Q1+Q2** toggle and the sync button, **bottom navigation bar**; compact month calendar (dots + list of the selected day) |
| 600–900 dp (tablet portrait) | side navigation bar like on desktop; course picker as a sheet (no course panel below 900 dp) |
| ≥ 900 dp (tablet landscape) | side bar + course panel next to the timer (the timer screen itself shrinks by width, see Timer tab) |

On **desktop windows** the thresholds differ: the course panel shows from 1000 px, a narrow rail from 720 px, and a drawer below that (no bottom bar).

- Data lives in the app's private storage; there is no folder picker, **the way to move data between
  devices is the WebDAV sync** (same server + same file path as on the computer: the `data.json` format is
  identical). Android's automatic backup covers the study data but **excludes `device.json`** (WebDAV
  password), see `android/app/src/main/res/xml/`.
- The system **Back** button returns to the timer tab; while a timer runs (work block, break or Flow) it never closes the app.
- **Background timer (v2.3):** with the screen off or the app in the background, the timer keeps running.
  - A **persistent notification** (foreground service) shows the current time — drawn by Android itself
    (native chronometer), so it stays exact even when the app is frozen — with a **Pause / Resume**
    button. Pomodoro work = count-down (then count-up in overtime), break = count-down, Flow = count-up.
    Flow Zone now has a **Pause** button too (paused time is not counted).
  - At the end of a work block or a break, an **exact alarm** fires a high-priority notification with a
    *full-screen intent*: it **wakes the screen** when it is off/locked, and shows as a heads-up banner
    (sound + vibration) when the screen is on.
  - The running session is saved in `session.json` (excluded from backups). If the system kills the app
    or you swipe it away, the notification and the alarm survive; reopening the app restores the session
    with the correct elapsed time. The Pause/Resume button also works when the app is no longer in memory.
  - Safety nets: a Pomodoro block left running more than 2 h past its target is capped to the target and
    paused on restore; a Flow session longer than 6 h is capped to 4 h and paused.
  - Permissions (Settings → "Chrono en arrière-plan"): **notifications** (Android 13+, asked at the first
    session) and **full-screen notifications** (Android 14+, a system screen opens). Exact alarms are
    granted automatically (`USE_EXACT_ALARM`). Without notifications allowed, the app falls back to the
    in-app vibration + message.
  - Some phone makers (Xiaomi, Huawei, Samsung, OnePlus…) kill background apps aggressively: if the timer
    stops, set the battery usage of Étude Timer to "unrestricted".
- WebDAV over plain `http://` is blocked by Android by default (use `https://`).

Build (needs the Android SDK and JDK 17, see `flutter doctor`):

```bash
./scripts/bootstrap.sh            # once: fills in missing platform files and runs pub get (android/ is versioned)
flutter run                       # on a connected device/emulator
./scripts/build_android.sh        # → dist/app-arm64-v8a-release.apk (+ other ABIs); --aab for a bundle
```

### Android troubleshooting

- **`invalid_icon … ic_stat_timer could not be found`** — release builds strip unreferenced resources; `android/app/src/main/res/raw/keep.xml` keeps the icon.
- **No notification / no permission prompt (background timer)** — the app shows the reason in a message
  when the session starts. The manifest, service and permissions are versioned in `android/`.

- **`Android sdkmanager did not install NDK 28.2.13676358`** — Flutter asks Gradle for a given NDK and
  Gradle tries to install it with `sdkmanager`; that step fails when the command-line tools are missing,
  licenses are not accepted, or the JDK is too new for the old `sdkmanager`. Fix, in this order:
  1. Android Studio → *SDK Manager → SDK Tools*: tick **Android SDK Command-line Tools (latest)**, and
     (with *Show Package Details*) **NDK (Side by side) 28.2.13676358**, then Apply.
  2. `flutter doctor --android-licenses` (accept everything), then `flutter doctor -v`.
  3. Point Flutter at Android Studio's bundled JDK: `flutter config --jdk-dir "<Android Studio>\jbr"`.
  4. Still failing? This app has **no native code**, so it does not need the NDK:
     remove the `ndkVersion` line from `android/app/build.gradle.kts`. Release builds may then
     print a harmless "unable to strip native libraries" warning.
- **`WARNING: A restricted method in java.lang.System has been called … --enable-native-access`** — a
  harmless notice from Gradle running on a recent JDK (24+); it does not stop the build. Using JDK 17/21
  (step 3 above) makes it disappear.

Without a signing key (`android/key.properties`), release builds are signed with the debug key: fine to
install on your own devices, not for publishing.

## Requirements

- [Flutter](https://docs.flutter.dev/get-started/install) **3.38.1 or newer** (required by `flutter_local_notifications` 22; developed and statically checked against 3.47), with desktop support.
- Linux build dependencies: `sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev`
- Windows: Visual Studio 2022 with the "Desktop development with C++" workload.
- Android: Android SDK + JDK 17 (Android Studio installs both).

## First run

The platform folders (`android/`, `linux/`, `windows/`) are versioned; `bootstrap` only fills in what is missing:

```bash
./scripts/bootstrap.sh          # Linux/macOS shell   (Windows: scripts\bootstrap.ps1)
flutter run -d linux            # or: flutter run -d windows
```

`bootstrap` runs `flutter create --platforms=windows,linux,android --project-name etude_timer .`, removes the
sample widget test and runs `flutter pub get`.

## Build

```bash
./scripts/build_linux.sh                                              # Linux  → dist/*.tar.gz
./scripts/build_rpm.sh                                               # Fedora → dist/*.rpm (installs to /opt/etude-timer, menu entry + icon)
powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1    # Windows → dist\*.zip (portable)
```

Both scripts print the real size of the build folder and of the archive. An optional Windows installer
script for [Inno Setup](https://jrsoftware.org/isinfo.php) is in `installer/etude_timer.iss`.

**Linux menu and dock icon.** The window shows the app icon on X11. On Wayland (GNOME, KDE…) the dock
takes the icon from a desktop entry instead: run `./install-desktop-entry.sh` once from the unpacked
folder (it only writes to `~/.local/share`; run it again if you move the folder).

**App icon.** All icons (Android legacy + adaptive + monochrome, Windows `.ico`, Linux PNG) are drawn by
`python3 tool/make_icons.py` (needs Pillow) from one design: the timer disc with its ember arc on a dark
tile with a light rim, so it stays visible on light and dark backgrounds. Edit the script and re-run it
to change the icon.

**About size.** Flutter always ships its engine (a native library plus the ICU data file), so the
unpacked folder will not be as tiny as a native app. The app code itself is small: only three plugins
(`window_manager`, `file_selector`, `path_provider`), no `flutter_localizations` (French strings are a hand-written
delegate), no charting library (chart and heatmap are drawn with `CustomPaint`). Fonts are now bundled as
assets (three OFL families, about 0.9 MB in `assets/fonts/`; no `google_fonts` package). Measured with
`build_linux.sh` before and after the Galet redesign: archive 9.4 MB → 9.9 MB (+0.5 MB), unpacked folder
24 MB → 25 MB. Measure the result with the build scripts; the zipped/compressed size is what matters
for distribution.

## Data

| What | Windows | Linux |
|---|---|---|
| Default folder | `%APPDATA%\etude-timer` | `~/.config/etude-timer` (or `$XDG_CONFIG_HOME`) |
| Portable | `EtudeTimerData\` next to the `.exe` | `EtudeTimerData/` next to the executable |

- `data.json` — your data.
- `location.json` — pointer to a custom data folder (Settings → Data location).
- `close.log` — step-by-step log of the last shutdown (no study data); if the app ever crashes on exit, the last line shows how far it got.
- `device.json` — settings specific to this computer (WebDAV credentials, last sync, quadrimester filter). **Never uploaded.**

Portable mode: create a folder named `EtudeTimerData` next to the executable (the Windows build script
already does it for the portable zip). Remove it to switch back to the default location.

Data format version is **4**. Version 3 data (including a v3 file received through sync) is converted
on read: each note becomes a marker, and per course only the newest one stays open. Files from the old
Electron app (1.x) are no longer read: convert them once by hand before opening them with this app.

## ECAM timetable

Settings → **Horaire ECAM**: paste the ICS link of your ECAM timetable (the same one `ecam-sync` sends to
Google Calendar). The link contains a personal token: it stays in `device.json` on this device, is never
synced, never backed up and never shown in error messages. Paste it once on each device.

- The app downloads the timetable at start-up, every 6 hours while it stays open, and on **Actualiser**.
  The last copy is kept in `timetable.json` (local, not synced); a failed or empty download keeps it and
  touches nothing.
- **Lier les cours**: each course code found in the timetable (`TH2C`) is linked once to one of your
  courses, used to create a new course (name and quadrimester suggested), or ignored. Links are synced.
- **Exams** (`CODE:Name[ECRIT]` / `[ORAL]`) of linked codes become planning exams ("Thermo (écrit)"),
  so they feed the countdown and the next-exam card. A new download updates their time; an exam that
  disappears from the timetable is removed. An exam you edit by hand is left alone; an exam you delete
  stays deleted. Past exams are never touched.
- The course picker shows **Aujourd'hui**: today's courses from the timetable (ignored codes hidden,
  unlinked ones greyed; tapping one opens the linking screen).
- Update the app on every device before setting the link: an older build rewriting `data.json` would drop
  the links and the import information.

## WebDAV sync

Settings → WebDAV. For Nextcloud the URL looks like
`https://cloud.example.com/remote.php/dav/files/<user>`; the file defaults to `/EtudeTimer/data.json`
(folders are created if missing). Use a Nextcloud **app password** (Settings → Security).

- Merge is per item: the most recent modification wins, nothing is lost when two machines edit
  different things. **Deletions propagate** (tombstones, kept one year). An item edited after it was
  deleted elsewhere is kept.
- The upload uses `If-Match`/`If-None-Match` (ETag): if the remote file changed meanwhile, the app
  re-reads and re-merges instead of overwriting. An unreadable remote file is never overwritten.
- Nothing is uploaded when there is nothing new.
- TLS certificate validation is never disabled: a server with a self-signed certificate must be
  trusted by the OS.
- The password is stored **in clear text** in `device.json` (permissions 600 on Linux). Use an app
  password.
- **Update every device to v2.4.0 or later.** An older version (2.3.x and before) does not know the
  weekly-goal settings (weekly goal, daily minimum for the streak) and cannot keep them: syncing with it
  may bring them back to their defaults.

## Alerts

(Android: see "Background timer" above. The `flutter_local_notifications` package is also resolved on
Windows/Linux builds but unused there; if a Windows build fails on it, please report the error.)

- Sound: Linux plays the freedesktop "complete" sound if `canberra-gtk-play` or `paplay` exists,
  otherwise the system beep; Windows uses the system beep.
- Desktop notification: Linux via `notify-send` (if installed). **No Windows toast**: on Windows the
  window is brought to the front and a message is shown in the app.

## Tests

The business logic (`lib/core/`) has no Flutter dependency and is covered by tests:

```bash
flutter test
```

They cover the store, sync/merge (two simulated machines with an
in-memory server, plans included), the WebDAV client (against a local fake server), Pomodoro/Flow state
machines (fake clock), statistics (including per-course totals), blocus, the quadrimester filter, the planning calendar, the single-instance lock, the background-session logic (notification plan, alarms, restore, headless Pause/Resume) (about 415 tests).

## Project layout

```
lib/core/       pure Dart: models, data_store, quadri, catalog, planning, paths, device_config,
                webdav_client, sync, pomodoro, flow, session, stats, motivation, course_colors,
                formatting, single_instance
lib/platform/   window management (window_manager), sound/vibration/notifications
lib/ui/         Material 3 app: theme (Galet colours), layout, controller, screens (timer, courses, planning, stats,
                settings), widgets (course sidebar, dialogs, charts)
test/           unit tests for lib/core
scripts/        bootstrap + build scripts      installer/   Inno Setup script
tool/           make_icons.py (app icons)
```

## Known limitations

- No tray icon, no drag-and-drop reordering, no CSV export, no sync conflict UI (automatic merge only).
- Android: the background timer was written without a device to test on (see README notes); no iOS build.
- No wallpaper-based dynamic color and no colour palettes any more: the theme is Galet dark, light or
  system. `Settings.palette` is still kept in `data.json` for compatibility with older versions only.
- Flow Zone breaks are no longer recorded in the data (they never counted in statistics anyway).
