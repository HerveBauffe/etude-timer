import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/ui/controller.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import 'planning_helpers.dart';

void main() {
  late String revId;
  late String examId;

  Device setup({String revDate = '2026-12-21'}) {
    final d = Device.create(FakeClock(planningToday));
    final ue = d.store.addUE('UE');
    final course = d.store.addCourse('Thermo', ue.id);
    revId = d.store.addPlan(kind: PlanKind.revision, title: 'Rév', courseId: course.id, date: revDate).id;
    examId = d.store.addPlan(kind: PlanKind.exam, title: 'Exam', courseId: course.id, date: '2026-12-22').id;
    return d;
  }

  String dateOf(Device d, String id) => d.store.data.plans.firstWhere((p) => p.id == id).date;

  /// Glisse de `from` vers le centre de `to`, en plusieurs pas (après un appui long si demandé).
  Future<void> dragTo(WidgetTester t, Finder from, Finder to, {bool longPress = false}) async {
    final start = t.getCenter(from);
    final target = t.getCenter(to);
    final g = await t.startGesture(start);
    if (longPress) await t.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    for (var i = 1; i <= 5; i++) {
      await g.moveTo(Offset.lerp(start, target, i / 5)!);
      await t.pump();
    }
    await g.up();
    await t.pumpAndSettle();
  }

  group('bureau', () {
    final desktop = TargetPlatformVariant.only(TargetPlatform.linux);

    testWidgets('glisser une révision sur un autre jour la déplace', (t) async {
      final d = setup();
      await pumpPlanning(t, d);
      await dragTo(t, find.text('Rév'), find.text('23'));
      expect(dateOf(d, revId), '2026-12-23');
    }, variant: desktop);

    testWidgets('un clic qui bouge un peu ouvre quand même le minuteur', (t) async {
      final d = setup();
      final c = await pumpPlanning(t, d);
      final g = await t.startGesture(t.getCenter(find.text('Rév')), kind: PointerDeviceKind.mouse);
      await g.moveBy(const Offset(3, 1));
      await t.pump();
      await g.up();
      await t.pumpAndSettle();
      expect(c.view, AppView.timer);
      expect(dateOf(d, revId), '2026-12-21');
    }, variant: desktop);

    testWidgets("clic droit ouvre toujours l'édition", (t) async {
      await pumpPlanning(t, setup());
      await t.tap(find.text('Rév'), buttons: kSecondaryButton);
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
    }, variant: desktop);

    testWidgets('un examen ne se glisse pas', (t) async {
      final d = setup();
      await pumpPlanning(t, d);
      await dragTo(t, find.text('Exam'), find.text('23'));
      expect(dateOf(d, examId), '2026-12-22');
    }, variant: desktop);
  });

  group('téléphone', () {
    testWidgets('appui long puis dépôt sur un autre jour déplace', (t) async {
      final d = setup(revDate: '2026-12-20');
      await pumpPlanning(t, d, size: const Size(400, 800));
      await dragTo(t, find.text('Rév'), find.text('23'), longPress: true);
      expect(dateOf(d, revId), '2026-12-23');
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('vue semaine : la révision du jour se dépose sur un autre jour, un appui montre ce jour', (t) async {
      final d = setup(revDate: '2026-12-20');
      await pumpPlanning(t, d, size: const Size(400, 800));
      await t.tap(find.text('Semaine'));
      await t.pumpAndSettle();
      // Dimanche 20 décembre, choisi d'office : sa révision est dans la liste.
      expect(find.text('dim. 20 déc.'), findsOneWidget);
      await dragTo(t, find.text('Rév'), find.text('17'), longPress: true);
      expect(dateOf(d, revId), '2026-12-17');
      await t.tap(find.text('17'));
      await t.pumpAndSettle();
      expect(find.text('jeu. 17 déc.'), findsOneWidget);
      expect(find.text('Rév'), findsOneWidget);
      await t.tap(find.text('20'));
      await t.pumpAndSettle();
      expect(find.text('Rév'), findsNothing);
      await t.tap(find.text('17'));
      await t.pumpAndSettle();
      // Le jour choisi reste affiché en vue mois.
      await t.tap(find.text('Mois'));
      await t.pumpAndSettle();
      expect(find.text('jeu. 17 déc.'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets("appui long relâché sur place ouvre l'édition", (t) async {
      final d = setup(revDate: '2026-12-20');
      await pumpPlanning(t, d, size: const Size(400, 800));
      final g = await t.startGesture(t.getCenter(find.text('Rév')));
      await t.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      await g.up();
      await t.pumpAndSettle();
      expect(dateOf(d, revId), '2026-12-20');
      expect(find.byType(Dialog), findsOneWidget);
    });
  });
}
