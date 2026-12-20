import 'package:etude_timer/ui/controller.dart';
import 'package:etude_timer/ui/fr_localizations.dart';
import 'package:etude_timer/ui/screens/planning_screen.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

/// Date du jour fixée pour les tests du planning : dimanche 20 décembre 2026.
final planningToday = DateTime(2026, 12, 20, 12);

/// Affiche l'écran Planning (horloge fixée) et renvoie son contrôleur.
Future<AppController> pumpPlanning(WidgetTester t, Device d, {Size size = const Size(1280, 920)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final c = buildTestController(d);
  addTearDown(c.dispose);
  c.setView(AppView.planning);
  await t.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: const [
        FrMaterialLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
        FrCupertinoDelegate(),
      ],
      home: Scaffold(body: PlanningScreen(c: c, now: () => planningToday)),
    ),
  );
  await t.pump();
  return c;
}
