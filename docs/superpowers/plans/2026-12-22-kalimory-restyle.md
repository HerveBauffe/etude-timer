# Kalimory restyle: implementation plan

**Goal:** the look of mockup A on every screen, wallpaper colours on Android.
**Architecture:** `GaletColors` stays the only colour source and is built either from today's constants or from Android's wallpaper scheme. New shapes live in a few shared widgets; screens keep their structure.
**Spec:** `docs/superpowers/specs/2026-12-22-kalimory-restyle-design.md`

## Constraints

- `lib/core/` untouched. No hex colour outside `lib/ui/theme.dart`. French strings and comments.
- One rebuild per second on the timer, ring only. No continuous animation, no blur.
- Text 12 or larger, contrast 4.5:1; bars and rings 3:1 against their track.
- After each task: `flutter analyze` clean, all tests pass, one commit.

## Review focus

- Wallpaper colours unavailable or failing at start: Galet colours, no crash (task 1).
- Light theme: pale course colours readable in bars (task 1).
- Long times (`1:18:42`, `+1:02:14`) stay inside the ring at the smallest size (task 3).
- 3 markers in the default GNOME window: cards still shown, nothing overlaps (task 3).
- Dragging a revision to another day still works in the phone's new week view (task 5).

## Tasks

### 1. Colours and font
- `theme.dart`: drop `disc`, `discInk`, `discLabel`; add `onBraise`, `onPetale`, `overtime`, `onOvertime`, `accent`, `onAccent`, `highlight`, `onHighlight`; `GaletColors.fromScheme(ColorScheme)`; `Color courseFill(String id)` (darkened on light themes until 3:1 against `track`); `buildTheme(Brightness, {ColorScheme? wallpaper})`; `kAppFont = 'Onest'`.
- `lib/platform/wallpaper_colors.dart`: `WallpaperColors extends ValueNotifier<({ColorScheme light, ColorScheme dark})?>`, `Future<void> load()`; null off Android or on error. Loaded in `main.dart` before the first frame, again on resume.
- Tests: `theme_test.dart` (mapping, contrast on two wallpapers in both themes, `courseFill`), `wallpaper_colors_test.dart` (null off Android, error swallowed).

### 2. Shared widgets
- `segments.dart`: `Segments<T>({items, selected, onChanged, expand, enabled})`; replaces every `SegmentedButton` and the mode pill.
- `wave.dart`: `Path wavePath(Offset center, double radius, double amplitude, {double turn})`, `ScallopBorder`, `RoundBar`.
- Tests: selection, disabled state, semantics; wave at 0, 25 and 100 %.

### 3. Timer
- `timer_disc.dart` becomes `timer_ring.dart` (`TimerRing`, `RingPhase`), `layout.dart` renames disc to ring and planets to times; new measurements.
- `timer_screen.dart`: times line, cycle bars, control pill with a labelled main button; colours by phase.
- `motivation_cards.dart`: highlighted today card, scalloped play button.
- Tests: adapt `timer_disc_test`, `layout_test`, `timer_screen_test`, `motivation_cards_test`.

### 4. Phone header
- `app.dart`: course title opens the picker, no recent chips; timer header on phones is the mode choice only.
- Tests: `shell_test`.

### 5. Planning and Stats
- Planning: outlined add buttons, phone week view as day tiles plus the chosen day.
- Stats: week total, seven day circles.
- Tests: `planning_*`, `stats_screen_test`, new phone week drag test.

### 6. Remaining screens, docs, check
- Course panel, Cours, Réglages, dialogs, sheets: radii and type.
- CLAUDE.md, README. Linux captures at 1x and 2x, tablet build with a separate app id, full test run.
