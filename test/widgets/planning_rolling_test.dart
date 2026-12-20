import 'package:etude_timer/core/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'planning_helpers.dart';

void main() {
  Device setup() {
    final d = Device.create(FakeClock(planningToday));
    final ue = d.store.addUE('UE');
    final course = d.store.addCourse('Thermo', ue.id);
    d.store.addPlan(kind: PlanKind.revision, title: 'Rév janvier', courseId: course.id, date: '2027-01-08');
    d.store.addPlan(kind: PlanKind.revision, title: 'Rév début déc', courseId: course.id, date: '2026-12-01');
    return d;
  }

  testWidgets('vue mois par défaut : fenêtre glissante', (t) async {
    await pumpPlanning(t, setup());
    expect(find.text('7 déc. – 10 janv.'), findsOneWidget);
    expect(find.textContaining('Rév janvier'), findsWidgets);
    expect(find.textContaining('Rév début déc'), findsNothing);
  });

  testWidgets('› ouvre janvier puis février', (t) async {
    await pumpPlanning(t, setup());
    await t.tap(find.byTooltip('Mois suivant'));
    await t.pump();
    expect(find.text('Janvier 2027'), findsOneWidget);
    await t.tap(find.byTooltip('Mois suivant'));
    await t.pump();
    expect(find.text('Février 2027'), findsOneWidget);
  });

  testWidgets('‹ ouvre décembre puis novembre', (t) async {
    await pumpPlanning(t, setup());
    await t.tap(find.byTooltip('Mois précédent'));
    await t.pump();
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.textContaining('Rév début déc'), findsWidgets);
    await t.tap(find.byTooltip('Mois précédent'));
    await t.pump();
    expect(find.text('Novembre 2026'), findsOneWidget);
  });

  testWidgets("Aujourd'hui revient à la vue glissante", (t) async {
    await pumpPlanning(t, setup());
    await t.tap(find.byTooltip('Mois suivant'));
    await t.pump();
    await t.tap(find.text("Aujourd'hui"));
    await t.pump();
    expect(find.text('7 déc. – 10 janv.'), findsOneWidget);
  });

  testWidgets("téléphone : même fenêtre, jour choisi = aujourd'hui", (t) async {
    await pumpPlanning(t, setup(), size: const Size(400, 800));
    expect(find.text('7 déc. – 10 janv.'), findsOneWidget);
    expect(find.text('dim. 20 déc.'), findsOneWidget);
    await t.tap(find.byTooltip('Mois suivant'));
    await t.pump();
    expect(find.text('Janvier 2027'), findsOneWidget);
    await t.tap(find.byTooltip("Aujourd'hui"));
    await t.pump();
    expect(find.text('7 déc. – 10 janv.'), findsOneWidget);
  });
}
