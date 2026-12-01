import 'package:etude_timer/core/timetable.dart';
import 'package:etude_timer/ui/controller.dart';
import 'package:etude_timer/ui/fr_localizations.dart';
import 'package:etude_timer/ui/screens/settings_screen.dart';
import 'package:etude_timer/ui/screens/timetable_links_screen.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

TimetableEvent _ev(String code, DateTime local) =>
    TimetableEvent(start: local.toUtc(), end: local.add(const Duration(hours: 2)).toUtc(), title: 't', code: code);

/// Contrôleur avec un horaire : TH2C (Thermo, cours en novembre), XX3T (cours en mars).
AppController _controller() {
  final d = Device.create(FakeClock(DateTime(2026, 11, 3, 9)));
  d.store.addUE('Physique');
  final c = buildTestController(d);
  c.timetable = Timetable(fetchedAt: 'x', names: const {'TH2C': 'Thermo'}, events: [
    _ev('TH2C', DateTime(2026, 11, 4, 8, 30)),
    _ev('XX3T', DateTime(2027, 3, 4, 8, 30)),
  ]);
  return c;
}

Future<void> _pump(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(1280, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.dark),
    locale: const Locale('fr'),
    supportedLocales: const [Locale('fr')],
    localizationsDelegates: const [
      FrMaterialLocalizations.delegate,
      DefaultWidgetsLocalizations.delegate,
      FrCupertinoDelegate(),
    ],
    home: Scaffold(body: home),
  ));
}

Future<void> _end(WidgetTester t, AppController c) async {
  await t.pumpWidget(const SizedBox());
  c.dispose();
}

void main() {
  testWidgets('réglages : section Horaire ECAM avec le nombre de codes à lier', (t) async {
    final c = _controller();
    await _pump(t, SettingsScreen(c: c));
    expect(find.text('Horaire ECAM'), findsOneWidget);
    expect(find.text('Lier les cours'), findsOneWidget);
    expect(find.text('2'), findsOneWidget); // badge
    c.linkCode('XX3T', ignored: true);
    await t.pump();
    expect(find.text('1'), findsOneWidget);
    await _end(t, c);
  });

  testWidgets('ignorer un code', (t) async {
    final c = _controller();
    await _pump(t, TimetableLinksScreen(c: c));
    expect(find.text('Thermo'), findsOneWidget);
    expect(find.text('Non lié'), findsNWidgets(2));
    await t.tap(find.widgetWithText(TextButton, 'Ignorer').first);
    await t.pump();
    expect(find.text('Ignoré'), findsOneWidget);
    expect(c.store.data.timetableLinks.single.ignored, isTrue);
    await _end(t, c);
  });

  testWidgets('créer un cours depuis un code : nom et quadrimestre proposés', (t) async {
    final c = _controller();
    await _pump(t, TimetableLinksScreen(c: c));
    // XX3T : cours en mars → Q2 proposé ; nom = code (aucun examen ne le nomme)
    await t.tap(find.widgetWithText(TextButton, 'Créer').last);
    await t.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'XX3T'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Créer le cours'));
    await t.pumpAndSettle();
    final course = c.store.data.courses.single;
    expect(course.name, 'XX3T');
    expect(course.quadri, 2);
    expect(course.ueId, c.store.data.ues.single.id);
    expect(c.store.data.timetableLinks.single.courseId, course.id);
    await _end(t, c);
  });
}
