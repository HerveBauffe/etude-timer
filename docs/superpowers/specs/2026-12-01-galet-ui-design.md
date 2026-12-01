# Galet UI redesign — design spec

Approved mockup: https://claude.ai/artifact/2AfWEUbfmHmHzhvj4ESckZ (desktop timer, desktop statistics,
phone timer, phone course picker). This document fixes the values the mockup shows and the decisions
taken while reviewing it. UI strings stay in French.

## Direction

"Galet" (pebble): soft, rounded, organic. Dark mode is the default. One bold element per screen: the light
disc of the timer. The ember colour (Braise) only ever means "a timer is running now".

## Colour tokens

| Token | Dark (default) | Light | Use |
|---|---|---|---|
| `ground` | `#14161D` | `#E4E2EA` | scaffold background |
| `rail` | `#181A22` | `#DCD9E3` | navigation rail / bottom bar |
| `panel` | `#1A1D26` | `#EEECF2` | course panel, cards |
| `raised` | `#232733` | `#F8F7FA` | inputs, chips, secondary round buttons, note bubble |
| `selected` | `#2C3040` | `#D3D0DB` | selected course row, nav indicator |
| `track` | `#262A36` | `#D3D0DB` | ring track, bar tracks, empty dots `#353948` / `#BDB9C8` |
| `ink` | `#ECEAF2` | `#1F2538` | main text |
| `muted` | `#9EA1B3` | `#5B5F73` | secondary text (≥ 4.5:1 on `ground`) |
| `disc` | `#F1EFF5` | `#FFFFFF` | timer disc |
| `discInk` | `#1C1F2A` | `#1C1F2A` | digits on the disc; label on disc `#4A4E60` |
| `braise` | `#FF6A4A` | `#E24A2B` | running work, main play/pause button, today's streak dot |
| `petale` | `#E9B8CB` | `#C9799A` | break ring; text accent `#F2C6D6` / `#9E3F66` |

Course colours (8, picked by a deterministic hash of the course id, same on every device, no data change):
`#B9A4F2 #8DB0F5 #F0B47D #93D3AE #E3D27A #7FC8D6 #E9A0A0 #C7B8A0`.

The five seed palettes are removed. `Settings.palette` stays in the JSON (read and written unchanged, for
compatibility with other devices) but is no longer used. Theme choice is only `dark` / `light` / `system`.

## Type

Bundled fonts (OFL, in `assets/fonts/`): **Fraunces** (variable, axes `SOFT` 100, `WONK` 0, `opsz` 144,
weight 420) for timer digits only; **Bricolage Grotesque** (variable) for titles and card headlines;
**Atkinson Hyperlegible Next** (variable) for body text. Digits always use tabular figures.
Dot-matrix digits were tried and rejected (hard to read).

## Timer screen

Top to bottom: UE name (muted, 14) and course title (Bricolage 40, colour dot 16) on the left, Pomodoro / Flow
Zone pill switch on the right; the resume note as a speech bubble (radius 18/18/18/6, `raised`,
"Note de reprise, <relative date>"); the disc; cycle dots; controls; motivation cards.

- **Disc:** 420 box, ring radius 178, stroke 14, `track` + progress arc (round cap) starting at 12 o'clock.
  Inner disc 300, `disc` colour, soft shadow. Digits Fraunces 86 (70 when the text is longer than 5
  characters, e.g. `+03:12`), label under it ("Bloc 2 sur 4", "Petite pause", "Objectif atteint, le temps
  continue").
- **Planets:** two 80 px round bubbles on the ring: top-right (−45°) start time of the phase, bottom-left
  (135°) planned end (break icon). Overtime: the second shows "prête".
- **Phases:** work = ring `braise`; break = ring `petale`; overtime = ring full + a slow pulsing ember halo
  (3.2 s; static when the platform asks for reduced motion).
- **Flow Zone:** same disc, counting up; ring progress = minutes within the current hour; one planet (start
  time).
- **Cycle dots:** one 12 px dot per block of the cycle: done `ink`, current `braise`, to do `#353948`.
- **Controls:** skip (56, `raised`), play/pause (80, `braise`, glow), ⋯ (56, `raised`). The ⋯ menu holds
  Note, Temps, Historique (the old per-course history list with ✎, moved into a sheet), Terminer la session.
  The long labels ("Démarrer le bloc 1/4 (25 min)") are gone; tooltips/semantics keep them.
- **Removed:** day ribbon, "beat yourself" nudge, weekly summary, end-of-session card (all rejected).

### Motivation cards (3, min height 112, radius 22, `panel`, columns 1.35fr / 1fr / 1fr)

1. **Galets de la semaine:** a jar (118×84, radius 16/16/32/32) of pebbles, one pebble per completed
   work block (block = `Settings.workMin`) this ISO week, coloured by course; empty dashed slots up to the
   goal. Headline "N galets sur G"; line "Encore **K blocs** aujourd'hui pour tenir tes X h" or, when K = 0,
   "Dans le rythme pour tes X h". Goal = `Settings.weeklyGoalMinutes` (default 600).
2. **Série:** "N jours d'affilée" / "Record : M jours" (singular "1 jour"), 7 dots for the last 7 days
   (oldest first, labels L M M J V S D of each day); a day counts when it has ≥ `Settings.streakMinMinutes`
   (default 60) of work. Today not yet reached does not break the streak.
3. **Prochain examen:** course dot + course name, "Examen dans N jours" (reuse `daysUntilLabel` wording),
   bar studied / planned and "4 h 30 / 8 h"; round ▶ button selects that course. Hidden when there is no
   upcoming exam in the visible courses (the grid then has two columns).

## Course selection

Replaces the folder → UE → course tree next to the timer.
- Search field (pill, "Rechercher un cours", hint "Ctrl K"; Ctrl+K focuses it from anywhere on the timer).
- "Récents": the 3 most recently studied visible courses as chips with shortcut Alt+1…3.
- Every visible course grouped by UE: colour dot, name, today's time, exam badge "J‑N" when an exam is
  within 30 days.
- Phone: the course title at the top is a pill button that opens the same content as a bottom sheet;
  the recents are also shown as chips under the top bar.

## Shrinking (desktop window, and any screen size)

Never overlap the controls. Width, by window width on desktop: course panel visible ≥ 1000; rail visible
≥ 720; under 720 the rail is replaced by a menu button that opens it as a drawer. Phone layout (< 600 on
Android) keeps its bottom navigation. Height, by the height available to the timer area, in this order:
cards hidden < 800; note and planets hidden < 660; then the disc scales down continuously (min 160);
< 440 only the disc remains, and tapping it pauses / resumes.
On a phone (window width < 600) the height thresholds are lower and the card row is shorter (cards
100 + 12 gap): cards hidden < 560; note and planets hidden < 520; < 440 only the disc remains.

## Statistics

Kept as is (same sections, same order), only recoloured: summary numbers in Bricolage, heatmap cells as
round dots in one hue (`#8DB0F5` ramp), line chart as one 2 px line with a faint fill, course rows with
their colour dot and a thin bar.

## Other screens

Planning, Courses, Settings and dialogs take the new theme (colours, fonts, radii) with no layout change.
Settings gains "Objectif de la semaine" (hours) and "Minimum par jour pour la série" (minutes), loses the
palette picker.
