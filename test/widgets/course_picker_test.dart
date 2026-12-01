import 'dart:async';

import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/quadri.dart';
import 'package:etude_timer/core/timetable.dart';
import 'package:etude_timer/ui/controller.dart';
import 'package:etude_timer/ui/fr_localizations.dart';
import 'package:etude_timer/ui/screens/timer_screen.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:etude_timer/ui/widgets/course_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

late Device _d;

/// Données : Chimie (2 cours), Biologie (Anatomie II, Évaluation), avec des séances pour les récents.
Future<AppController> _pump(WidgetTester t, {bool withTimetable = false}) async {
  t.view.physicalSize = const Size(1280, 920);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  _d = Device.create(FakeClock());
  final s = _d.store;
  final chim = s.addUE('Chimie');
  final bio = s.addUE('Biologie');
  s.addCourse('Chimie organique', chim.id);
  final b = s.addCourse('Chimie générale', chim.id);
  final c1 = s.addCourse('Anatomie II', bio.id);
  final c2 = s.addCourse('Évaluation', bio.id);
  s.addCourse('Zoologie', bio.id, quadri: 2);
  final base = DateTime.now().subtract(const Duration(hours: 5));
  var i = 0;
  // Récents : Évaluation (le plus récent), Anatomie II, Chimie générale.
  for (final x in [b, c1, c2]) {
    final st = base.add(Duration(hours: i++));
    s.addSession(courseId: x.id, start: st, end: st.add(const Duration(minutes: 30)), mode: 'pomodoro');
  }
  final c = buildTestController(_d);
  c.setQuadri(QuadriFilter.q1);
  if (withTimetable) {
    // Aujourd'hui (horloge de test : 23/10/2026) : deux cours de Chimie générale (lié) et un cours non lié.
    s.setTimetableLink('CH1C', courseId: b.id);
    TimetableEvent ev(String title, int h, String code) => TimetableEvent(
        start: DateTime(2026, 10, 23, h).toUtc(), end: DateTime(2026, 10, 23, h + 2).toUtc(), title: title, code: code);
    c.timetable = Timetable(fetchedAt: 'x', names: const {}, events: [
      ev('Chimie – théorie', 8, 'CH1C'),
      ev('Projet atelier', 11, 'XX3B'),
      ev('Chimie – labo', 14, 'CH1C'),
    ]);
  }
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
      home: Scaffold(
        body: CoursePickerShortcuts(
          c: c,
          onSearch: c.courseSearchFocus.requestFocus,
          child: Focus(
            autofocus: true,
            child: Row(children: [CoursePickerPanel(c: c)]),
          ),
        ),
      ),
    ),
  );
  return c;
}

Future<void> _end(WidgetTester t, AppController c) async {
  await t.pumpWidget(const SizedBox());
  c.dispose();
}

String _id(AppController c, String name) => c.store.data.courses.firstWhere((x) => x.name == name).id;

