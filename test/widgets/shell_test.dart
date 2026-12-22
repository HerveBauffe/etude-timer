import 'package:etude_timer/core/quadri.dart';
import 'package:etude_timer/ui/app.dart';
import 'package:etude_timer/ui/controller.dart';
import 'package:etude_timer/ui/layout.dart';
import 'package:etude_timer/ui/widgets/course_picker.dart';
import 'package:etude_timer/ui/widgets/motivation_cards.dart';
import 'package:etude_timer/ui/widgets/timer_ring.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

final _disposed = <AppController>{};

Future<AppController> _pump(WidgetTester t, double width, {bool? mobile, bool twoCourses = false}) async {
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
  if (twoCourses) {
    // Second cours récent (séance plus ancienne) : il a aussi sa puce dans la barre du haut.
    final other = d.store.addCourse('Chimie générale', ue.id);
    final st2 = st.subtract(const Duration(hours: 1));
    d.store.addSession(courseId: other.id, start: st2, end: st2.add(const Duration(minutes: 30)), mode: 'pomodoro');
  }
  final c = buildTestController(d);
  await t.pumpWidget(EtudeTimerApp(controller: c));
  await t.pump();
  addTearDown(() {
    if (!_disposed.contains(c)) c.dispose();
  });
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
    final c = await _pump(t, 700);
    expect(find.text('Réglages'), findsNothing);
    expect(find.byType(CoursePickerPanel), findsNothing);
    expect(find.text('Statistiques'), findsNothing);
    await t.tap(find.byTooltip('Menu'));
    await t.pumpAndSettle();
    expect(find.text('Statistiques'), findsOneWidget);
    expect(find.text('Q1+Q2'), findsOneWidget);
    await t.tap(find.text('Statistiques'));
    await t.pumpAndSettle();
    expect(c.view, AppView.stats);
    expect(find.text('Q1+Q2'), findsNothing); // tiroir refermé
  });

  testWidgets('400 mobile : barre du bas, titre du cours, puce Q', (t) async {
    final c = await _pump(t, 400, mobile: true);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(CoursePickerPanel), findsNothing);
    // Le titre ouvre le sélecteur ; les cours récents y sont, plus sur l'écran principal.
    expect(find.byType(RecentCourseChip), findsNothing);
    await t.tap(find.text('Choisir un cours'));
    await t.pumpAndSettle();
    expect(find.byType(CoursePickerBody), findsOneWidget);
    await t.tap(find.byType(RecentCourseChip));
    await t.pumpAndSettle();
    expect(c.selectedCourseId, c.store.data.courses.single.id);
    expect(find.byType(CoursePickerBody), findsNothing);
    expect(find.text('Chimie organique'), findsOneWidget);
    // La puce Q fait défiler les filtres.
    final before = c.quadri;
    await t.tap(find.text(before.label));
    await t.pump();
    expect(c.quadri, isNot(before));
    expect(QuadriFilter.values, contains(c.quadri));
  });

  testWidgets('400 mobile, vue Stats : titre, pas de sélecteur', (t) async {
    final c = await _pump(t, 400, mobile: true);
    c.setView(AppView.stats);
    await t.pump();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Statistiques'), findsWidgets);
    expect(find.byIcon(Icons.expand_more_rounded), findsNothing);
  });

  testWidgets('400 mobile : le titre n\'ouvre rien pendant une séance', (t) async {
    final c = await _pump(t, 400, mobile: true, twoCourses: true);
    final id = c.store.data.courses.firstWhere((x) => x.name == 'Chimie organique').id;
    c.selectCourse(id);
    c.startPomodoro();
    await t.pump();
    expect(c.busy, isTrue);
    expect(find.byIcon(Icons.expand_more_rounded), findsNothing);
    await t.tap(find.text('Chimie organique'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(find.byType(CoursePickerBody), findsNothing);
    expect(c.selectedCourseId, id);
    await t.pumpWidget(const SizedBox());
    _disposed.add(c);
    c.dispose();
  });

  for (final width in [400.0, 700.0]) {
    testWidgets('$width mobile, vue Planning : un seul titre', (t) async {
      final c = await _pump(t, width, mobile: true);
      c.setView(AppView.planning);
      await t.pump();
      final titles = t.widgetList<Text>(find.text('Planning')).where((w) => (w.style?.fontSize ?? 0) > 30);
      expect(titles, hasLength(1));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('700 mobile : rail, pas de barre du bas', (t) async {
    await _pump(t, 700, mobile: true);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Réglages'), findsOneWidget);
  });

  // Fenêtre par défaut (1120×760) sous GNOME : la barre d'en-tête GTK (~46 px) est prise dans la
  // taille, et le shell ajoute ses marges. Les cartes doivent rester visibles, avec une note.
  testWidgets('fenêtre par défaut moins la barre GTK : cartes visibles avec une note', (t) async {
    t.view.physicalSize = const Size(1120, 714);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    debugMobileOverride = false;
    addTearDown(() => debugMobileOverride = null);
    final d = Device.create(FakeClock());
    final ue = d.store.addUE('Chimie');
    final course = d.store.addCourse('Chimie organique', ue.id);
    final st = DateTime.now().subtract(const Duration(hours: 2));
    d.store.addSession(
        courseId: course.id, start: st, end: st.add(const Duration(minutes: 30)), mode: 'pomodoro');
    d.store.addNote(course.id, 'Chapitre 3');
    final c = buildTestController(d);
    addTearDown(c.dispose);
    c.selectCourse(course.id);
    await t.pumpWidget(EtudeTimerApp(controller: c));
    await t.pump();
    expect(find.text('Chapitre 3'), findsOneWidget);
    expect(find.byType(MotivationCards), findsOneWidget);
    expect(t.getRect(find.byType(TimerRing)).bottom, lessThanOrEqualTo(t.getRect(find.byType(MotivationCards)).top));
    expect(t.takeException(), isNull);
  });
}
