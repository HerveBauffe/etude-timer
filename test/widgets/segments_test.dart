import 'package:etude_timer/ui/theme.dart';
import 'package:etude_timer/ui/widgets/segments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget host(ValueChanged<int>? onChanged, {double width = 400}) => MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Center(
          child: SizedBox(
            width: width,
            child: Segments<int>(
              items: const [(1, 'Semaine'), (2, 'Mois')],
              selected: 1,
              onChanged: onChanged,
              expand: true,
            ),
          ),
        ),
      );

  testWidgets('un appui choisit ; le segment déjà choisi ne rappelle pas', (t) async {
    final got = <int>[];
    await t.pumpWidget(host(got.add));
    await t.tap(find.text('Semaine'), warnIfMissed: false);
    expect(got, isEmpty);
    await t.tap(find.text('Mois'));
    expect(got, [2]);
  });

  testWidgets('désactivé : aucun effet, annoncé comme tel', (t) async {
    final h = t.ensureSemantics();
    await t.pumpWidget(host(null));
    await t.tap(find.text('Mois'), warnIfMissed: false);
    expect(t.takeException(), isNull);
    final node = t.getSemantics(find.text('Mois'));
    expect(node, isSemantics(isEnabled: false, isSelected: false, isButton: true));
    h.dispose();
  });

  testWidgets('largeur très réduite : pas de débordement', (t) async {
    await t.pumpWidget(host((_) {}, width: 110));
    expect(t.takeException(), isNull);
  });

  testWidgets('changement : fond, arrondis et texte avancent ensemble, sans encre', (t) async {
    var selected = 1;
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Center(
        child: StatefulBuilder(
          builder: (context, set) => Segments<int>(
            items: const [(1, 'Semaine'), (2, 'Mois')],
            selected: selected,
            onChanged: (v) => set(() => selected = v),
          ),
        ),
      ),
    ));
    (Color, double, Color) look() {
      final box = t.widget<DecoratedBox>(
          find.ancestor(of: find.text('Mois'), matching: find.byType(DecoratedBox)).first);
      final d = box.decoration as BoxDecoration;
      final text = t.widget<RichText>(find.descendant(of: find.text('Mois'), matching: find.byType(RichText)));
      return (d.color!, (d.borderRadius! as BorderRadius).topLeft.x, text.text.style!.color!);
    }

    const g = GaletColors.dark;
    final before = look();
    expect(before, (g.track, 10.0, g.ink));
    await t.tap(find.text('Mois'));
    await t.pump();
    expect(look(), before); // rien ne saute à la première image
    await t.pump(const Duration(milliseconds: 60));
    final mid = look();
    expect(mid.$1, isNot(anyOf(g.track, g.accent)));
    expect(mid.$2, inExclusiveRange(10, 22));
    expect(mid.$3, isNot(anyOf(g.ink, g.onAccent)));
    await t.pump(const Duration(milliseconds: 200));
    expect(look(), (g.accent, 22.0, g.onAccent));
    expect(t.binding.hasScheduledFrame, isFalse); // plus rien ne bouge ensuite
  });
}
