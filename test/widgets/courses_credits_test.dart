import 'package:etude_timer/ui/controller.dart';
import 'package:etude_timer/ui/screens/courses_screen.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  Future<void> pumpCourses(WidgetTester t, AppController c) async {
    t.view.physicalSize = const Size(1280, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      // La police de test dessine chaque lettre en carré : sans réduction, les libellés du menu ⋯
      // (« Déplacer dans un dossier… ») débordent des 256 px du menu.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(0.5)),
        child: child!,
      ),
      home: Scaffold(body: ListenableBuilder(listenable: c, builder: (_, _) => CoursesScreen(c: c))),
    ));
    await t.pump();
  }

  testWidgets('UE et dossier affichent leurs crédits', (t) async {
    final d = Device.create(FakeClock());
    final f = d.store.addFolder('2026-2027');
    final p = d.store.addUE('Physique', folderId: f.id);
    d.store.addCourse('Mécanique', p.id);
    d.store.setUECredits(p.id, 5);
    final ch = d.store.addUE('Chimie', folderId: f.id);
    d.store.setUECredits(ch.id, 3);
    d.store.addUE('Langues', folderId: f.id);
    final c = buildTestController(d);
    addTearDown(c.dispose);
    await pumpCourses(t, c);
    expect(t.takeException(), isNull);
    expect(find.text('5 ECTS'), findsOneWidget);
    expect(find.text('3 ECTS'), findsOneWidget);
    expect(find.text('8 ECTS'), findsOneWidget);
    expect(find.textContaining('ECTS'), findsNWidgets(3)); // « Langues » n'en affiche pas
  });

  testWidgets('menu Crédits… : saisir, puis vider', (t) async {
    final d = Device.create(FakeClock());
    final ue = d.store.addUE('Physique');
    final c = buildTestController(d);
    addTearDown(c.dispose);
    await pumpCourses(t, c);

    Future<void> openCredits() async {
      await t.tap(find.byTooltip('Actions').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Crédits…'));
      await t.pumpAndSettle();
    }

    await openCredits();
    await t.enterText(find.byType(TextField), '6');
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();
    expect(d.store.data.ues.single.credits, 6);
    expect(find.text('6 ECTS'), findsOneWidget);

    await openCredits();
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, '6');
    await t.enterText(find.byType(TextField), '');
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();
    expect(d.store.data.ues.where((u) => u.id == ue.id).single.credits, isNull);
    expect(find.textContaining('ECTS'), findsNothing);
  });
}
