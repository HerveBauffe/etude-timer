# Galet polish (cream disc, visible cards, bar chart) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Three follow-ups to the Galet redesign: a softer cream timer disc, motivation cards that show at the default desktop window size, and a "minutes per day" chart without jagged lines.

**Architecture:** The disc change is two colour constants in `GaletColors` (`lib/ui/theme.dart`). The card fix changes one rule in the pure `timerLayoutFor` (`lib/ui/layout.dart`): on desktop, the disc now shrinks to make room for the cards, and the cards are hidden only when the disc would go below 280 dp. The chart becomes a hand-drawn bar chart (`CustomPaint`). The 365-day range is grouped into weekly bars by a pure function in `lib/core/stats.dart`.

**Tech Stack:** Flutter / Dart, `flutter_test`, `CustomPaint`.

**Spec:** the user's request of 2026-12-01 (no separate spec): *"the main circle [should be] a softer color than pure white, maybe cream"*, *"the three cards at the bottom of the main screen … are always hidden"*, *"in stats the time per day's lines are stepping … replace the line graph by something else or keep it but with better lines"*. The base design is in `docs/superpowers/specs/2026-12-01-galet-ui-design.md`.

**Root causes (verified):**
- Disc: `GaletColors.dark.disc = 0xFFF1EFF5` (near white) and `GaletColors.light.disc = 0xFFFFFFFF`.
- Cards: `timerLayoutFor` shows them only when the area is at least 800 dp tall. The default window is 1120×760 (`lib/platform/window_service.dart:20`), so the area is about 736 dp and the cards never show.
- Chart: `MinutesLineChart` draws one line point per day. At 365 days that is about 2 px per point on an 800 px chart, which renders as a stepped zig-zag.

## Global Constraints

- No hex colours outside `lib/ui/theme.dart`. Use `GaletColors` and `courseColor(...)`.
- Code comments and UI strings are in French.
- Charts stay hand-written with `CustomPaint`. No chart package.
- Breaks never count. The chart only shows work sessions (the existing `sessions` input already guarantees this).
- `lib/core/` stays pure Dart. No Flutter imports.
- `flutter analyze` must stay clean, and `flutter test` must stay green.

## Review Focus

1. **Default window 1120×760 (area about 736 dp, with a note):** the cards must be visible, and the disc must not overlap the controls or the cards. Pinned by the `timerLayoutFor(Size(904, 736))` test and the widget test at 1120×760 in Task 2.
2. **Cards never visible without the note and planets:** the shrink order (cards first, then note and planets) still holds, even when there is no note. Pinned by the `hasNote: false` test in Task 2.
3. **Range with no study at all (all zeros):** the bar chart paints without dividing by zero and shows an empty baseline. Pinned in Task 3.
4. **365-day range starting mid-week:** the first and last weeks are partial, so the average is taken over the days in range, not over 7. Pinned by the `weeklyAverages` test in Task 3.
5. **Hover or tap on a bar after switching the range from 30 to 365 days:** a stale `_hoverIndex` must not index past the shorter weekly list. Pinned by the widget test in Task 3.

---

### Task 1: Cream timer disc

**Files:**
- Modify: `lib/ui/theme.dart:56` (dark `disc`), `lib/ui/theme.dart:75` (light `disc`)
- Test: `test/theme_test.dart`

**Interfaces:**
- Consumes: nothing new.
- Produces: `GaletColors.dark.disc == Color(0xFFE8E1D3)` and `GaletColors.light.disc == Color(0xFFF6F0E4)`. These are warm creams. `discInk` and `discLabel` do not change.

- [ ] **Step 1: Write the failing test** in `test/theme_test.dart`

```dart
// Disque crème : moins lumineux que le blanc, teinte chaude, texte toujours lisible.
test('disque crème, lisible', () {
  double ratio(Color a, Color b) {
    final l1 = a.computeLuminance(), l2 = b.computeLuminance();
    return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
  }
  for (final g in [GaletColors.dark, GaletColors.light]) {
    expect(g.disc, isNot(const Color(0xFFFFFFFF)));
    expect(g.disc.r, greaterThan(g.disc.b)); // chaud
    expect(ratio(g.disc, g.discInk), greaterThanOrEqualTo(7));
    expect(ratio(g.disc, g.discLabel), greaterThanOrEqualTo(4.5));
  }
  expect(GaletColors.dark.disc.computeLuminance(), lessThan(0.8));
});
```

(Add `import 'dart:math' as math;`.)

- [ ] **Step 2: Run** `flutter test test/theme_test.dart --name "crème"`. Expected: FAIL (the `r > b` check fails for `0xFFF1EFF5`).

