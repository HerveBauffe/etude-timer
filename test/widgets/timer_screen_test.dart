import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/ui/layout.dart';
import 'package:etude_timer/ui/controller.dart';
import 'package:etude_timer/ui/fr_localizations.dart';
import 'package:etude_timer/ui/screens/timer_screen.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:etude_timer/ui/widgets/markers_panel.dart';
import 'package:etude_timer/ui/widgets/motivation_cards.dart';
import 'package:etude_timer/ui/widgets/timer_ring.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

/// Affiche l'écran minuteur dans une fenêtre de [size] (dp) avec un cours sélectionné.
Future<AppController> _pump(WidgetTester t, Size size,
    {bool sidebarVisible = true, void Function(Device d, Course course)? setup}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final d = Device.create(FakeClock());
  final c = buildTestController(d);
  final ue = d.store.addUE('Mathématiques');
  final course = d.store.addCourse('Analyse', ue.id);
  c.selectCourse(course.id);
  setup?.call(d, course);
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
        builder: (_, __) => TimerScreen(c: c, sidebarVisible: sidebarVisible),
      ),
    ),
  ));
  return c;
}

String _hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Démonte l'écran puis libère le contrôleur (arrête son minuteur de rafraîchissement).
Future<void> _end(WidgetTester t, AppController c) async {
  await t.pumpWidget(const SizedBox());
  c.dispose();
}

Rect _ring(WidgetTester t) => t.getRect(find.byType(TimerRing));

/// L'ouverture automatique d'un repère mis en avant n'a lieu que sur ordinateur.
final _desktop = TargetPlatformVariant.only(TargetPlatform.linux);

