import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'planning_helpers.dart';

void main() {
  /// Un cran de molette (vers le bas si `down`) au centre de l'écran.
  Future<void> wheel(WidgetTester t, {bool down = true}) async {
    final p = TestPointer(1, PointerDeviceKind.mouse);
    final center = t.getCenter(find.byType(Scaffold));
    await t.sendEventToBinding(p.hover(center));
    await t.sendEventToBinding(p.scroll(Offset(0, down ? 100 : -100)));
    await t.pump();
  }

  testWidgets("molette : la fenêtre glissante avance et recule d'une semaine", (t) async {
    await pumpPlanning(t, Device.create(FakeClock(planningToday)));
    await wheel(t);
    expect(find.text('14 déc. – 17 janv.'), findsOneWidget);
    await wheel(t, down: false);
    await wheel(t, down: false);
    expect(find.text('30 nov. – 3 janv.'), findsOneWidget);
    await t.tap(find.text("Aujourd'hui"));
    await t.pump();
    expect(find.text('7 déc. – 10 janv.'), findsOneWidget);
  });

  testWidgets("molette sur un mois complet : fenêtre de 5 semaines à partir de ce mois", (t) async {
    await pumpPlanning(t, Device.create(FakeClock(planningToday)));
    await t.tap(find.byTooltip('Mois suivant'));
    await t.pump();
    expect(find.text('Janvier 2027'), findsOneWidget);
    await wheel(t);
    expect(find.text('4 janv. – 7 févr.'), findsOneWidget);
  });

  testWidgets("molette en vue Semaine : semaine suivante", (t) async {
    await pumpPlanning(t, Device.create(FakeClock(planningToday)));
    await t.tap(find.text('Semaine'));
    await t.pump();
    await wheel(t);
    expect(find.text('21 – 27 déc. 2026'), findsOneWidget);
  });

  testWidgets('calendrier plus haut que la fenêtre : la molette fait défiler la page', (t) async {
    await pumpPlanning(t, Device.create(FakeClock(planningToday)), size: const Size(1280, 500));
    await wheel(t);
    expect(find.text('7 déc. – 10 janv.'), findsOneWidget);
  });
}