- [ ] **Step 3: Change the two `disc` constants** to the values in Interfaces.

- [ ] **Step 4: Run** `flutter test test/theme_test.dart test/widgets/timer_disc_test.dart`. Expected: PASS.

- [ ] **Step 5: Look at it.** Run `flutter run -d linux` and check the disc in both the dark and light themes. If it reads too yellow or too grey, adjust it within the test's bounds, then tell the user which values you used.

- [ ] **Step 6: Commit** with `git commit -m "feat(ui): cream timer disc instead of white"`

---

### Task 2: Cards shown first, then the disc shrinks

**Files:**
- Modify: `lib/ui/layout.dart` (`timerLayoutFor`, its doc comment, and a new constant)
- Modify: `CLAUDE.md` (shrink-rules sentence in the `lib/ui/` paragraph), `README.md:25` (shrink order)
- Test: `test/layout_test.dart`, `test/widgets/timer_screen_test.dart`

**Interfaces:**
- Produces: `const double kDiscMinWithCards = 280;` in `layout.dart`. The signature of `timerLayoutFor` does not change.

**New rule (desktop only, `compact == false`):**
`cards = note && (h − headerFor(note && hasNote) − kControlsHeight − kCardsHeight) ≥ kDiscMinWithCards`

`note`, `planets` and `chrome` keep their thresholds (660 and 440). Phone rules (`compact: true`) do not change. Shrink order as the height drops: the disc scales from 420 down to 280 while the cards stay. Then the cards hide and the disc grows back. Then the note and planets hide (below 660 dp). Then the disc scales down. Then only the disc remains (below 440 dp).

- [ ] **Step 1: Update and add tests in `test/layout_test.dart`**
  - Replace `'sans cartes sous 800 dp de hauteur'` with `'fenêtre par défaut (zone 904×736) : cartes affichées, disque réduit'`: `cards` and `note` are true, and `discSize == 736 - kHeaderTall - kControlsHeight - kCardsHeight` (344).
  - `'cartes masquées quand le disque passerait sous 280'`: with `Size(904, 671)` and `hasNote: true`, `cards` is false and `note` is true. With `Size(904, 672)`, `cards` is true and `discSize == 280`.
  - `'sans note, cartes jamais affichées sans les planètes'`: with `Size(904, 640)` and `hasNote: false`, `cards` and `planets` are both false. (Without the `note &&` clause, the disc arithmetic alone would allow the cards here.)
  - In `'minuteur desktop : …'`, replace the 799/800 expectations with 671/672 and rename the test `'minuteur desktop : cartes 672 (avec note), note 660, chrome 440'`.
  - Keep `'grande zone : tout est affiché, disque au maximum'` at 904×860, which still gives a 420 dp disc.
- [ ] **Step 2: Run** `flutter test test/layout_test.dart`. Expected: the new and changed tests fail.
- [ ] **Step 3: Implement the rule** in `timerLayoutFor`. Update its doc comment to describe the new order in French.
- [ ] **Step 4: Run** `flutter test test/layout_test.dart`. Expected: PASS.
- [ ] **Step 5: Add a widget test** in `test/widgets/timer_screen_test.dart`: `'fenêtre par défaut 1120×760 : cartes visibles, rien ne déborde'`. Use `_pump(t, const Size(1120, 760))` and expect one `MotivationCards`, `t.takeException()` null, and the bottom of the disc's rect at or above the top of the `MotivationCards` rect (`t.getRect`). Run `flutter test test/widgets/timer_screen_test.dart`. Expected: PASS, and the phone test still passes.
- [ ] **Step 6: Update the docs.** In `CLAUDE.md`, describe the order as "disc scales down to 280 → cards → note and planets → disc scales → disc only (phone thresholds unchanged)". In `README.md:25`, state the same order.
- [ ] **Step 7: Commit** with `git commit -m "fix(ui): keep the motivation cards at the default window size"`

---

### Task 3: Bar chart for minutes per day

**Files:**
- Modify: `lib/core/stats.dart` (add `weeklyAverages`)
- Create: `lib/ui/widgets/bar_chart.dart` (`MinutesBarChart`)
- Delete: `lib/ui/widgets/line_chart.dart`
- Modify: `lib/ui/screens/stats_screen.dart:74,191` (use the bar chart and group by week for 365 days)
- Test: `test/stats_test.dart`, `test/widgets/stats_screen_test.dart`

