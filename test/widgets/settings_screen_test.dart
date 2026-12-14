import 'package:etude_timer/ui/fr_localizations.dart';
import 'package:etude_timer/ui/screens/settings_screen.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

Future<void> _pump(WidgetTester t, Widget home) => t.pumpWidget(MaterialApp(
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

void main() {
  testWidgets('la version affichée est celle du build (pubspec.yaml), absente si inconnue', (t) async {
    t.view.physicalSize = const Size(1280, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = buildTestController(Device.create(FakeClock()), appVersion: '9.8.7');
    await _pump(t, SettingsScreen(c: c));
    expect(find.text('Version 9.8.7'), findsOneWidget);
    final unknown = buildTestController(Device.create(FakeClock()));
    await _pump(t, SettingsScreen(c: unknown));
    expect(find.textContaining('Version'), findsNothing);
    await t.pumpWidget(const SizedBox());
    c.dispose();
    unknown.dispose();
  });

  testWidgets('les objectifs ont leur propre section, après Pomodoro et Flow Zone', (t) async {
    t.view.physicalSize = const Size(1280, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = buildTestController(Device.create(FakeClock()));
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: const [
        FrMaterialLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
        FrCupertinoDelegate(),
      ],
      home: Scaffold(body: SettingsScreen(c: c)),
    ));
    double y(Finder f) => t.getTopLeft(f).dy;
    final section = find.text('Objectifs');
    expect(section, findsOneWidget);
    final weekly = find.text('Objectif de la semaine');
    final streak = find.text('Minimum par jour pour la série');
    // Hors du bloc Pomodoro : après le dernier réglage Pomodoro et après la Flow Zone.
    expect(y(section), greaterThan(y(find.text('Blocs avant la pause longue'))));
    expect(y(section), greaterThan(y(find.text('Pause méritée (en % du temps travaillé)'))));
    expect(y(weekly), greaterThan(y(section)));
    expect(y(streak), greaterThan(y(section)));
    await t.pumpWidget(const SizedBox());
    c.dispose();
  });
}
