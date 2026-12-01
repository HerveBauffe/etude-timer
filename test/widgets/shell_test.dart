import 'package:etude_timer/core/quadri.dart';
import 'package:etude_timer/ui/app.dart';
import 'package:etude_timer/ui/controller.dart';
import 'package:etude_timer/ui/layout.dart';
import 'package:etude_timer/ui/widgets/course_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

Future<AppController> _pump(WidgetTester t, double width, {bool? mobile}) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  debugMobileOverride = mobile ?? false;
  addTearDown(() => debugMobileOverride = null);
  final d = Device.create(FakeClock());
  final ue = d.store.addUE('Chimie');
  final course = d.store.addCourse('Chimie organique', ue.id);
  final st = DateTime.now().subtract(const Duration(hours: 2));
  d.store.addSession(courseId: course.id, start: st, end: st.add(const Duration(minutes: 30)), mode: 'pomodoro');
  final c = buildTestController(d);
  addTearDown(c.dispose);
  await t.pumpWidget(EtudeTimerApp(controller: c));
  await t.pump();
  return c;
}

void main() {
  testWidgets('1280 : rail et panneau des cours', (t) async {
    await _pump(t, 1280);
    expect(find.text('Réglages'), findsOneWidget); // rail
    expect(find.byType(CoursePickerPanel), findsOneWidget);
    expect(find.byTooltip('Menu'), findsNothing);
  });

  testWidgets('900 : rail sans panneau', (t) async {
    await _pump(t, 900);
    expect(find.text('Réglages'), findsOneWidget);
    expect(find.byType(CoursePickerPanel), findsNothing);
    expect(find.byTooltip('Menu'), findsNothing);
  });

  testWidgets('700 desktop : bouton menu et tiroir', (t) async {
    await _pump(t, 700);
    expect(find.text('Réglages'), findsNothing);
    expect(find.byType(CoursePickerPanel), findsNothing);
    expect(find.text('Statistiques'), findsNothing);
    await t.tap(find.byTooltip('Menu'));
    await t.pumpAndSettle();
    expect(find.text('Statistiques'), findsOneWidget);
    expect(find.text('Q1+Q2'), findsOneWidget);
    await t.tap(find.text('Statistiques'));
    await t.pumpAndSettle();
    expect(find.text('Q1+Q2'), findsNothing); // tiroir refermé
  });

  testWidgets('400 mobile : barre du bas, pastille du cours, puce Q', (t) async {
    final c = await _pump(t, 400, mobile: true);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(CoursePickerPanel), findsNothing);
    expect(find.text('Choisir un cours'), findsOneWidget);
    // Puce de cours récent : sélectionne le cours.
    await t.tap(find.text('Chimie organique'));
    await t.pump();
    expect(c.selectedCourseId, isNotNull);
    // La puce Q fait défiler les filtres.
    final before = c.quadri;
    await t.tap(find.text(before.label));
    await t.pump();
    expect(c.quadri, isNot(before));
    expect(QuadriFilter.values, contains(c.quadri));
    // Pastille : ouvre la feuille.
    await t.tap(find.byIcon(Icons.expand_more));
    await t.pumpAndSettle();
    expect(find.byType(CoursePickerBody), findsOneWidget);
  });
}
