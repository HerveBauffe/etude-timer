import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:etude_timer/ui/widgets/timer_disc.dart';

Widget _host(Widget child, {bool reduce = false}) {
  Widget body = Scaffold(body: Center(child: child));
  if (reduce) {
    body = MediaQuery(
        data: const MediaQueryData(disableAnimations: true), child: body);
  }
  return MaterialApp(theme: buildTheme(Brightness.dark), home: body);
}

TimerDisc _disc({
  double size = 420,
  DiscPhase phase = DiscPhase.work,
  bool showPlanets = true,
  bool paused = false,
  VoidCallback? onTap,
}) =>
    TimerDisc(
      size: size,
      progress: 0.4,
      phase: phase,
      digits: '18:42',
      label: 'Bloc 2 sur 4',
      startPlanet: '14:05',
      endPlanet: '14:30',
      showPlanets: showPlanets,
      paused: paused,
      onTap: onTap,
    );

/// Couleur de l'anneau de progression (le peintre est privé : lu dynamiquement).
Color _ringColor(WidgetTester t) {
  final paint = t.widgetList<CustomPaint>(
          find.descendant(of: find.byType(TimerDisc), matching: find.byType(CustomPaint)))
      .firstWhere((p) => p.painter != null);
  return (paint.painter as dynamic).color as Color;
}

void main() {
  testWidgets('affiche chiffres, libellé et planètes', (t) async {
    await t.pumpWidget(_host(_disc()));
    expect(find.text('18:42'), findsOneWidget);
    expect(find.text('Bloc 2 sur 4'), findsOneWidget);
    expect(find.text('14:05'), findsOneWidget);
    expect(find.text('14:30'), findsOneWidget);
  });

  testWidgets('showPlanets false masque les planètes', (t) async {
    await t.pumpWidget(_host(_disc(showPlanets: false)));
    expect(find.text('14:05'), findsNothing);
    expect(find.text('14:30'), findsNothing);
  });

  testWidgets('taille 200 sans débordement', (t) async {
    await t.pumpWidget(_host(_disc(size: 200)));
    expect(t.takeException(), isNull);
    expect(find.text('18:42'), findsOneWidget);
  });

  testWidgets('onTap est appelé', (t) async {
    var n = 0;
    await t.pumpWidget(_host(_disc(onTap: () => n++)));
    await t.tap(find.text('18:42'));
    expect(n, 1);
  });

  // Sobriété : le halo est fixe, aucune animation continue (même animations
  // activées), sinon pumpAndSettle dépasserait son délai.
  for (final reduce in [false, true]) {
    testWidgets('dépassement : halo fixe, rien d\'animé (reduce: $reduce)',
        (t) async {
      await t.pumpWidget(
          _host(_disc(phase: DiscPhase.overtime), reduce: reduce));
      expect(find.byKey(const ValueKey('disc-halo')), findsOneWidget);
      await t.pumpAndSettle();
      expect(t.binding.hasScheduledFrame, isFalse);
      expect(find.text('18:42'), findsOneWidget);
    });
  }

  testWidgets('chiffres longs à 160 px sans débordement', (t) async {
    await t.pumpWidget(_host(const TimerDisc(
      size: 160,
      progress: 0.2,
      phase: DiscPhase.flow,
      digits: '1:18:42',
      label: 'Objectif atteint, le temps continue',
    )));
    expect(t.takeException(), isNull);
    // Les chiffres restent dans 85 % du disque intérieur (300 px pour 420).
    final w = t.getRect(find.text('1:18:42')).width;
    expect(w, lessThanOrEqualTo(300 * 160 / 420 * 0.85 + 0.5));
  });

  testWidgets('planète « prête » sans tasse', (t) async {
    await t.pumpWidget(_host(const TimerDisc(
      size: 420,
      progress: 1,
      phase: DiscPhase.overtime,
      digits: '+03:12',
      label: 'Objectif atteint, le temps continue',
      startPlanet: '14:05',
      endPlanet: 'prête',
    )));
    expect(find.text('prête'), findsOneWidget);
    expect(find.byIcon(Icons.coffee_outlined), findsNothing);
  });

  testWidgets('disque touchable exposé comme bouton', (t) async {
    final h = t.ensureSemantics();
    await t.pumpWidget(_host(_disc(onTap: () {})));
    expect(
        t.getSemantics(find.byType(TimerDisc)),
        matchesSemantics(isButton: true, hasTapAction: true));
    h.dispose();
  });

  testWidgets('en marche : anneau braise, halo en dépassement', (t) async {
    await t.pumpWidget(_host(_disc(phase: DiscPhase.overtime)));
    expect(_ringColor(t), GaletColors.dark.braise);
    expect(find.byKey(const ValueKey('disc-halo')), findsOneWidget);
  });

  // En pause, rien ne tourne : la braise (« un minuteur tourne ») disparaît.
  for (final phase in DiscPhase.values) {
    testWidgets('en pause ($phase) : anneau muted, pas de halo', (t) async {
      await t.pumpWidget(_host(_disc(phase: phase, paused: true)));
      expect(_ringColor(t), GaletColors.dark.muted);
      expect(find.byKey(const ValueKey('disc-halo')), findsNothing);
      // Aucune animation en cours : pumpAndSettle termine sans délai dépassé.
      await t.pumpAndSettle();
    });
  }
}
