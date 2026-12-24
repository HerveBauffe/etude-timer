Application Vibe-coded.

# Étude Timer (v2.7.1)

A study-time tracker for Windows, Linux **and Android** (phone and tablet). It records study time per
course with two timer methods (Pomodoro, Flow Zone), shows statistics (heatmap, charts, monthly detail,
exam-cram periods), plans revisions and exams, imports the ECAM timetable, and syncs its data over
WebDAV (Nextcloud or any other server).

Written in **Flutter**. It replaces an older Electron app (1.x), with a much smaller package and a
simpler interface: dark theme by default, light or system theme on request, wallpaper colours on
Android 12 and later. The interface is in French.

## Features

- **Organization**: folders (year, semester…) → course unit (UE) → course. Create, rename and delete at
  every level, move a UE to another folder or a course to another UE, archive finished UEs (their history
  is kept, in an "Archives" section). All of this lives in the **Cours** tab.
- **Quadrimesters**: each course belongs to **one** quadrimester (Q1 or Q2); a UE can span both (its span
  comes from its courses). A **Q1 / Q2 / Q1+Q2 toggle** in the side bar (top bar on phones) filters the
  courses shown everywhere: timer, courses, planning, statistics, motivation cards. The choice is kept
  per device (`device.json`).
- **Timer**: a large ring with bold digits. The elapsed part is a wave, the rest a smooth arc; once the
  Pomodoro target is passed the whole ring becomes a wave. The start and end times are written below.
  As the window gets smaller the ring first shrinks (down to 208 px) to keep the motivation cards, then
  the cards hide, then the markers and times, then the ring shrinks further, and finally only the ring
  remains (tap it to pause).
- **Course selection**: a searchable course picker (**Ctrl+K**) with sections **Aujourd'hui** (today's
  classes from the ECAM timetable), **Prévu** (revisions planned for today or tomorrow) and **Récents**
  (**Alt+1 … Alt+3** pick the first three). On a wide desktop window the picker stays open next to the
  timer; otherwise it opens as a sheet, and on phones from the course name at the top. Each course
  has its own colour, derived from its id, so it is the same on every device. A planned revision also
  shows as a "Révision prévue" chip in the timer header (not on phones, where the first card offers it).
- **Pomodoro**: adjustable work block (default 25 min), short and long breaks (long break after N
  blocks). Each phase is started by hand. When the target is reached you get a sound, a desktop
  notification and the window comes to the front, **but the timer keeps running** (overtime) so your
  real study time is recorded. **Pause/Resume** (not a break) and **Skip** (go straight to the next
  phase). The cycle rolls on: after the long break the next block is block 1 again. **Arrêter** (first
  item of the ⋯ menu) saves the running block and returns to rest; the stopped block counts as done.
  It can also stop a break. After **more time away than the long break** (15 min by default),
  counted from the last moment worked and also while a block or break is paused, the cycle is back at
  block 1; a paused block keeps its time (this survives a restart). The course can change during a break and at rest; it is locked only while a work
  block runs. Breaks are never recorded.