void main() {
  testWidgets('sans cours : pas de ligne de repères, disque plus grand', (t) async {
    final c = await _pump(t, const Size(1280, 700));
    expect(find.byType(MarkersPanel), findsOneWidget);
    final withCourse = t.widget<TimerRing>(find.byType(TimerRing)).size;
    c.selectCourse(null);
    await t.pump();
    expect(find.byType(MarkersPanel), findsNothing);
    expect(t.widget<TimerRing>(find.byType(TimerRing)).size, greaterThan(withCourse));
    expect(t.takeException(), isNull);
    await _end(t, c);
  });

  testWidgets('l\'anneau réserve sa hauteur, plus un espace au-dessus et en dessous', (t) async {
    final c = await _pump(t, const Size(1280, 760));
    final disc = t.widget<TimerRing>(find.byType(TimerRing)).size;
    final box = t.getSize(find.byKey(const ValueKey('ring-space')));
    expect(box.height, disc + 2 * kRingGap);
    expect(t.takeException(), isNull);
    await _end(t, c);
  });

  for (final size in const [Size(1123, 810), Size(904, 736), Size(1280, 760)]) {
    testWidgets('${size.width.toInt()}×${size.height.toInt()}, 2 repères : l\'anneau reste à l\'écart des repères', (t) async {
      final c = await _pump(t, size, setup: (d, course) {
        d.store.addNote(course.id, 'Chapitre 3 slide 41');
        d.store.addNote(course.id, 'Exercice chapitre 3');
      });
      final ring = _ring(t);
      final markers = t.getRect(find.byType(MarkersPanel));
      expect(ring.top - markers.bottom, greaterThanOrEqualTo(kRingGap - 0.01));
      expect(t.takeException(), isNull);
      await _end(t, c);
    });
  }

  testWidgets('1280×920 : le menu ⋯ liste Arrêter, Repère, Temps, Historique ; Arrêter revient au repos', (t) async {
    final c = await _pump(t, const Size(1280, 920));
    c.startPomodoro();
    await t.pump();
    await t.tap(find.byTooltip("Plus d'actions"));
    await t.pumpAndSettle();
    expect(find.text('Arrêter'), findsOneWidget);
    expect(find.widgetWithText(MenuItemButton, 'Repère'), findsOneWidget);
    expect(find.text('Temps'), findsOneWidget);
    expect(find.text('Historique'), findsOneWidget);
    expect(find.text("Terminer la session d'étude"), findsNothing);
    await t.tap(find.text('Arrêter'));
    await t.pumpAndSettle();
    expect(c.pomodoro.isIdle, isTrue);
    // Le bloc arrêté compte comme fait : le cycle continue au bloc 2.
    expect(find.byTooltip('Démarrer le bloc 2/4 (25 min)'), findsOneWidget);
    await _end(t, c);
  });

  testWidgets('au repos, pas d\'« Arrêter » ; le gros bouton démarre le bloc', (t) async {
    final c = await _pump(t, const Size(1280, 920));
    expect(find.byTooltip('Démarrer le bloc 1/4 (25 min)'), findsOneWidget);
    await t.tap(find.byTooltip("Plus d'actions"));
    await t.pumpAndSettle();
    expect(find.text('Arrêter'), findsNothing);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Démarrer le bloc 1/4 (25 min)'));
    await t.pump();
    expect(c.pomodoro.isWork, isTrue);
    await _end(t, c);
  });

  testWidgets('après startPomodoro, le bouton principal a l\'info-bulle « Pause »', (t) async {
    final c = await _pump(t, const Size(1280, 920));
    c.startPomodoro();
    await t.pump();
    expect(find.byTooltip('Pause'), findsOneWidget);
    expect(find.text('Mathématiques'), findsOneWidget);
    expect(find.text('Analyse'), findsOneWidget);
    expect(find.text('Bloc 1 sur 4'), findsOneWidget);
    await t.tap(find.byTooltip('Pause'));
    await t.pump();
    expect(c.pomodoro.paused, isTrue);
    expect(find.byTooltip('Reprendre'), findsOneWidget);
    await _end(t, c);
  });

  testWidgets('Historique ouvre une feuille avec la liste des séances', (t) async {
    final c = await _pump(t, const Size(1280, 920));
    c.store.addManualTime(courseId: c.selectedCourseId!, seconds: 1800, date: '2026-10-23');
    await t.pump();
    await t.tap(find.byTooltip("Plus d'actions"));
    await t.pumpAndSettle();
    await t.tap(find.text('Historique'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Corriger le total du jour'), findsOneWidget);
    await _end(t, c);
  });

  testWidgets('420×420 : seul le disque reste, le toucher met en pause', (t) async {
    final c = await _pump(t, const Size(420, 420));
    expect(find.text('Pomodoro'), findsNothing);
    expect(find.byType(TimerRing), findsOneWidget);
    c.startPomodoro();
    await t.pump();
    expect(c.pomodoro.paused, isFalse);
    await t.tap(find.byType(TimerRing));
    await t.pump();
    expect(c.pomodoro.paused, isTrue);
    await t.tap(find.byType(TimerRing));
    await t.pump();
    expect(c.pomodoro.paused, isFalse);
    await _end(t, c);
  });

  testWidgets('420×420 au repos : le toucher démarre le bloc', (t) async {
    final c = await _pump(t, const Size(420, 420));
    await t.tap(find.byType(TimerRing));
    await t.pump();
    expect(c.pomodoro.isWork, isTrue);
    await _end(t, c);
  });

  for (final size in const [
    Size(1280, 400),
    Size(1280, 500),
    Size(1280, 700),
    Size(1280, 920),
    Size(360, 640),
    Size(320, 900),
    Size(390, 600),
    Size(390, 540),
  ]) {
    testWidgets('${size.width.toInt()}×${size.height.toInt()} : aucun débordement', (t) async {
      final c = await _pump(t, size, sidebarVisible: size.width >= 1000);
      expect(t.takeException(), isNull);
      c.addNote(c.selectedCourseId!, 'Chapitre 4, exercice 12 : reprendre la démonstration du lemme');
      c.startPomodoro();
      await t.pump();
      expect(t.takeException(), isNull);
      await _end(t, c);
    });
  }

  testWidgets('Flow Zone : un seul repère de temps, bouton Arrêter', (t) async {
    final c = await _pump(t, const Size(1280, 920));
    c.setMode(TimerMode.flow);
    await t.pump();
    expect(find.text('Flow Zone'), findsWidgets);
    c.startFlow();
    await t.pump();
    expect(find.byTooltip('Pause'), findsOneWidget);
    await t.tap(find.byTooltip('Arrêter'));
    await t.pump();
    expect(find.text('Séance terminée'), findsOneWidget);
    await _end(t, c);
  });

  testWidgets('heures Pomodoro : début = maintenant − écoulé, fin = maintenant + restant', (t) async {
    final c = await _pump(t, const Size(1280, 920));
    c.startPomodoro();
    await t.pump();
    final p = c.pomodoro;
    final now = p.now();
    final start = now.subtract(Duration(milliseconds: (p.elapsedSeconds * 1000).round()));
    final end = now.add(Duration(seconds: p.remainingSeconds.ceil()));
    expect(find.text('${_hhmm(start)} → ${_hhmm(end)}'), findsOneWidget);
    await _end(t, c);
  });

  testWidgets('heure Flow : heure exacte de début de séance', (t) async {
    final c = await _pump(t, const Size(1280, 920));
    c.setMode(TimerMode.flow);
    c.startFlow();
    await t.pump();
    expect(find.text('Commencé à ${_hhmm(c.flow.startedAt!)}'), findsOneWidget);
    await _end(t, c);
  });

  testWidgets('Flow 420×420 : le toucher du disque met en pause puis reprend', (t) async {
    final c = await _pump(t, const Size(420, 420));
    c.setMode(TimerMode.flow);
    c.startFlow();
    await t.pump();
    expect(c.flow.paused, isFalse);
    await t.tap(find.byType(TimerRing));
    await t.pump();
    expect(c.flow.paused, isTrue);
    await t.tap(find.byType(TimerRing));
    await t.pump();
    expect(c.flow.paused, isFalse);
    await _end(t, c);
  });

  testWidgets('téléphone sans cours : bouton « Choisir un cours »', (t) async {
    final c = await _pump(t, const Size(400, 800), sidebarVisible: false);
    c.selectCourse(null);
    await t.pump();
    expect(find.textContaining('Choisir un cours'), findsOneWidget);
    expect(find.byTooltip('Démarrer le bloc 1/4 (25 min)'), findsOneWidget);
    expect(t.takeException(), isNull);
    await _end(t, c);
  });

  bool discPaused(WidgetTester t) => t.widget<TimerRing>(find.byType(TimerRing)).paused;

  testWidgets('Pomodoro en pause : le disque est en pause (pas de braise)', (t) async {
    final c = await _pump(t, const Size(1280, 920));
    c.startPomodoro();
    await t.pump();
    expect(discPaused(t), isFalse);
    c.togglePomodoroPause();
    await t.pump();
    expect(discPaused(t), isTrue);
    c.togglePomodoroPause();
    await t.pump();
    expect(discPaused(t), isFalse);
    await _end(t, c);
  });

  testWidgets('Flow en pause : le disque est en pause', (t) async {
    final c = await _pump(t, const Size(1280, 920));
    c.setMode(TimerMode.flow);
    c.startFlow();
    await t.pump();
    expect(discPaused(t), isFalse);
    c.toggleSessionPause();
    await t.pump();
    expect(discPaused(t), isTrue);
    await _end(t, c);
  });

  testWidgets('bouton principal : fond braise, texte à l\'encre', (t) async {
    final c = await _pump(t, const Size(1280, 920));
    final b = t.widget<FilledButton>(find.descendant(
        of: find.byTooltip('Démarrer le bloc 1/4 (25 min)'), matching: find.bySubtype<FilledButton>()));
    expect(b.style!.backgroundColor!.resolve({}), GaletColors.dark.braise);
    expect(b.style!.foregroundColor!.resolve({}), GaletColors.dark.onBraise);
    await _end(t, c);
  });

  // Téléphone (< 600 dp) : seuils compacts, les cartes restent à 600 dp de haut.
  testWidgets('téléphone 390×600 : cartes affichées ; 390×540 : masquées', (t) async {
    var c = await _pump(t, const Size(390, 600), sidebarVisible: false);
    expect(find.byType(MotivationCards), findsOneWidget);
    expect(t.takeException(), isNull);
    await _end(t, c);
    c = await _pump(t, const Size(390, 540), sidebarVisible: false);
    expect(find.byType(MotivationCards), findsNothing);
    expect(find.byType(TimerRing), findsOneWidget);
    await _end(t, c);
  });

  // Fenêtre desktop par défaut (1120×760, window_service.dart) : le disque rétrécit pour garder les cartes.
  testWidgets('fenêtre par défaut 1120×760 : cartes visibles, rien ne déborde', (t) async {
    final c = await _pump(t, const Size(1120, 760));
    expect(find.byType(MotivationCards), findsOneWidget);
    expect(t.takeException(), isNull);
    final disc = t.getRect(find.byType(TimerRing));
    final cards = t.getRect(find.byType(MotivationCards));
    expect(disc.bottom, lessThanOrEqualTo(cards.top));
    await _end(t, c);
  });

  // Même fenêtre avec 0, 1 et 3 repères : l'en-tête grandit, les cartes restent visibles.
  for (final n in const [0, 1, 3]) {
    testWidgets('fenêtre par défaut 1120×760 avec $n repère(s) : cartes visibles, rien ne déborde', (t) async {
      final c = await _pump(t, const Size(1120, 760));
      for (var i = 1; i <= n; i++) {
        c.addNote(c.selectedCourseId!, 'repère $i');
      }
      await t.pump();
      expect(find.byType(MarkersPanel), findsOneWidget);
      for (var i = 1; i <= n; i++) {
        expect(find.text('repère $i'), findsOneWidget);
      }
      expect(find.byType(MotivationCards), findsOneWidget);
      expect(t.takeException(), isNull);
      final disc = _ring(t);
      final cards = t.getRect(find.byType(MotivationCards));
      final panel = t.getRect(find.byType(MarkersPanel));
      expect(disc.bottom, lessThanOrEqualTo(cards.top));
      expect(panel.bottom, lessThanOrEqualTo(disc.top));
      await _end(t, c);
    });
  }

  testWidgets('5 repères : « +2 » déplié reste dans l\'en-tête (défilement), rien ne déborde', (t) async {
    final c = await _pump(t, const Size(1120, 760));
    for (var i = 1; i <= 5; i++) {
      c.addNote(c.selectedCourseId!, 'repère $i');
    }
    await t.pump();
    await t.tap(find.text('+2'));
    await t.pump();
    expect(t.takeException(), isNull);
    expect(t.getRect(find.byType(MarkersPanel)).bottom, lessThanOrEqualTo(_ring(t).top + 0.001));
    await _end(t, c);
  });

  testWidgets('pause Pomodoro : repères mis en avant, le premier s\'ouvre en saisie', (t) async {
    final c = await _pump(t, const Size(1280, 920));
    c.addNote(c.selectedCourseId!, 'page 12');
    c.startPomodoro();
    await t.pump();
    expect(t.widget<MarkersPanel>(find.byType(MarkersPanel)).emphasize, isFalse);
    expect(find.byType(TextField), findsNothing);
    c.skipPomodoroPhase();
    await t.pump();
    await t.pump();
    expect(c.pomodoro.isBreak, isTrue);
    expect(t.widget<MarkersPanel>(find.byType(MarkersPanel)).emphasize, isTrue);
    expect(find.byType(TextField), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'page 12');
    await _end(t, c);
  }, variant: _desktop);

  testWidgets('pause Pomodoro sur Android : repères mis en avant, aucune saisie ouverte', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final c = await _pump(t, const Size(1280, 920));
      c.addNote(c.selectedCourseId!, 'page 12');
      c.startPomodoro();
      await t.pump();
      c.skipPomodoroPhase();
      await t.pump();
      await t.pump();
      expect(c.pomodoro.isBreak, isTrue);
      expect(t.widget<MarkersPanel>(find.byType(MarkersPanel)).emphasize, isTrue);
      expect(find.byType(TextField), findsNothing);
      await _end(t, c);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('téléphone 390×844 : le clavier ouvert ne démonte pas le repère en saisie', (t) async {
    final c = await _pump(t, const Size(390, 844), sidebarVisible: false);
    c.addNote(c.selectedCourseId!, 'page 12');
    await t.pump();
    await t.tap(find.text('page 12'));
    await t.pump();
    await t.pump();
    expect(find.byType(TextField), findsOneWidget);
    // Le clavier s'ouvre (≈ 340 dp) : le corps du Scaffold rétrécit.
    t.view.viewInsets = const FakeViewPadding(bottom: 340);
    await t.pump();
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.byType(MarkersPanel), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await t.enterText(find.byType(TextField), 'page 15');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(c.store.openNotesFor(c.selectedCourseId!).single.text, 'page 15');
    t.view.resetViewInsets();
    await _end(t, c);
  });

  testWidgets('⋯ → Repère ouvre un champ vide dans le panneau ; Entrée ajoute le repère', (t) async {
    final c = await _pump(t, const Size(1280, 920));
    await t.tap(find.byTooltip("Plus d'actions"));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(MenuItemButton, 'Repère'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await t.enterText(find.byType(TextField), 'chapitre 2');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(c.store.openNotesFor(c.selectedCourseId!).single.text, 'chapitre 2');
    await _end(t, c);
  });

  testWidgets('bilan Flow Zone : panneau des repères mis en avant', (t) async {
    final c = await _pump(t, const Size(1280, 920));
    c.addNote(c.selectedCourseId!, 'page 12');
    c.setMode(TimerMode.flow);
    c.startFlow();
    await t.pump();
    await t.tap(find.byTooltip('Arrêter'));
    await t.pump();
    await t.pump();
    expect(find.text('Séance terminée'), findsOneWidget);
    final panel = t.widget<MarkersPanel>(find.byType(MarkersPanel));
    expect(panel.emphasize, isTrue);
    expect(panel.courseId, c.selectedCourseId);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'page 12');
    await _end(t, c);
  }, variant: _desktop);

  testWidgets('fenêtre large : cartes plus larges que la colonne du minuteur, sans toute la largeur', (t) async {
    final c = await _pump(t, const Size(1500, 1000));
    final cards = t.getRect(find.byType(MotivationCards));
    expect(cards.width, closeTo(980, 0.5));
    expect(cards.center.dx, closeTo(750, 0.5));
    final header = t.getRect(find.text('Analyse').first);
    expect(header.left, greaterThanOrEqualTo((1500 - 760) / 2 - 0.5));
    expect(t.takeException(), isNull);
    await _end(t, c);
  });

  group('objectif Flow Zone', () {
    TimerRing ring(WidgetTester t) => t.widget<TimerRing>(find.byType(TimerRing));

    for (final size in const [Size(1280, 920), Size(320, 900)]) {
      testWidgets('$size : bouton à gauche, durée choisie, puis ⋯ → Objectif pendant la séance', (t) async {
        final c = await _pump(t, size, sidebarVisible: false);
        c.setMode(TimerMode.flow);
        await t.pump();
        await t.tap(find.byTooltip('Objectif'));
        await t.pumpAndSettle();
        expect(find.text('Sans objectif'), findsNothing);
        await t.tap(find.text('45 min'));
        await t.pumpAndSettle();
        expect(ring(t).digits, '45:00');
        expect(ring(t).label, 'Objectif 45 min');

        c.startFlow();
        await t.pump();
        expect(ring(t).label, 'Objectif 45 min');
        expect(find.byTooltip('Objectif'), findsNothing); // la place revient à « Arrêter »
        expect(find.byTooltip('Arrêter'), findsOneWidget);
        await t.tap(find.byTooltip("Plus d'actions"));
        await t.pumpAndSettle();
        await t.tap(find.text('Objectif'));
        await t.pumpAndSettle();
        await t.tap(find.text('Sans objectif'));
        await t.pumpAndSettle();
        expect(c.flow.goal, isNull);
        expect(ring(t).label, 'Flow Zone');
        expect(t.takeException(), isNull);
        await _end(t, c);
      });
    }

    testWidgets('jusqu\'à une heure : le sélecteur s\'ouvre et l\'heure est reprise', (t) async {
      final c = await _pump(t, const Size(1280, 920));
      c.setMode(TimerMode.flow);
      await t.pump();
      await t.tap(find.byTooltip('Objectif'));
      await t.pumpAndSettle();
      await t.tap(find.text("Jusqu'à une heure…"));
      await t.pumpAndSettle();
      expect(find.text("Travailler jusqu'à"), findsOneWidget);
      await t.tap(find.text('OK')); // proposé : dans une heure
      await t.pumpAndSettle();
      final u = c.flow.goal!.until!;
      expect(ring(t).label, "Jusqu'à ${_hhmm(u)}");
      expect(u.difference(DateTime.now()).inMinutes, inInclusiveRange(58, 60));
      expect(t.takeException(), isNull);
      await _end(t, c);
    });
  });
}