**Interfaces:**
- Produces, in `lib/core/stats.dart`: `List<DayPoint> weeklyAverages(List<DayPoint> days)`. It groups consecutive days into Monday-to-Sunday weeks. Each output `DayPoint` has `date` = the key of the first day of the week *within the range* and `minutes` = the rounded average over the days of that week that are present in the input.
- Produces, in `lib/ui/widgets/bar_chart.dart`: `MinutesBarChart({Key? key, required List<DayPoint> points, bool weekly = false, double height = 220})`. Its public behaviour matches `MinutesLineChart`: the same hint and hover text row, hover/tap/drag selection, and the same `pad`.

**Drawing decisions:**
- Each bar is snapped to whole pixels (`floorToDouble`/`ceilToDouble` on its left, right and top), drawn as an `RRect` with only the top corners rounded (radius `min(3, barWidth/2)`), in `g.chart`, with `isAntiAlias: true`.
- Gap between bars: `max(1, slot * 0.25)`.
- A zero day draws nothing; the baseline grid line is enough.
- The hovered bar is drawn at full `g.chart` colour, and the other bars at alpha 0.75 while hovering (alpha 1 otherwise). There is no vertical hover line.
- The y-axis keeps 4 steps, but `niceMax` is rounded up to a multiple of 60 above 120 minutes (otherwise 30), so the tick labels are whole numbers.
- The x labels keep the existing `~8 repères` logic.
- The hover text is `'3 nov. 2026 — 1 h 20'` for days. With `weekly: true` it is `'Semaine du 3 nov. 2026 — moy. 1 h 20 par jour'`.
- On `didUpdateWidget`, reset `_hoverIndex` to null when `points.length` changes.

**Screen:** the 30 j and 90 j ranges pass `dailySeries` unchanged. The 365 j range passes `weeklyAverages(dailySeries(...))` with `weekly: true`. The section title stays `'Minutes étudiées par jour'`. A weekly average per day keeps the same unit, which is why it is used instead of a weekly total.

- [ ] **Step 1: Write failing tests** for `weeklyAverages` in `test/stats_test.dart`.
  - `'weeklyAverages : semaines du lundi, semaines partielles moyennées sur leurs jours'`: the input runs from Wednesday 2026-11-04 to Friday 2026-11-13, with minutes `[10, 20, 30, 40, 50, 60, 0, 0, 0, 10]`. Expect exactly 2 points: `date '2026-11-04', minutes 30` (Wed–Sun, 150 / 5) and `date '2026-11-09', minutes 14` (Mon–Fri, 70 / 5). Each partial week must be divided by its own number of days, not by 7.
  - `'weeklyAverages : liste vide → vide'`.
- [ ] **Step 2: Run** `flutter test test/stats_test.dart --name weeklyAverages`. Expected: FAIL, because the function is not defined.
- [ ] **Step 3: Implement `weeklyAverages`.** Use `parseDateKey` and `DateTime.weekday == DateTime.monday` to start a new bucket.
- [ ] **Step 4: Run** `flutter test test/stats_test.dart`. Expected: PASS.
- [ ] **Step 5: Write failing widget tests** in `test/widgets/stats_screen_test.dart`, at the same 1280×1060 setup.
  - `'graphique en barres, aucun graphique en ligne'`: expect one `MinutesBarChart`.
  - `'365 j : barres hebdomadaires, survol sans débordement'`: tap the `'365 j'` segment and pump. `MinutesBarChart.weekly` is true and `points.length` is 52 or 53. Send a hover at the centre of the chart with `t.createGesture(kind: PointerDeviceKind.mouse)` and expect `find.textContaining('Semaine du')`. Then tap `'30 j'` and expect `t.takeException()` to be null.
  - `'aucune session : barres vides sans erreur'`: build the screen with no sessions and expect `takeException()` null.
- [ ] **Step 6: Run them.** Expected: FAIL, because `MinutesBarChart` does not exist.
- [ ] **Step 7: Create `bar_chart.dart`** following the drawing decisions. Delete `line_chart.dart` and wire the stats screen.
- [ ] **Step 8: Run** `flutter analyze && flutter test`. Expected: no issues and all tests pass.
- [ ] **Step 9: Look at it.** Run `flutter run -d linux`, open the Stats screen, and check the 30, 90 and 365 j ranges in both themes. The bars should have crisp edges and no stepping.
- [ ] **Step 10: Commit** with `git commit -m "feat(ui): minutes-per-day bar chart, weekly bars over 365 days"`

---

## After execution

Update the memory `galet-ui-redesign.md`. Its shrink order now reads: disc scales down to 280, then the cards hide, then the note and planets, and so on. Also record that the disc is cream and that the chart uses bars. Do this because the old "hide the cards first" rule is what caused the cards to disappear.
