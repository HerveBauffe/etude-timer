# GNOME Top-Bar Progress Bar Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A thin progress bar for the current Pomodoro phase in the GNOME top bar, redrawn at most once a minute, fed by a small file the app writes only when the plan changes.

**Architecture:** `planSession` (pure, `lib/core/session.dart`) gains a `PanelBar? bar` describing the bar. On Linux a `PanelFileBackend` (a `SessionBackend`) writes it atomically to `$XDG_RUNTIME_DIR/etude-timer/panel.json` with the app's PID, or deletes the file when there is no bar. A GNOME Shell extension `etude-timer@etudetimer.be` watches that folder and draws the bar, redrawing itself every 60 s.

**Tech Stack:** Dart / Flutter (lib/core, lib/platform), GNOME Shell 51 extension (ESM JavaScript, St + Cairo), CMake install rules, shell + RPM spec.

**Spec:** `docs/superpowers/specs/2026-12-20-gnome-panel-progress-design.md`

## Global Constraints

- `lib/core` stays pure Dart (no Flutter imports).
- Code comments and strings in French.
- No hex colours in Dart outside `lib/ui/theme.dart` (the extension's JS colours are fine: not Dart UI).
- Android notification and Windows unchanged; no new Dart package.
- The app never wakes up just for the bar: the file is written only when `SessionCoordinator.sync` applies a new plan.
- Extension redraws every 60 s (`GLib.timeout_add_seconds(…, 60, …)`) plus on file change, never faster.
- Never launch a test build on `~/.config/etude-timer/data.json`: run a copy outside `build/` with an empty `EtudeTimerData/` next to the executable, and check the real `data.json` mtime is unchanged.
- Don't run `dart format` on the project.

## Review Focus

1. App crashes or is killed mid-block → the extension must hide the bar (PID no longer in `/proc`), not show a stale bar until logout.
2. `$XDG_RUNTIME_DIR` unset or not writable → the app must keep working; nothing written, no error shown to the user. (Test in Task 2.)
3. Folder `$XDG_RUNTIME_DIR/etude-timer` absent when the shell starts (app never run yet) → the extension must still pick up the file once the app creates it.
4. Two app instances are impossible (single-instance lock), but a portable test copy can run alongside: last writer wins — acceptable, note only.
5. Phase ends while the shell is idle → the next 60 s redraw shows a full bar (work) until the app writes the next plan; a break past its end shows full too, never > 100 % or negative. (Clamp in the extension; the Dart test in Task 1 pins start < end.)

---

### Task 1: Bar description in `planSession`

**Files:**
- Modify: `lib/core/session.dart` (`SessionPlan`, `planSession`)
- Test: `test/session_test.dart` (new group `barre de la barre du haut (GNOME)` inside `main`, next to `plan de notification`)

**Interfaces:**
- Produces:
  ```dart
  /// Barre de progression de la phase en cours (extension GNOME).
  class PanelBar {
    final String kind;       // 'work' | 'break'
    final int? startMs;      // début de la phase (ms depuis 1970) ; null si figée
    final int? endMs;        // fin prévue ; null si figée
    final double? frozen;    // fraction 0..1 figée (en pause) ; null si elle avance
    const PanelBar({required this.kind, this.startMs, this.endMs, this.frozen});
    Map<String, Object?> toJson(); // {'kind','startMs','endMs','frozen'}
  }
  ```
  `SessionPlan` gets `final PanelBar? bar;` (constructor param `this.bar`), and `toJson()` includes `'bar': bar?.toJson()` so the `key` changes when the bar changes.

- [ ] **Step 1: Write the failing tests** (use the group's `snapPomo` / `snapFlow` helpers, copied as in `plan de notification`):
  - `bloc de travail : barre « work » du début à l'objectif` — `pomo.startWork('c1')`, advance 5 min; `bar.kind == 'work'`, `bar.endMs` closeTo target (now + 20 min, ±5), `bar.endMs - bar.startMs == 25 * 60 * 1000` (±5), `bar.frozen == null`.
  - `au-delà de l'objectif : mêmes bornes (l'extension la montre pleine)` — advance 30 min after start; `bar.kind == 'work'`, `bar.endMs < clock.t.millisecondsSinceEpoch`.
  - `en pause : barre figée à la fraction écoulée` — start, advance 10 min, `togglePause()`; `bar.frozen` closeTo `0.4` (±0.001), `bar.startMs == null`, `bar.endMs == null`, `bar.kind == 'work'`.
  - `pause courte : barre « break »` — start, `skip()` into the short break, advance 1 min; `bar.kind == 'break'`, `bar.endMs - bar.startMs == pomo.totalSeconds * 1000` (±5).
  - `Flow au travail : pas de barre` — `flow.start('c1')`, advance 10 min; `plan.active` and `plan.bar == null`; also paused Flow → `bar == null`.
  - `pause méritée du Flow : barre « break »` — `flow.start`, advance 50 min, `stop()`, `confirmReview(withBreak: true)`, advance 1 min; `bar.kind == 'break'`, `bar.endMs - bar.startMs == flow.breakTotalSeconds * 1000` (±5).
  - `inactif : pas de barre` — `SessionPlan.inactive.bar == null`.
  - `la barre fait partie de la clé` — two plans equal except `bar` have different `key`.

- [ ] **Step 2: Run to verify they fail**
  Run: `flutter test test/session_test.dart --name "barre de la barre du haut"`
  Expected: compile error (`bar` / `PanelBar` undefined).

- [ ] **Step 3: Implement**
  In `planSession`: running Pomodoro (work, overrun, break) → `PanelBar(kind: isWork ? 'work' : 'break', startMs: targetMs - p.totalSeconds * 1000, endMs: targetMs)`; paused Pomodoro → `PanelBar(kind: …, frozen: (p.elapsedSeconds / p.totalSeconds).clamp(0.0, 1.0))` (guard `totalSeconds <= 0` → `frozen: 0`); Flow break → `PanelBar(kind: 'break', startMs: end - f.breakTotalSeconds * 1000, endMs: end)`; Flow working → no bar.

- [ ] **Step 4: Run to verify they pass**
  Run: `flutter test test/session_test.dart`
  Expected: all pass (existing tests unchanged).

- [ ] **Step 5: Commit**
  `git add lib/core/session.dart test/session_test.dart && git commit -m "feat(session): describe the phase progress bar in the session plan"`

### Task 2: `PanelFileBackend` writes the file on Linux

**Files:**
- Create: `lib/platform/panel_linux.dart`
- Modify: `lib/main.dart` (line ~83, where `sessionBackend ?? const NoopSessionBackend()` is chosen)
- Test: `test/panel_linux_test.dart`

**Interfaces:**
- Consumes: `SessionPlan.bar`, `PanelBar.toJson()` (Task 1).
- Produces:
  ```dart
  class PanelFileBackend implements SessionBackend {
    PanelFileBackend({required String dir, required int pid});
    /// Dossier `$XDG_RUNTIME_DIR/etude-timer`, ou null si la variable manque.
    static String? defaultDir(Map<String, String> env);
    String get path; // '$dir/panel.json'
    @override Future<void> apply(SessionPlan plan);
  }
  ```
  File content: `{"pid": <int>, "kind": "work"|"break", "startMs": <int|null>, "endMs": <int|null>, "frozen": <double|null>}`.

- [ ] **Step 1: Write the failing tests** (temporary dir from `Directory.systemTemp.createTempSync`):
  - `écrit la barre avec le PID` — apply a plan with `PanelBar(kind: 'work', startMs: 1000, endMs: 2000)`; the decoded file equals `{'pid': 42, 'kind': 'work', 'startMs': 1000, 'endMs': 2000, 'frozen': null}`.
  - `crée le dossier s'il manque` — `dir` is a not-yet-existing subfolder; after apply, file exists.
  - `pas de barre : supprime le fichier` — write one, then apply `SessionPlan.inactive`; file gone. Applying inactive with no file → no exception.
  - `écriture atomique : pas de fichier temporaire laissé` — after apply, the folder contains only `panel.json`.
  - `dossier impossible à créer : aucune exception` — `dir` under a regular file (e.g. `'${file.path}/x'`); `apply` completes without throwing.
  - `defaultDir` — `{'XDG_RUNTIME_DIR': '/run/user/1000'}` → `'/run/user/1000/etude-timer'`; `{}` → `null`; `{'XDG_RUNTIME_DIR': ''}` → `null`.

- [ ] **Step 2: Run to verify they fail**
  Run: `flutter test test/panel_linux_test.dart`
  Expected: compile error (file / class missing).

- [ ] **Step 3: Implement**
  Write to `panel.json.tmp` then `rename` (atomic, so the extension never reads half a file); swallow every `FileSystemException` (the bar is a comfort). In `main.dart`, on `Platform.isLinux` with a non-null `defaultDir(Platform.environment)`, pass `PanelFileBackend(dir: …, pid: pid)` (`dart:io` `pid`) as the session backend; Android keeps its backend, others `NoopSessionBackend`.

- [ ] **Step 4: Run to verify they pass**
  Run: `flutter test test/panel_linux_test.dart && flutter analyze`
  Expected: all pass; `No issues found!`

- [ ] **Step 5: Commit**
  `git add lib/platform/panel_linux.dart lib/main.dart test/panel_linux_test.dart && git commit -m "feat(linux): write the phase progress for the GNOME top bar"`

### Task 3: The GNOME Shell extension and its installation

**Files:**
- Create: `linux/gnome-extension/etude-timer@etudetimer.be/metadata.json`
- Create: `linux/gnome-extension/etude-timer@etudetimer.be/extension.js`
- Modify: `linux/CMakeLists.txt` (install the folder into the bundle as `gnome-extension/`, next to the `install-desktop-entry.sh` rule, line ~103)
- Modify: `linux/install-desktop-entry.sh` (copy to `$DATA/gnome-shell/extensions/etude-timer@etudetimer.be`, then `gnome-extensions enable etude-timer@etudetimer.be 2>/dev/null || true`, and print that a logout / login is needed the first time)
- Modify: `scripts/build_rpm.sh` (`%install`: move `/opt/etude-timer/gnome-extension/etude-timer@etudetimer.be` to `%{_datadir}/gnome-shell/extensions/`; `%files`: add that folder)

**Interfaces:**
- Consumes: the `panel.json` format from Task 2.

- [ ] **Step 1: Write `metadata.json`**
  `{"uuid": "etude-timer@etudetimer.be", "name": "Étude Timer", "description": "Progression du bloc en cours d'Étude Timer dans la barre du haut.", "shell-version": ["51"]}`

- [ ] **Step 2: Write `extension.js`** (ESM, `export default class extends Extension` with `enable()` / `disable()`)
  - A `PanelMenu.Button` (`dontCreateMenu = true`, not reactive) containing an `St.DrawingArea` of 48 × 6 px, centred vertically; added with `Main.panel.addToStatusArea(uuid, button, 0, 'right')`; hidden when there is no valid state.
  - State: read `GLib.get_user_runtime_dir() + '/etude-timer/panel.json'`; hide if missing, unparsable, or `!GLib.file_test('/proc/' + pid, GLib.FileTest.EXISTS)`.
  - Fraction: `frozen` if not null, else `(Date.now() - startMs) / (endMs - startMs)`, clamped to [0, 1] (`endMs <= startMs` → 1).
  - Cairo drawing: track `rgba(255,255,255,0.18)`, fill work `#FF6A4A`, break `#E9B8CB`, frozen `#9EA1B3`, rounded ends; three 1 px ticks at ¼, ½, ¾ in `rgba(255,255,255,0.45)`.
  - Watch the **folder** (`Gio.File.monitor_directory`), creating it with `GLib.mkdir_with_parents(dir, 0o700)` if absent, and re-read on any event; `GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 60, …)` returns `GLib.SOURCE_CONTINUE` and calls `queue_repaint()` after re-reading.
  - `disable()` cancels the monitor, removes the timeout, destroys the button, and nulls every field.

- [ ] **Step 3: Check the JS syntax**
  Run: `node --check linux/gnome-extension/etude-timer@etudetimer.be/extension.js` if `node` exists (else `gjs -c 'import("file://…")'` is not possible without the Shell, so skip and rely on Task 4).
  Expected: no output.

- [ ] **Step 4: Wire the installation and check the bundle**
  Run: `flutter build linux --debug && ls build/linux/x64/debug/bundle/gnome-extension/etude-timer@etudetimer.be`
  Expected: `extension.js  metadata.json`.
  Run: `sh -n linux/install-desktop-entry.sh && bash -n scripts/build_rpm.sh`
  Expected: no output.

- [ ] **Step 5: Commit**
  `git add linux/gnome-extension linux/CMakeLists.txt linux/install-desktop-entry.sh scripts/build_rpm.sh && git commit -m "feat(linux): GNOME Shell extension showing the block progress in the top bar"`

### Task 4: Try it

- [ ] **Step 1: Nested GNOME** (needs `mutter-devkit`; ask the user to run `! sudo dnf install mutter-devkit` if missing). Copy the extension into a scratch `XDG_DATA_HOME`, enable it in a scratch `XDG_CONFIG_HOME` (`dbus-run-session` + `gsettings set org.gnome.shell enabled-extensions "['etude-timer@etudetimer.be']"`), run `gnome-shell --devkit`, and write a hand-made `panel.json` (current PID, work, start = now − 10 min, end = now + 15 min) into the nested session's runtime dir.
  Expected: bar ~40 % filled; `journalctl --user -b | grep -i etude` shows no JS error.
- [ ] **Step 2: Real app, isolated data:** copy the bundle outside `build/` with an empty `EtudeTimerData/`, launch it, start a 1-min block; check `panel.json` appears, pauses update it, the block's end changes it, quitting leaves the bar hidden. Check the real `data.json` mtime is unchanged.
- [ ] **Step 3: The user installs it for real** (copy to `~/.local/share/gnome-shell/extensions/`, enable, logout / login) and confirms what they see.
