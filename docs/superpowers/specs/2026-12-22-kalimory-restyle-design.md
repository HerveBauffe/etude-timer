# Restyle after Kalimory: design

Date: 2026-12-22. Status: approved 2026-12-22.
Mockups: https://claude.ai/artifact/HE7FsAM6Nkz9BHRNiCsXBT (option A). Replaces the parts of `2026-12-01-galet-ui-design.md` named below.

## Intent

The request: make Étude Timer look like Kalimory, an Android app whose interface the user loves (bold type, big rounded shapes, wavy timer ring, native Android colours).

- **Goals:** the look of mockup A on every screen, phone and desktop; an Android app that feels native.
- **Non-goals:** no new feature, no data or sync change, no change in `lib/core/`.
- **Would make it a failure:** a timer that is heavier to run, digits harder to read, courses no longer recognisable by colour, controls overlapped in small windows.

## Decided by the user

- Timer A: wavy ring, big digits, no cream disc.
- Desktop keeps the current Galet colours (dark and light).
- Android uses Material You colours, taken from the wallpaper.

## Approaches

1. **Wavy ring, one component set, two colour sources (picked).** Same widgets everywhere; only `GaletColors` differs by platform.
2. **Keep the cream disc and restyle around it.** More distinctive, but it clashes with the new shapes. Rejected after seeing both.
3. **Separate Android interface.** Could follow Android more closely, but doubles every screen to maintain. Rejected.

Kalimory is GPL-3.0: we recreate the look and copy no code or asset. Onest comes from Google Fonts (OFL).

## Colours

`GaletColors` stays the only source of UI colours. On Android 12+, it is built from the wallpaper's `ColorScheme` (package `dynamic_color` 1.9; 2.x uses the separate `material_ui` library, whose types do not match ours); elsewhere, and on older Android, it keeps today's constants. The package also reports accent colours on Linux and Windows: they are ignored.

| Token | Android (Material role) | Desktop |
|---|---|---|
| ground / panel / raised | surface / surfaceContainer / surfaceContainerHigh | unchanged |
| track, emptyDot | surfaceContainerHighest | unchanged |
| ink / muted | onSurface / onSurfaceVariant | unchanged |
| braise (block running, main button) | primary | unchanged |
| petale (break) | tertiary | unchanged |
| new: overtime | tertiary | braise |
| new: accent / onAccent (selected segment) | primary / onPrimary | ink / ground |
| new: highlight / onHighlight (today card) | primaryContainer / onPrimaryContainer | selected / ink |
| chart | primary | unchanged |

- Overtime and break share one colour on Android: both mean "time for a break". The full wave and the label tell them apart.
- `disc`, `discInk` and `discLabel` disappear.
- The 8 course colours are unchanged. On light themes, bars and rings use a darker shade of the same hue (3:1 against their track); dots keep the original.
- The theme setting (dark, light, system) stays and works with wallpaper colours. The theme follows a wallpaper change when the app comes back to the front.
- If the package leaves out the newer surface roles, the scheme is regenerated from the wallpaper's main colour with `ColorScheme.fromSeed`.

## Type and shapes

- **Onest** (variable, 193 KB) replaces Fraunces, Bricolage Grotesque and Atkinson Hyperlegible Next (883 KB): the app gets smaller.
- Screen titles 34 (phone) / 42 (desktop), weight 800. Body 15-16. Nothing under 12.
- Radii: cards 28, inner rows 16, buttons and selected segments fully round, unselected segments 10 on inner corners.
- Shared widgets, one file each in `lib/ui/widgets/`: connected segments (replaces `SegmentedButton` and the mode pill), scalloped badge, outlined pill button, rounded bar.

## Timer

- **Ring:** elapsed part is a wave (10 lobes, round ends), the rest a plain arc with a small gap. Overtime: full closed wave. Paused: `muted`, as today.
- **Digits:** Onest 800. The colon stays fixed, minutes align to its left and seconds to its right, so the display doesn't shake without the wide gaps of fixed-width digits. `1:18:42` shrinks to fit.
- **Under the ring:** "14:05 → 14:30", or "Commencé à 14:05 · pause prête" in overtime. It replaces the two time bubbles and hides when they did.
- **Cycle:** 4 bars (one per block of the cycle) instead of dots.
- **Controls:** one pill holding Passer, a wide labelled main button (Démarrer, Pause, Reprendre...) and ⋯. Flow Zone keeps Arrêter on the left.
- **No glow, no blur, no animation.** The wave does not move. One rebuild per second, only the ring, still inside its `RepaintBoundary`; the wave path is cached per size.
- **Small windows:** same shrink order as today (shrink ring to 240 dp, drop cards, drop markers and times, shrink further, ring only). Only the measurements in `layout.dart` change.

## Other screens

- **Phone header:** one header instead of the top bar plus the timer header. The course name opens the picker; quadrimestre and sync sit on the right. **The row of recent-course chips goes away:** recents are in the picker, one tap further.
- **"Révision prévue" chip:** kept on desktop. Dropped on phones, where the today card already offers today's revision with ▶ (tomorrow's stays visible in the picker and Planning).
- **Motivation cards:** same content; the today card is highlighted and its ▶ becomes a scalloped badge.
- **Planning, phone:** outlined "Révision" and "Examen" pills, connected Semaine/Mois, day tiles, then the chosen day's list. Drag, rolling window and month view keep working as they do now.
- **Stats:** the week's total in large type, the 7 days as circles, then the same filters, per-course list, chart, heatmap and blocus as today.
- **Cours, Réglages, dialogs, sheets, course panel, desktop Planning and Stats:** same layout, new type, shapes and components.

## Linux renderer

Impeller (OpenGL) draws stray triangles and jagged arcs, so the Linux runner turns it off (`linux/runner/my_application.cc`, done, not committed). The wavy ring needs this too.

## Checking

- Unit tests: token mapping from a sample `ColorScheme`, fallback without one, text contrast (4.5:1) on both themes and two sample wallpapers, course shade contrast on light, wave geometry at 0, 25 and 100 %.
- Widget tests: timer states, no overflow at the existing window sizes, segments, phone header.
- Captures of the real Linux app at 1x and 2x, compared with the mockup.
- Android: needs a phone or emulator; none is connected now. Windows: circles to be checked on a real machine.

## Order of work

1. Colour tokens, Material You, Onest.
2. Shared widgets.
3. Timer: ring, controls, layout, cards.
4. Phone header and navigation.
5. Planning, Stats, then the remaining screens.
6. CLAUDE.md and README, full check.

The app works after each step.

## Left to the builder

Exact spacing, wave amplitude per size, icon choice, hover and focus styles.
