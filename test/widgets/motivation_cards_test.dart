import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/ui/controller.dart';
import 'package:etude_timer/ui/fr_localizations.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:etude_timer/ui/widgets/motivation_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

Future<(AppController, Device)> _pump(WidgetTester t, {bool withData = true, bool exam = false, bool compact = false,
    DateTime? at, double? height, double? width, void Function(Device d, Course a, Course b)? setup}) async {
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
        builder: (_, __) => Center(
          child: SizedBox(
            width: width ?? double.infinity,
            height: height ?? (compact ? 112 : 128),
            child: MotivationCards(c: c, compact: compact),
          ),
        ),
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
  group('carte du jour', () {
    testWidgets('révision prévue : remplissage et ▶ sélectionne le cours', (t) async {
      final (c, d) = await _pump(t, setup: (d, _, b) {
        d.store.addPlan(kind: PlanKind.revision, title: 'Chapitre 3', courseId: b.id, date: '2026-12-01', estimatedMinutes: 60);
      });
      final today = find.byKey(const ValueKey('card-today'));
      expect(find.descendant(of: today, matching: find.text('Chapitre 3')), findsOneWidget);
      expect(find.descendant(of: today, matching: find.text('30 min sur 1 h')), findsOneWidget);
      await t.tap(find.byTooltip('Réviser Algèbre'));
      await t.pump();
      final b = d.store.data.courses.firstWhere((x) => x.name == 'Algèbre');
      expect(c.selectedCourseId, b.id);
      await _end(t, c);
    });

    testWidgets('deux révisions : +1', (t) async {
      final (c, _) = await _pump(t, setup: (d, a, b) {
        d.store.addPlan(kind: PlanKind.revision, title: 'R1', courseId: b.id, date: '2026-12-01');
        d.store.addPlan(kind: PlanKind.revision, title: 'R2', courseId: a.id, date: '2026-12-01');
      });
      expect(find.text('+1'), findsOneWidget);
      await _end(t, c);
    });

    testWidgets('sans révision : temps du jour et Planifier', (t) async {
      final (c, _) = await _pump(t);
      final today = find.byKey(const ValueKey('card-today'));
      expect(find.descendant(of: today, matching: find.text("Rien de prévu aujourd'hui")), findsOneWidget);
      expect(find.descendant(of: today, matching: find.text('Algèbre')), findsOneWidget);
      expect(find.descendant(of: today, matching: find.text('30 min')), findsOneWidget);
      await t.tap(find.text('Planifier'));
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      await _end(t, c);
    });

    testWidgets('▶ désactivé pendant une session', (t) async {
      final (c, d) = await _pump(t, setup: (d, _, b) {
        d.store.addPlan(kind: PlanKind.revision, title: 'R', courseId: b.id, date: '2026-12-01');
      });
      final a = d.store.data.courses.firstWhere((x) => x.name == 'Analyse');
      c.selectCourse(a.id);
      c.startPomodoro();
      await t.pump();
      final ink = t.widget<InkWell>(find.descendant(of: find.byTooltip('Réviser Algèbre'), matching: find.byType(InkWell)));
      expect(ink.onTap, isNull);
      await _end(t, c);
    });
  });

  group('carte semaine', () {
    testWidgets('galets du jour et vrai nombre', (t) async {
      final (c, _) = await _pump(t);
      final week = find.byKey(const ValueKey('card-week'));
      expect(find.descendant(of: week, matching: find.text('1 galet')), findsOneWidget);
      expect(find.descendant(of: week, matching: find.textContaining('Encore 4 blocs pour tenir tes 10 h')), findsOneWidget);
      expect(find.descendant(of: week, matching: find.textContaining('Semaine : 3 sur 24')), findsOneWidget);
      await _end(t, c);
    });

    testWidgets('en retard : texte non plafonné', (t) async {
      final (c, _) = await _pump(t, withData: false, setup: (d, _, __) {
        d.store.updateSettings((s) => s.weeklyGoalMinutes = 1200);
      });
      expect(find.textContaining('Encore 14 blocs'), findsOneWidget);
      expect(find.text('0 galet'), findsOneWidget);
      await _end(t, c);
    });

    testWidgets('dans le rythme : un de plus', (t) async {
      final (c, _) = await _pump(t, withData: false, at: DateTime(2026, 12, 7, 10), setup: (d, a, _) {
        d.store.addSession(courseId: a.id, start: DateTime(2026, 12, 7, 8), end: DateTime(2026, 12, 7, 18, 30));
      });
      expect(find.textContaining('Dans le rythme.\nUn de plus ?'), findsOneWidget);
      await _end(t, c);
    });

    // Série de 6 jours avant aujourd'hui (1 h 30 par jour), 30 min aujourd'hui.
    void streakDays(Device d, Course a) {
      for (var day = 25; day <= 30; day++) {
        d.store.addSession(courseId: a.id, start: DateTime(2026, 11, day, 8), end: DateTime(2026, 11, day, 9, 30));
      }
    }

    Icon flame(WidgetTester t) => t.widget<Icon>(
        find.descendant(of: find.byKey(const ValueKey('card-week')), matching: find.byIcon(Icons.local_fire_department_rounded)));

    testWidgets('série : flamme en couleur une fois le minimum du jour atteint, pas de ✓', (t) async {
      final (c, _) = await _pump(t, setup: (d, a, _) {
        streakDays(d, a);
        d.store.updateSettings((s) => s.streakMinMinutes = 30);
      });
      final g = GaletColors.of(t.element(find.byKey(const ValueKey('card-week'))));
      expect(flame(t).color, g.petaleText);
      expect(find.text('7 j'), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsNothing);
      await _end(t, c);
    });

    testWidgets('série : flamme grise tant que le minimum du jour manque', (t) async {
      final (c, _) = await _pump(t, setup: (d, a, _) {
        streakDays(d, a);
        d.store.updateSettings((s) => s.streakMinMinutes = 60);
      });
      final g = GaletColors.of(t.element(find.byKey(const ValueKey('card-week'))));
      expect(flame(t).color, g.muted);
      expect(find.byTooltip("Série : 6 jours d'affilée. Minimum du jour : encore 30 min"), findsOneWidget);
      await _end(t, c);
    });

    testWidgets('carte étroite : le compte des galets n\'est jamais coupé', (t) async {
      final (c, _) = await _pump(t, width: 520, setup: (d, a, _) => streakDays(d, a));
      final count = find.descendant(of: find.byKey(const ValueKey('card-week')), matching: find.text('1 galet'));
      expect(count, findsOneWidget);
      final para = t.renderObject<RenderParagraph>(find.descendant(of: count, matching: find.byType(RichText)));
      expect(para.didExceedMaxLines, isFalse);
      expect(t.takeException(), isNull);
      await _end(t, c);
    });

    testWidgets('un seul bloc : singulier', (t) async {
      final (c, _) = await _pump(t, withData: false, setup: (d, a, _) {
        d.store.addSession(courseId: a.id, start: DateTime(2026, 12, 1, 10), end: DateTime(2026, 12, 1, 10, 25));
        d.store.updateSettings((s) => s.weeklyGoalMinutes = 175); // cible 50 min, 25 min faites
      });
      expect(find.textContaining('Encore 1 bloc pour'), findsOneWidget);
      expect(find.textContaining('1 blocs'), findsNothing);
      await _end(t, c);
    });
  });

  group('carte examen', () {
    testWidgets('jours restants, nom, progression ; absente sans examen', (t) async {
      final (c, _) = await _pump(t, exam: true);
      final exam = find.byKey(const ValueKey('card-exam'));
      expect(find.descendant(of: exam, matching: find.text('12 jours')), findsOneWidget);
      expect(find.descendant(of: exam, matching: find.text('Examen')), findsOneWidget);
      expect(find.descendant(of: exam, matching: find.textContaining('/ 8 h')), findsOneWidget);
      await _end(t, c);
      final (c2, _) = await _pump(t);
      expect(find.byKey(const ValueKey('card-exam')), findsNothing);
      expect(find.byKey(const ValueKey('card-today')), findsOneWidget);
      expect(find.byKey(const ValueKey('card-week')), findsOneWidget);
      await _end(t, c2);
    });

    testWidgets('sans révision du jour, ▶ de l\'examen sélectionne son cours', (t) async {
      final (c, d) = await _pump(t, exam: true);
      await t.tap(find.descendant(of: find.byKey(const ValueKey('card-exam')), matching: find.byTooltip('Réviser Algèbre')));
      await t.pump();
      expect(c.selectedCourseId, d.store.data.courses.firstWhere((x) => x.name == 'Algèbre').id);
      await _end(t, c);
    });

    testWidgets('aujourd\'hui, demain, sans minutes planifiées', (t) async {
      final (c, _) = await _pump(t, withData: false, setup: (d, _, b) {
        d.store.addPlan(kind: PlanKind.exam, title: 'E', courseId: b.id, date: '2026-12-01');
        d.store.addSession(courseId: b.id, start: DateTime(2026, 12, 1, 10), end: DateTime(2026, 12, 1, 11, 30));
      });
      expect(find.text("aujourd'hui"), findsOneWidget);
      expect(find.text('1 h 30 révisées'), findsOneWidget);
      await _end(t, c);
      final (c2, _) = await _pump(t, withData: false, setup: (d, _, b) {
        d.store.addPlan(kind: PlanKind.exam, title: 'E', courseId: b.id, date: '2026-12-02');
      });
      expect(find.text('demain'), findsOneWidget);
      await _end(t, c2);
    });
  });

  testWidgets('téléphone : liste horizontale, ordre jour, semaine, examen', (t) async {
    final (c, _) = await _pump(t, exam: true, compact: true);
    expect(find.byType(ListView), findsOneWidget);
    double x(String k) => t.getTopLeft(find.byKey(ValueKey(k))).dx;
    expect(x('card-today'), lessThan(x('card-week')));
    await t.drag(find.byType(ListView), const Offset(-400, 0));
    await t.pump();
    expect(x('card-week'), lessThan(x('card-exam')));
    await _end(t, c);
  });

  for (final (h, compact) in const [(128.0, false), (166.0, false), (112.0, true)]) {
    testWidgets('rangée de $h (${compact ? 'téléphone' : 'bureau'}) : aucun débordement', (t) async {
      final (c, _) = await _pump(t, exam: true, compact: compact, height: h, setup: (d, _, b) {
        d.store.addPlan(kind: PlanKind.revision, title: 'Un titre de révision assez long', courseId: b.id, date: '2026-12-01', estimatedMinutes: 90);
      });
      expect(t.takeException(), isNull);
      // Plus d'étiquettes en capitales, même dans les cartes hautes.
      expect(find.text("AUJOURD'HUI"), findsNothing);
      expect(find.text('PROCHAIN EXAMEN'), findsNothing);
      // Le titre long passe sur deux lignes au lieu d'être coupé à la première.
      final title = t.widget<Text>(find.text('Un titre de révision assez long'));
      expect(title.maxLines, 2);
      await _end(t, c);
    });
  }

  testWidgets('données vides : sans exception', (t) async {
    final (c, _) = await _pump(t, withData: false);
    expect(find.text('0 galet'), findsOneWidget);
    expect(find.text("Rien de prévu aujourd'hui"), findsOneWidget);
    expect(t.takeException(), isNull);
    await _end(t, c);
  });

  for (final w in const [520.0, 545.0, 600.0]) {
    testWidgets('bureau étroit ($w) : série, examen, rien de prévu, aucun débordement', (t) async {
      final (c, _) = await _pump(t, exam: true, width: w, setup: (d, a, _) {
        for (var day = 25; day <= 30; day++) {
          d.store.addSession(courseId: a.id, start: DateTime(2026, 11, day, 8), end: DateTime(2026, 11, day, 9, 30));
        }
      });
      expect(t.takeException(), isNull);
      expect(find.byTooltip('Planifier une révision'), findsOneWidget);
      await _end(t, c);
    });
  }

  group('tas de galets', () {
    for (final size in const [Size(52, 96), Size(66, 96), Size(84, 118)]) {
      for (var n = 1; n <= 14; n++) {
        test('$n galets dans ${size.width.toInt()}×${size.height.toInt()} : aucun ne chevauche un autre, tous dans la case', () {
          final rects = pebbleRects(n, size);
          expect(rects, hasLength(n));
          for (var a = 0; a < n; a++) {
            // Tant que les galets tiennent à l'échelle minimale, ils restent dans la case.
            expect(rects[a].left, greaterThanOrEqualTo(-0.01));
            expect(rects[a].right, lessThanOrEqualTo(size.width + 0.01));
            for (var b = a + 1; b < n; b++) {
              // Galets vus comme des ellipses de même taille : elles ne se chevauchent pas si la
              // distance des centres, rapportée aux demi-axes, vaut au moins 2.
              final ra = rects[a].width / 2, rb = rects[a].height / 2;
              final d = rects[a].center - rects[b].center;
              final dist2 = (d.dx / ra) * (d.dx / ra) + (d.dy / rb) * (d.dy / rb);
              expect(dist2, greaterThanOrEqualTo(4 - 0.01), reason: 'galets $a et $b se chevauchent');
            }
          }
        });
      }
    }
  });
}
