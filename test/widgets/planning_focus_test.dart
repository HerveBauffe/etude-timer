import 'package:etude_timer/core/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'planning_helpers.dart';

void main() {
  Device setup() {
    final d = Device.create(FakeClock(planningToday));
    final ue = d.store.addUE('UE');
    final a = d.store.addCourse('Cours A', ue.id);
    final b = d.store.addCourse('Cours B', ue.id);
    d.store.addPlan(kind: PlanKind.exam, title: 'Exam A', courseId: a.id, date: '2027-01-08');
    d.store.addPlan(kind: PlanKind.revision, title: 'Rév A', courseId: a.id, date: '2026-12-22');
    d.store.addPlan(kind: PlanKind.revision, title: 'Rév B', courseId: b.id, date: '2026-12-19');
    return d;
  }

  /// Opacité appliquée à l'élément du planning qui porte ce texte (l'`Opacity` la plus proche).
  double opacityOf(WidgetTester t, String label) {
    final f = find.ancestor(of: find.text(label).first, matching: find.byType(Opacity)).first;
    return t.widget<Opacity>(f).opacity;
  }

  testWidgets('toucher un examen estompe les autres cours', (t) async {
    await pumpPlanning(t, setup());
    await t.tap(find.text('Exam A').first);
    await t.pump();
    expect(opacityOf(t, 'Rév B'), lessThan(1));
    expect(opacityOf(t, 'Rév A'), 1);
    expect(opacityOf(t, 'Exam A'), 1);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets("retoucher l'examen désactive", (t) async {
    await pumpPlanning(t, setup());
    await t.tap(find.text('Exam A').first);
    await t.pump();
    await t.tap(find.text('Exam A').first);
    await t.pump();
    expect(opacityOf(t, 'Rév B'), 1);
  });

  testWidgets('toucher une case vide désactive sans créer', (t) async {
    await pumpPlanning(t, setup());
    await t.tap(find.text('Exam A').first);
    await t.pump();
    await t.tap(find.text('25'));
    await t.pump();
    expect(opacityOf(t, 'Rév B'), 1);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets("appui long sur un examen ouvre l'édition", (t) async {
    await pumpPlanning(t, setup());
    await t.longPress(find.text('Exam A').first);
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
  });

  testWidgets('passer en vue Semaine garde la mise en évidence', (t) async {
    await pumpPlanning(t, setup());
    await t.tap(find.text('Exam A').first);
    await t.pump();
    await t.tap(find.text('Semaine'));
    await t.pump();
    expect(t.takeException(), isNull);
    expect(opacityOf(t, 'Rév B'), lessThan(1));
  });

  testWidgets('téléphone : toucher un jour vide de la grille désactive', (t) async {
    final d = setup();
    // l'examen recréé le jour choisi (aujourd'hui) pour le toucher dans la liste du jour
    final exam = d.store.data.plans.firstWhere((p) => p.isExam);
    d.store.deletePlan(exam.id);
    d.store.addPlan(kind: PlanKind.exam, title: 'Exam A', courseId: exam.courseId, date: '2026-12-20');
    await pumpPlanning(t, d, size: const Size(400, 800));
    await t.tap(find.text('Exam A').first);
    await t.pump();
    final dimmed = find.byWidgetPredicate((w) => w is Opacity && w.opacity < 1);
    expect(dimmed, findsWidgets);
    await t.tap(find.text('25'));
    await t.pump();
    expect(dimmed, findsNothing);
  });

  testWidgets("téléphone : un jour d'un autre cours désactive, un jour du même cours garde", (t) async {
    final d = setup();
    final exam = d.store.data.plans.firstWhere((p) => p.isExam);
    d.store.deletePlan(exam.id);
    d.store.addPlan(kind: PlanKind.exam, title: 'Exam A', courseId: exam.courseId, date: '2026-12-20');
    await pumpPlanning(t, d, size: const Size(400, 800));
    final dimmed = find.byWidgetPredicate((w) => w is Opacity && w.opacity < 1);
    await t.tap(find.text('Exam A').first);
    await t.pump();
    await t.tap(find.text('22')); // Rév A : même cours
    await t.pump();
    expect(dimmed, findsWidgets);
    await t.tap(find.text('19')); // Rév B : autre cours
    await t.pump();
    expect(dimmed, findsNothing);
  });
}