- **Flow Zone**: a free stopwatch with Pause. On stop you get a review screen and an earned break (an
  adjustable percentage of the time worked) that you can start or skip. An optional **goal**
  (*Objectif*, left of the start button, or in the ⋯ menu during a session) is either a working time
  (30 min to 2 h, pushed back by pauses) or an end time ("until 15:30", pauses don't change it). The
  ring then counts down; once reached you get the same alert as in Pomodoro and the timer keeps running
  until you stop. A goal lasts one session.
- **Markers** (*repères*): one-line "where I left off" notes per course ("page 12"), synced. A course
  can have several; its open markers are listed under the course title on the timer screen (3 lines,
  then "+N" to unfold the rest). Tap a marker to edit it in place (Enter or clicking elsewhere saves,
  Esc cancels, an empty text deletes it), tick ✓ when that part is finished, and add one with
  "+ repère" (or ⋯ → "Repère"). During a Pomodoro break and on the Flow review the markers are
  highlighted, with the first one ready to edit. Markers are not study time and never appear in the
  history.
- **Manual time and history** (⋯ menu): **Temps** adds a duration on a date after the fact;
  **Historique** shows one row per day with the day's total for the course (25 + 75 min → 100 min).
  ✎ sets that day's total, 🗑 deletes the day. If two devices change the same day's total while offline,
  both manual entries survive the sync and the day shows their sum: set it once more afterwards.
- **Motivation cards** on the timer screen: the *day ring* fills with one segment per completed
  block, up to the blocks needed today to keep up with your weekly goal;
  *streak* counts consecutive days reaching a daily minimum; *next exam* shows progress toward the next
  exam. The weekly goal and the daily minimum are synced settings.
- **Planning**: calendar with **month** and **week** views. A **revision** has a title, a course and an
  optional estimated duration; an **exam** has a title, a course, a date and a time. Revisions can be
  ticked as done; the next exam is shown with a countdown. Tapping a revision opens the timer on its
  course (unless a work block is running); to edit it use the pencil button (week view and phone list)
  or long-press / right-click (month view). Tapping an exam opens the editor.
- **Statistics**: today / week / month cards, study time per course (all time, this month, this week),
  a yearly heatmap, a minutes-per-day bar chart (30 / 90 / 365 days; weekly bars over 365 days), the
  monthly total with an ISO-week breakdown, and a per-course filter. Only work time counts, and
  everything follows the quadrimester filter. A timed block that crosses midnight counts on each day
  for its part.
- **Blocus (exam-cram periods)**: named date ranges; for the filtered course, one total per blocus next
  to the total over the whole period. Several can coexist; deleting one never deletes study time.
- **Theme**: dark (default), light or system. On Android 12 and later the colours follow the wallpaper
  (Material You); elsewhere the app has its own palette. Course colours are the same everywhere. Bundled
  font: Onest.
- **WebDAV sync**: at start-up, at a regular interval, on close and on demand. See below.
- **Data location**: default per-OS folder, **portable mode**, or any folder you choose.
- **Single instance** (desktop): launching the app a second time brings the open window to the front.

## Layout

| Width | Layout |
|---|---|
| Phone, < 600 dp | top bar (course pill, recents, Q1/Q2 toggle, sync button), **bottom navigation bar**; compact month calendar (dots + the selected day's list) |
| Tablet, 600–900 dp | side navigation rail; course picker as a sheet |
| Tablet, ≥ 900 dp | side rail + course picker next to the timer |
| Desktop window | drawer below 720 px, rail from 720 px, course picker next to the timer from 1000 px; never a bottom bar |

## Android

The same code base builds for Android.

- Data lives in the app's private storage. There is no folder picker: **WebDAV sync is the way to move
  data between devices** (same server and file path as on the computer; the `data.json` format is the
  same). Android's automatic backup covers the study data but **excludes `device.json`** (WebDAV
  password), `session.json` and `timetable.json`, see `android/app/src/main/res/xml/`.
- The system **Back** button returns to the timer tab; while a timer runs (work block, break or Flow) it
  never closes the app.
- **Background timer**: with the screen off or the app in the background, the timer keeps running.
  - A **persistent notification** (foreground service) shows the time, drawn by Android itself (native
    chronometer) so it stays exact even when the app is frozen, with a **Pause / Resume** button.
    Pomodoro work counts down (then up in overtime), a break counts down, Flow counts up (down
    to its goal when it has one).
  - At the end of a work block or a break, or at a Flow goal, an **exact alarm** fires a high-priority notification with a
    *full-screen intent*: it **wakes the screen** when it is off or locked, and shows as a heads-up
    banner (sound + vibration) when the screen is on.
  - The running session is saved in `session.json`. If the system kills the app or you swipe it away,
    the notification and the alarm survive; reopening the app restores the session with the correct
    elapsed time. Pause/Resume also works when the app is no longer in memory.
  - Safety nets: a Pomodoro block left running more than 2 h past its target is capped to the target
    and paused on restore; a Flow session longer than 6 h is capped to 4 h and paused.
  - Permissions (Réglages → "Chrono en arrière-plan"): **notifications** (Android 13+, asked at the
    first session) and **full-screen notifications** (Android 14+, opens a system screen). Exact alarms
    are granted automatically (`USE_EXACT_ALARM`). Without notifications, the app falls back to
    in-app vibration and a message.
  - Some phone makers (Xiaomi, Huawei, Samsung, OnePlus…) kill background apps aggressively: if the
    timer stops, set Étude Timer's battery usage to "unrestricted".
- WebDAV over plain `http://` is blocked by Android by default: use `https://`.
- The application id is `be.etudetimer.etude_timer`. A build with the old id (`com.example.etude_timer`)
  is a different app: sync it, install the new one, sync again, then uninstall the old one.

Build (needs the Android SDK and JDK 17, see `flutter doctor`):

```bash
./scripts/bootstrap.sh            # once: fills in missing platform files and runs pub get
flutter run                       # on a connected device or emulator
./scripts/build_android.sh        # → dist/app-arm64-v8a-release.apk (+ other ABIs); --aab for a bundle
```

Without a signing key (`android/key.properties`), release builds are signed with the debug key: fine
for your own devices, not for publishing.

### Android troubleshooting

- **`invalid_icon … ic_stat_timer could not be found`**: release builds strip unreferenced resources;
  `android/app/src/main/res/raw/keep.xml` keeps the icon.
- **No notification or no permission prompt**: the app shows the reason in a message when the session
  starts.
- **`Android sdkmanager did not install NDK 28.2.13676358`**: Flutter asks Gradle for a given NDK and
  Gradle tries to install it with `sdkmanager`; that fails when the command-line tools are missing,
  licences are not accepted, or the JDK is too new for `sdkmanager`. Fix, in this order:
  1. Android Studio → *SDK Manager → SDK Tools*: tick **Android SDK Command-line Tools (latest)** and
     (with *Show Package Details*) **NDK (Side by side) 28.2.13676358**, then Apply.
  2. `flutter doctor --android-licenses` (accept everything), then `flutter doctor -v`.
  3. Point Flutter at Android Studio's bundled JDK: `flutter config --jdk-dir "<Android Studio>\jbr"`.
  4. Still failing? The app has **no native code**, so it does not need the NDK: remove the
     `ndkVersion` line from `android/app/build.gradle.kts`. Release builds may then print a harmless
     "unable to strip native libraries" warning.
- **`WARNING: A restricted method in java.lang.System has been called … --enable-native-access`**: a
  harmless notice from Gradle on a recent JDK (24+). Using JDK 17 or 21 (step 3 above) removes it.

## Requirements

- [Flutter](https://docs.flutter.dev/get-started/install) **3.38.1 or newer** (required by
  `flutter_local_notifications` 22), with desktop support.
- Linux: `sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev`
  (`rpm-build` too for the RPM package).
- Windows: Visual Studio 2022 with the "Desktop development with C++" workload.
- Android: Android SDK + JDK 17 (Android Studio installs both).

## First run

The platform folders (`android/`, `linux/`, `windows/`) are in git; `bootstrap` only fills in what is
missing:

```bash
./scripts/bootstrap.sh          # Windows: scripts\bootstrap.ps1
flutter run -d linux            # or: flutter run -d windows
```

`bootstrap` runs `flutter create --platforms=windows,linux,android --project-name etude_timer --org be.etudetimer .`,
removes the sample widget test it adds, and runs `flutter pub get`.

## Build

```bash
./scripts/build_linux.sh                                              # Linux   → dist/EtudeTimer-linux-x64.tar.gz
./scripts/build_rpm.sh                                                # Fedora  → dist/etude-timer-<version>.x86_64.rpm (installs to /opt/etude-timer, menu entry + icon)
powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1    # Windows → dist\*.zip (portable)
```

The Linux and Windows scripts print the size of the build folder and of the archive. An optional
Windows installer script for [Inno Setup](https://jrsoftware.org/isinfo.php) is in
`installer/etude_timer.iss`.

**Linux menu and dock icon.** On X11 the window shows the app icon. On Wayland (GNOME, KDE…) the dock
takes the icon from a desktop entry: run `./install-desktop-entry.sh` once from the unpacked folder (it
only writes to `~/.local/share`; run it again if you move the folder). The RPM installs the entry itself.

**App icon.** Every icon (Android legacy + adaptive + monochrome, Windows `.ico`, Linux PNG) is drawn by
`python3 tool/make_icons.py` (needs Pillow) from one design: the timer disc with its ember arc on a dark
tile with a light rim. Edit the script and run it again to change the icon.

**About size.** Flutter always ships its engine (a native library plus the ICU data file), so the
unpacked folder is not as small as a native app; the compressed archive is what matters for
distribution. The app itself stays light: five plugins (`window_manager`, `file_selector`,
`path_provider`, `flutter_local_notifications`, `package_info_plus`) and two pure-Dart packages for the timetable
(`timezone`, `rrule`). There is no `flutter_localizations` (French strings are a hand-written delegate)
and no charting library (charts and heatmap are drawn with `CustomPaint`). The three font families add
about 0.5 MB to the Linux archive.

## Data

| What | Windows | Linux |
|---|---|---|
| Default folder | `%APPDATA%\etude-timer` | `~/.config/etude-timer` (or `$XDG_CONFIG_HOME`) |
| Portable | `EtudeTimerData\` next to the `.exe` | `EtudeTimerData/` next to the executable |

- `data.json`: your data (synced). It can live in another folder (Réglages → Emplacement des données).
- `location.json`: pointer to that custom data folder.
- `device.json`: settings for this device only (WebDAV credentials, last sync, quadrimester filter,
  ECAM link). **Never synced, never backed up.**
- `session.json`: the running timer, so it survives a crash or a kill.
- `timetable.json`: last downloaded ECAM timetable (local cache).
- `close.log`: step-by-step log of the last shutdown (no study data); if the app ever crashes on exit,
  the last line shows how far it got.

Portable mode: create a folder named `EtudeTimerData` next to the executable (the Windows build script
does it for the portable zip). Remove it to go back to the default location.

If `data.json` sits in a folder synced by another tool (Syncthing, Nextcloud client…), the app merges
the file it finds on disk before each write, with the same rules as WebDAV sync. WebDAV is still the
better choice when two devices are used at the same time.

The data format is version **4**. Older formats are not converted: version 3 notes and files from the
old Electron app (1.x) are not read.

## ECAM timetable

Réglages → **Horaire ECAM**: paste the ICS link of your ECAM timetable (the same one `ecam-sync` sends
to Google Calendar). The link contains a personal token: it stays in `device.json` on this device, is
never synced, never backed up and never shown in error messages. Paste it once on each device.

- The app downloads the timetable at start-up, every 6 hours while it stays open, and on
  **Actualiser**. A failed or empty download keeps the previous copy and changes nothing.
- **Lier les cours**: each course code found in the timetable (`TH2C`) is linked once to one of your
  courses, used to create a new course (name and quadrimester suggested), or ignored. Links are synced.
- **Exams** (`CODE:Name[ECRIT]` / `[ORAL]`) of linked codes become planning exams ("Thermo (écrit)"),
  so they feed the countdown and the next-exam card. A new download updates their time; an exam that
  disappears from the timetable is removed. An exam you edit by hand is left alone; an exam you delete
  stays deleted. Past exams are never touched.
- The course picker's **Aujourd'hui** section lists today's classes (ignored codes hidden, unlinked ones
  greyed; tapping one opens the linking screen).

## WebDAV sync

Réglages → WebDAV. For Nextcloud the URL looks like
`https://cloud.example.com/remote.php/dav/files/<user>`; the file defaults to `/EtudeTimer/data.json`
(folders are created if missing). Use a Nextcloud **app password** (Settings → Security).

- The merge works item by item: the most recent change wins, and nothing is lost when two devices edit
  different things. **Deletions propagate** (tombstones, kept one year). An item edited after it was
  deleted elsewhere is kept, and so is a course or UE that received new study time, plans or markers
  after it was deleted elsewhere.
- The upload uses `If-Match` / `If-None-Match` (ETag): if the remote file changed meanwhile, the app
  reads and merges it again instead of overwriting it. An unreadable remote file is never overwritten.
- Nothing is uploaded when nothing changed.
- `http://` is refused except for local or private addresses (localhost, 10/8, 172.16/12, 192.168/16,
  Tailscale 100.64/10, `fc00::/7`). TLS certificate checks are never disabled: a server with a
  self-signed certificate must be trusted by the OS.
- The password is stored **in clear text** in `device.json` (mode 600 on Linux). Use an app password.
- **Keep every device on the same version.** An older build that rewrites `data.json` may drop the
  fields it does not know, and newer builds do not convert older data formats.

## Alerts

(Android: see "Background timer" above.)

- Sound: Linux plays the freedesktop "complete" sound with `canberra-gtk-play` or `paplay` when one of
  them exists, otherwise the system beep; Windows uses the system beep.
- Desktop notification: Linux via `notify-send` when it is installed. **No Windows toast**: on Windows the
  window comes to the front and a message shows in the app.

## Tests

```bash
flutter analyze
flutter test
```

About 420 tests. The business logic (`lib/core/`, no Flutter imports) is covered by unit tests: store,
merge and sync (two simulated devices with an in-memory server), the WebDAV client (against a local
fake server), the Pomodoro and Flow state machines (fake clock), the background-session logic
(notification plan, alarms, restore, Pause/Resume without the app), statistics, motivation, planning,
the quadrimester filter, the ECAM timetable and exam import, and the single-instance lock. Widget tests
in `test/widgets/` cover the shell layout, timer screen, course picker, markers, motivation cards,
statistics, planning and settings.

## Project layout

```
lib/core/       pure Dart, no Flutter: models, data_store, merge, sync, webdav_client, pomodoro, flow,
                session, day_split, stats, motivation, planning, quadri, catalog, course_colors,
                timetable, timetable_source, ecam_transform, exam_import, paths, device_config,
                single_instance, close_log, formatting, util
lib/platform/   window (window_manager), alerts (sound, notify-send, vibration), wallpaper colours,
                Android session backend
lib/ui/         controller, app shell, layout, theme (Galet or wallpaper colours), French localizations,
                screens/ (timer, courses, planning, stats, settings, timetable links),
                widgets/ (course picker, markers, motivation cards, timer ring, segments, charts, heatmap, dialogs)
test/           unit tests (core) and widget tests (test/widgets/)
scripts/        bootstrap and build scripts      installer/   Inno Setup script
tool/           make_icons.py (app icons)
docs/           design specs
```

## Known limitations

- No tray icon, no drag-and-drop reordering, no CSV export, no sync conflict screen (automatic merge
  only).
- No iOS build.
- No choice of colour palette; wallpaper colours only on Android 12 and later.
