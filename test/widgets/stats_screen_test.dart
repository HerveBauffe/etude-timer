import 'package:etude_timer/core/util.dart';
import 'package:etude_timer/ui/controller.dart';
import 'package:etude_timer/ui/screens/stats_screen.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:etude_timer/ui/widgets/segments.dart';
import 'package:etude_timer/ui/widgets/bar_chart.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  testWidgets('statistiques : pastille de couleur du cours', (t) async {
    t.view.physicalSize = const Size(1280, 1060);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final d = Device.create(FakeClock());
    final ue = d.store.addUE('Chimie');
    final course = d.store.addCourse('Chimie organique', ue.id);
    final st = DateTime.now().subtract(const Duration(hours: 2));
    d.store.addSession(courseId: course.id, start: st, end: st.add(const Duration(minutes: 30)), mode: 'pomodoro');
    final c = buildTestController(d);
    addTearDown(c.dispose);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(body: StatsScreen(c: c)),
    ));
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.text('Chimie organique'), findsOneWidget);
    final dot = t.widget<Container>(find.byKey(ValueKey('dot-${course.id}')));
    expect((dot.decoration as BoxDecoration).color, courseColor(course.id));
  });

  Future<AppController> pumpStats(WidgetTester t, {bool withSession = true}) async {
    t.view.physicalSize = const Size(1280, 1060);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final d = Device.create(FakeClock());
    if (withSession) {
      final ue = d.store.addUE('Chimie');
      final course = d.store.addCourse('Chimie organique', ue.id);
      final st = DateTime.now().subtract(const Duration(hours: 2));
      d.store.addSession(courseId: course.id, start: st, end: st.add(const Duration(minutes: 30)), mode: 'pomodoro');
    }
    final c = buildTestController(d);
    addTearDown(c.dispose);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(body: StatsScreen(c: c)),
    ));
    await t.pump();
    return c;
  }

  testWidgets('graphique en barres, aucun graphique en ligne', (t) async {
    await pumpStats(t);
    expect(find.byType(MinutesBarChart), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('365 j : barres hebdomadaires, survol sans débordement', (t) async {
    await pumpStats(t);
    await t.ensureVisible(find.text('365 j'));
    await t.tap(find.text('365 j'));
    await t.pump();
    final chart = t.widget<MinutesBarChart>(find.byType(MinutesBarChart));
    expect(chart.weekly, isTrue);
    expect(chart.points.length, inInclusiveRange(52, 54));
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    // Près du bord droit : l'index survolé (≈ 52) dépasse la liste de 30 jours affichée ensuite.
    final paint = find.descendant(of: find.byType(MinutesBarChart), matching: find.byType(CustomPaint));
    await mouse.moveTo(t.getRect(paint).centerRight - const Offset(20, 0));
    await t.pump();
    expect(find.textContaining('Semaine du'), findsOneWidget);
    await t.tap(find.text('30 j'));
    await t.pump();
    expect(t.widget<MinutesBarChart>(find.byType(MinutesBarChart)).weekly, isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('aucune session : barres vides sans erreur', (t) async {
    await pumpStats(t, withSession: false);
    expect(find.byType(MinutesBarChart), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final width in const [1280.0, 400.0]) {
    testWidgets('titre de section et boutons séparés ($width de large)', (t) async {
      t.view.physicalSize = Size(width, 1060);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final d = Device.create(FakeClock());
      final c = buildTestController(d);
      addTearDown(c.dispose);
      await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.dark), home: Scaffold(body: StatsScreen(c: c))));
      await t.pump();
      final title = t.getRect(find.text('Temps par cours'));
      final buttons = t.getRect(find.byType(Segments<String>));
      final card = t.getRect(find.ancestor(of: find.text('Temps par cours'), matching: find.byType(Column)).first);
      final sameLine = (buttons.center.dy - title.center.dy).abs() < title.height;
      if (sameLine) {
        expect(buttons.left - title.right, greaterThanOrEqualTo(12));
        expect(card.right - buttons.right, lessThan(30));
      } else {
        expect(buttons.top, greaterThan(title.top));
      }
      expect(t.takeException(), isNull);
    });
  }

  for (final width in [360.0, 1280.0]) {
    testWidgets('carte de la semaine ($width) : un rond plein quand le minimum du jour est atteint', (t) async {
      t.view.physicalSize = Size(width, 1060);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final d = Device.create(FakeClock());
      final course = d.store.addCourse('Analyse', d.store.addUE('Maths').id);
      final min = d.store.data.settings.streakMinMinutes;
      final now = DateTime.now();
      final monday = DateTime(now.year, now.month, now.day - now.weekday + 1, 8);
      // Lundi : minimum atteint ; mardi : la moitié ; mercredi : rien.
      d.store.addSession(courseId: course.id, start: monday, end: monday.add(Duration(minutes: min)), mode: 'pomodoro');
      final tue = DateTime(monday.year, monday.month, monday.day + 1, 8);
      d.store.addSession(courseId: course.id, start: tue, end: tue.add(Duration(minutes: min ~/ 2)), mode: 'pomodoro');
      final c = buildTestController(d);
      addTearDown(c.dispose);
      await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.dark), home: Scaffold(body: StatsScreen(c: c))));
      await t.pump();
      Color fill(DateTime day) {
        final key = ValueKey('week-day-${dateKey(day)}');
        return (t.widget<Container>(find.byKey(key)).decoration! as BoxDecoration).color!;
      }

      expect(fill(monday), GaletColors.dark.chart);
      expect(fill(tue), GaletColors.dark.track);
      expect(fill(DateTime(monday.year, monday.month, monday.day + 2)), GaletColors.dark.track);
      expect(t.takeException(), isNull);
    });
  }
}