void main() {
  testWidgets('« chimie » ne garde que les deux cours de chimie', (t) async {
    final c = await _pump(t);
    await t.enterText(find.byType(TextField), 'chimie');
    await t.pump();
    expect(find.text('Chimie organique'), findsOneWidget);
    expect(find.text('Chimie générale'), findsOneWidget);
    expect(find.text('Anatomie II'), findsNothing);
    expect(find.text('Évaluation'), findsNothing);
    await _end(t, c);
  });

  testWidgets('« anat » trouve Anatomie II ; « e » insensible aux accents trouve Évaluation', (t) async {
    final c = await _pump(t);
    await t.enterText(find.byType(TextField), 'anat');
    await t.pump();
    expect(find.text('Anatomie II'), findsOneWidget);
    expect(find.text('Chimie générale'), findsNothing);
    await t.enterText(find.byType(TextField), 'eval');
    await t.pump();
    expect(find.text('Évaluation'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'évalu');
    await t.pump();
    expect(find.text('Évaluation'), findsOneWidget);
    await _end(t, c);
  });

  testWidgets('Alt+2 choisit le deuxième récent', (t) async {
    final c = await _pump(t);
    await t.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.digit2);
    await t.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await t.pump();
    expect(c.selectedCourseId, _id(c, 'Anatomie II'));
    await _end(t, c);
  });

  testWidgets('Ctrl+K donne le focus au champ de recherche', (t) async {
    final c = await _pump(t);
    expect(c.courseSearchFocus.hasFocus, isFalse);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyK);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
    expect(c.courseSearchFocus.hasFocus, isTrue);
    await _end(t, c);
  });

  testWidgets('pendant une session, un autre cours ne peut pas être choisi', (t) async {
    final c = await _pump(t);
    final first = _id(c, 'Chimie organique');
    c.selectCourse(first);
    c.startPomodoro();
    await t.pump();
    await t.tap(find.text('Chimie générale').last);
    await t.pump();
    expect(c.selectedCourseId, first);
    await t.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.digit1);
    await t.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await t.pump();
    expect(c.selectedCourseId, first);
    await _end(t, c);
  });

  testWidgets('le cours actif reste listé quand le filtre le masque', (t) async {
    final c = await _pump(t);
    c.selectCourse(_id(c, 'Chimie organique'));
    c.startPomodoro();
    c.setQuadri(QuadriFilter.q2);
    await t.pump();
    expect(find.text('Chimie organique'), findsOneWidget);
    expect(find.text('Zoologie'), findsOneWidget);
    expect(find.text('Chimie générale'), findsNothing);
    await _end(t, c);
  });

  testWidgets('badge d\'examen J‑N pour un examen dans les 30 jours', (t) async {
    final c = await _pump(t);
    final id = _id(c, 'Anatomie II');
    // Le sélecteur suit l'horloge de l'appli (FakeClock), pas DateTime.now().
    final d = _d.store.now().add(const Duration(days: 5));
    _d.store.addPlan(
      kind: PlanKind.exam,
      title: 'Examen',
      courseId: id,
      date: '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
      time: '09:00',
    );
    await t.pump();
    expect(find.text('J‑5'), findsOneWidget);
    await _end(t, c);
  });

  testWidgets('la feuille : choisir un cours la ferme, champ de recherche focalisé sur demande', (t) async {
    final c = await _pump(t);
    late BuildContext ctx;
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) {
            ctx = context;
            return const Scaffold();
          },
        ),
      ),
    );
    unawaited(showCoursePickerSheet(ctx, c, searchFocused: true));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.descendant(of: find.byType(TextField), matching: find.byType(EditableText)), findsOneWidget);
    expect(t.widget<EditableText>(find.byType(EditableText)).focusNode.hasPrimaryFocus, isTrue);
    await t.tap(find.text('Anatomie II').last);
    await t.pumpAndSettle();
    expect(c.selectedCourseId, _id(c, 'Anatomie II'));
    expect(find.byType(TextField), findsNothing);
    await _end(t, c);
  });

  testWidgets('TimerScreen sans panneau : Ctrl+K ouvre la feuille, champ de recherche focalisé', (t) async {
    final c = await _pump(t);
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(body: TimerScreen(c: c, sidebarVisible: false)),
      ),
    );
    await t.pump();
    expect(find.byType(TextField), findsNothing);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyK);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(t.widget<EditableText>(find.byType(EditableText)).focusNode.hasPrimaryFocus, isTrue);
    await _end(t, c);
  });

  testWidgets("temps d'aujourd'hui selon l'horloge de l'appli", (t) async {
    final c = await _pump(t);
    final now = _d.store.now();
    final st = DateTime(now.year, now.month, now.day, 8);
    _d.store.addSession(
        courseId: _id(c, 'Chimie organique'), start: st, end: st.add(const Duration(minutes: 45)), mode: 'pomodoro');
    await t.pump();
    expect(find.text('45 min'), findsOneWidget);
    await _end(t, c);
  });

  testWidgets('aucun cours : message et bouton « Gérer les cours » vers l\'onglet Cours', (t) async {
    t.view.physicalSize = const Size(1280, 920);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = buildTestController(Device.create(FakeClock()));
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(body: Row(children: [CoursePickerPanel(c: c)])),
    ));
    expect(find.textContaining('Aucun cours en'), findsOneWidget);
    await t.tap(find.text('Gérer les cours'));
    await t.pump();
    expect(c.view, AppView.courses);
    await _end(t, c);
  });

  testWidgets("« Aujourd'hui » : un cours lié une seule fois, sélectionnable", (t) async {
    final c = await _pump(t, withTimetable: true);
    expect(find.text("Aujourd'hui"), findsOneWidget);
    final id = _id(c, 'Chimie générale');
    expect(find.byKey(ValueKey('today-$id')), findsOneWidget);
    await t.tap(find.byKey(ValueKey('today-$id')));
    await t.pump();
    expect(c.activeCourseId, id);
    await _end(t, c);
  });

  testWidgets("« Aujourd'hui » : cours non lié grisé, sans heure ni local", (t) async {
    final c = await _pump(t, withTimetable: true);
    expect(find.text('Projet atelier'), findsOneWidget);
    expect(find.text('(non lié)'), findsOneWidget);
    expect(find.textContaining('08:00'), findsNothing);
    await _end(t, c);
  });

  testWidgets("« Aujourd'hui » masqué pendant une recherche", (t) async {
    final c = await _pump(t, withTimetable: true);
    await t.enterText(find.byType(TextField), 'chimie');
    await t.pump();
    expect(find.text("Aujourd'hui"), findsNothing);
    await _end(t, c);
  });

  testWidgets("sans horaire : pas de section « Aujourd'hui »", (t) async {
    final c = await _pump(t);
    expect(find.text("Aujourd'hui"), findsNothing);
    await _end(t, c);
  });
}
