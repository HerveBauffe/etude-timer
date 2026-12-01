import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/ui/controller.dart';
import 'package:etude_timer/ui/fr_localizations.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:etude_timer/ui/widgets/motivation_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

Future<(AppController, Device)> _pump(WidgetTester t, {bool withData = true, bool exam = false, bool compact = false,
    DateTime? at, void Function(Device d, Course a, Course b)? setup}) async {
  t.view.physicalSize = compact ? const Size(400, 800) : const Size(1280, 920);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final d = Device.create(FakeClock(at ?? DateTime(2026, 12, 1, 14))); // mardi
  final c = buildTestController(d);
  final ue = d.store.addUE('Mathématiques');
  final a = d.store.addCourse('Analyse', ue.id);
  final b = d.store.addCourse('Algèbre', ue.id);
  setup?.call(d, a, b);
  if (withData) {
    d.store.addSession(courseId: a.id, start: DateTime(2026, 11, 30, 10), end: DateTime(2026, 11, 30, 10, 50));
    d.store.addSession(courseId: b.id, start: DateTime(2026, 12, 1, 10), end: DateTime(2026, 12, 1, 10, 30));
  }
  if (exam) {
    d.store.addPlan(kind: PlanKind.exam, title: 'Examen', courseId: b.id, date: '2026-12-13');
    d.store.addPlan(kind: PlanKind.revision, title: 'R', courseId: b.id, date: '2026-12-05', estimatedMinutes: 480);
  }
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.dark),
    locale: const Locale('fr'),
    supportedLocales: const [Locale('fr')],
    localizationsDelegates: const [
      FrMaterialLocalizations.delegate,
      DefaultWidgetsLocalizations.delegate,
      FrCupertinoDelegate(),
    ],
    home: Scaffold(
      body: ListenableBuilder(
        listenable: c,
        builder: (_, __) => Center(child: MotivationCards(c: c, compact: compact)),
      ),
    ),
  ));
  return (c, d);
}

Future<void> _end(WidgetTester t, AppController c) async {
  await t.pumpWidget(const SizedBox());
  c.dispose();
}

void main() {
  testWidgets('carte galets : 3 galets sur 24 et rythme', (t) async {
    final (c, _) = await _pump(t);
    expect(find.text('3 galets sur 24'), findsOneWidget);
    expect(find.textContaining('Encore 4 blocs aujourd\'hui pour tenir tes 10 h'), findsOneWidget);
    await _end(t, c);
  });

  testWidgets('sans examen : deux cartes seulement', (t) async {
    final (c, _) = await _pump(t);
    expect(find.byKey(const ValueKey('card-pebbles')), findsOneWidget);
    expect(find.byKey(const ValueKey('card-streak')), findsOneWidget);
    expect(find.byKey(const ValueKey('card-exam')), findsNothing);
    await _end(t, c);
  });

  testWidgets('carte examen : jours, progression, ▶ sélectionne le cours', (t) async {
    final (c, d) = await _pump(t, exam: true);
    expect(find.byKey(const ValueKey('card-exam')), findsOneWidget);
    expect(find.text('Examen dans 12 jours'), findsOneWidget);
    expect(find.textContaining('/ 8 h'), findsOneWidget);
    await t.tap(find.byTooltip('Réviser Algèbre'));
    await t.pump();
    final b = d.store.data.courses.firstWhere((x) => x.name == 'Algèbre');
    expect(c.selectedCourseId, b.id);
    await _end(t, c);
  });

  testWidgets('carte examen : ▶ désactivé pendant une session', (t) async {
    final (c, d) = await _pump(t, exam: true);
    final a = d.store.data.courses.firstWhere((x) => x.name == 'Analyse');
    c.selectCourse(a.id);
    c.startPomodoro();
    await t.pump();
    await t.tap(find.byTooltip('Réviser Algèbre'), warnIfMissed: false);
    await t.pump();
    expect(c.selectedCourseId, a.id);
    final ink = t.widget<InkWell>(
        find.descendant(of: find.byTooltip('Réviser Algèbre'), matching: find.byType(InkWell)));
    expect(ink.onTap, isNull);
    await _end(t, c);
  });

  testWidgets('données vides : sans exception', (t) async {
    final (c, _) = await _pump(t, withData: false);
    expect(find.text('0 galets sur 24'), findsOneWidget);
    expect(find.text('Pas encore de série'), findsOneWidget);
    expect(t.takeException(), isNull);
    await _end(t, c);
  });

  testWidgets('téléphone : liste horizontale', (t) async {
    final (c, _) = await _pump(t, exam: true, compact: true);
    expect(find.byType(ListView), findsOneWidget);
    expect(find.text('3 galets sur 24'), findsOneWidget);
    await _end(t, c);
  });

  testWidgets('rythme tenu, 1 galet, 1 jour de série', (t) async {
    final (c, d) = await _pump(t, withData: false, at: DateTime(2026, 12, 7, 10), setup: (d, a, _) {
      // dimanche : objectif de 10 h atteint dans la semaine ; un seul galet n'est pas le cas ici
      d.store.addSession(courseId: a.id, start: DateTime(2026, 12, 7, 8), end: DateTime(2026, 12, 7, 18, 30));
    });
    expect(find.textContaining('Dans le rythme pour tes 10 h'), findsOneWidget);
    expect(find.text("1 jour d'affilée"), findsOneWidget);
    expect(find.text('Record : 1 jour'), findsOneWidget);
    await _end(t, c);
  });

  testWidgets('1 galet sur G et Encore 1 bloc', (t) async {
    final (c, _) = await _pump(t, withData: false, setup: (d, a, _) {
      d.store.addSession(courseId: a.id, start: DateTime(2026, 12, 1, 10), end: DateTime(2026, 12, 1, 10, 25));
      d.store.updateSettings((s) => s.weeklyGoalMinutes = 100); // 4 blocs, cible du jour ~28,6 min
    });
    expect(find.text('1 galet sur 4'), findsOneWidget);
    expect(find.textContaining('Encore 1 bloc aujourd'), findsOneWidget);
    await _end(t, c);
    final (c2, _) = await _pump(t, withData: false, setup: (d, a, _) {
      d.store.addSession(courseId: a.id, start: DateTime(2026, 12, 1, 10), end: DateTime(2026, 12, 1, 10, 25));
      d.store.updateSettings((s) => s.weeklyGoalMinutes = 175); // cible 50 min, 25 min faites
    });
    expect(find.textContaining('Encore 1 bloc aujourd'), findsOneWidget);
    expect(find.textContaining('1 blocs'), findsNothing);
    await _end(t, c2);
  });

  testWidgets('examen aujourd\'hui, demain, sans minutes planifiées', (t) async {
    final (c, _) = await _pump(t, withData: false, setup: (d, _, b) {
      d.store.addPlan(kind: PlanKind.exam, title: 'E', courseId: b.id, date: '2026-12-01');
      d.store.addSession(courseId: b.id, start: DateTime(2026, 12, 1, 10), end: DateTime(2026, 12, 1, 11, 30));
    });
    expect(find.text("Examen aujourd'hui"), findsOneWidget);
    expect(find.text('1 h 30 révisées'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await _end(t, c);
    final (c2, _) = await _pump(t, withData: false, setup: (d, _, b) {
      d.store.addPlan(kind: PlanKind.exam, title: 'E', courseId: b.id, date: '2026-12-02');
    });
    expect(find.text('Examen demain'), findsOneWidget);
    await _end(t, c2);
  });
}
