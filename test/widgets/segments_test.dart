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
}
