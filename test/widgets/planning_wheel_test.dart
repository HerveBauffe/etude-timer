import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'planning_helpers.dart';

void main() {
  Future<void> scroll(WidgetTester t, Offset delta) async {
    final p = TestPointer(1, PointerDeviceKind.mouse);
    final center = t.getCenter(find.byType(Scaffold));
    await t.sendEventToBinding(p.hover(center));
    await t.sendEventToBinding(p.scroll(delta));
    await t.pump();
  }

  /// Un cran de défilement horizontal (vers la droite si `down`, c.-à-d. vers l'avant) au centre.
  Future<void> wheel(WidgetTester t, {bool down = true}) => scroll(t, Offset(down ? 100 : -100, 0));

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

  testWidgets('molette verticale : ne change pas de semaine', (t) async {
    await pumpPlanning(t, Device.create(FakeClock(planningToday)));
    await scroll(t, const Offset(0, 100));
    expect(find.text('7 déc. – 10 janv.'), findsOneWidget);
  });

  testWidgets('calendrier plus haut que la fenêtre : le défilement horizontal change quand même de semaine', (t) async {
    await pumpPlanning(t, Device.create(FakeClock(planningToday)), size: const Size(1280, 500));
    await wheel(t);
    expect(find.text('14 déc. – 17 janv.'), findsOneWidget);
  });
}
