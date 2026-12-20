import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/quadri.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'planning_helpers.dart';

/// Données de décembre : Signaux (révision « Slides 1-5 » le 19, 3 h 10 étudiées), Maths étudiées
/// le 17 sans révision, un cours du Q2 étudié le 17.
({Device d, Course sig, Course maths, Course q2}) _data() {
  final d = Device.create(FakeClock(planningToday));
  final ue = d.store.addUE('Électricité');
  final sig = d.store.addCourse('Signaux', ue.id);
  final maths = d.store.addCourse('Maths', ue.id);
  final q2 = d.store.addCourse('Électronique', ue.id, quadri: 2);
  d.store.addPlan(kind: PlanKind.revision, title: 'Slides 1-5', courseId: sig.id, date: '2026-12-19', estimatedMinutes: 360);
  d.store.addSession(courseId: sig.id, start: DateTime(2026, 12, 19, 9), end: DateTime(2026, 12, 19, 12, 10));
  d.store.addSession(courseId: maths.id, start: DateTime(2026, 12, 17, 9), end: DateTime(2026, 12, 17, 10));
  d.store.addSession(courseId: q2.id, start: DateTime(2026, 12, 17, 14), end: DateTime(2026, 12, 17, 15, 30));
  return (d: d, sig: sig, maths: maths, q2: q2);
}

/// Case du jour [day] de décembre dans la vue mois (bureau).
Finder _cell(int day) => find.byKey(ValueKey('month-cell-2026-12-${day.toString().padLeft(2, '0')}'));

void main() {
  testWidgets('révision passée remplie et total du jour', (t) async {
    final x = _data();
    final c = await pumpPlanning(t, x.d);
    c.setQuadri(QuadriFilter.q1);
    await t.pump();
    expect(find.descendant(of: _cell(19), matching: find.text('Slides 1-5')), findsOneWidget);
    expect(find.descendant(of: _cell(19), matching: find.text('3 h 10 / 6 h')), findsOneWidget);
    expect(find.descendant(of: _cell(19), matching: find.text('3 h 10')), findsOneWidget);
  });

  testWidgets('cours étudié sans révision : une ligne', (t) async {
    final x = _data();
    final c = await pumpPlanning(t, x.d);
    c.setQuadri(QuadriFilter.q1);
    await t.pump();
    expect(find.descendant(of: _cell(17), matching: find.text('Maths')), findsOneWidget);
    expect(find.descendant(of: _cell(17), matching: find.text('1 h')), findsWidgets);
  });

  testWidgets('jour futur inchangé', (t) async {
    final x = _data();
    x.d.store.addPlan(kind: PlanKind.revision, title: 'TP 1', courseId: x.sig.id, date: '2026-12-22', estimatedMinutes: 60);
    await pumpPlanning(t, x.d);
    expect(find.descendant(of: _cell(22), matching: find.text('TP 1 · 1 h')), findsOneWidget);
  });

  testWidgets('limite de 3 éléments, lignes comprises', (t) async {
    final x = _data();
    final s = x.d.store;
    s.addPlan(kind: PlanKind.revision, title: 'A', courseId: x.sig.id, date: '2026-12-18');
    s.addPlan(kind: PlanKind.revision, title: 'B', courseId: x.sig.id, date: '2026-12-18');
    final ue = s.data.ues.first;
    final other = s.addCourse('Chimie', ue.id);
    s.addSession(courseId: x.maths.id, start: DateTime(2026, 12, 18, 9), end: DateTime(2026, 12, 18, 9, 30));
    s.addSession(courseId: other.id, start: DateTime(2026, 12, 18, 10), end: DateTime(2026, 12, 18, 10, 20));
    await pumpPlanning(t, x.d);
    expect(find.descendant(of: _cell(18), matching: find.text('+1 autre')), findsOneWidget);
  });

  testWidgets('filtre de quadri : un cours masqué ne compte pas', (t) async {
    final x = _data();
    final c = await pumpPlanning(t, x.d);
    c.setQuadri(QuadriFilter.q1);
    await t.pump();
    expect(find.descendant(of: _cell(17), matching: find.text('Électronique')), findsNothing);
    // Total du 17 : seulement Maths (1 h), pas 2 h 30.
    expect(find.descendant(of: _cell(17), matching: find.text('2 h 30')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('aucun débordement à 1280 × 920 avec des cases chargées', (t) async {
    final x = _data();
    await pumpPlanning(t, x.d);
    expect(t.takeException(), isNull);
  });

  testWidgets('vue semaine : remplissage, cours non prévu et total', (t) async {
    final x = _data();
    final c = await pumpPlanning(t, x.d);
    c.setQuadri(QuadriFilter.q1);
    await t.pump();
    await t.tap(find.text('Semaine'));
    await t.pumpAndSettle();
    expect(find.textContaining('3 h 10 / 6 h'), findsOneWidget);
    expect(find.text('Maths'), findsOneWidget);
    expect(find.text('Total : 3 h 10'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('téléphone : la liste du jour choisi montre le temps étudié', (t) async {
    final x = _data();
    final c = await pumpPlanning(t, x.d, size: const Size(400, 800));
    c.setQuadri(QuadriFilter.q1);
    await t.pump();
    await t.tap(find.text('19').first);
    await t.pumpAndSettle();
    expect(find.textContaining('3 h 10 / 6 h'), findsOneWidget);
    await t.tap(find.text('17').first);
    await t.pumpAndSettle();
    expect(find.text('Maths'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
