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
      onTap: onTap,
    );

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

  testWidgets('dépassement avec animations désactivées se stabilise',
      (t) async {
    await t.pumpWidget(
        _host(_disc(phase: DiscPhase.overtime), reduce: true));
    await t.pumpAndSettle();
    expect(find.text('18:42'), findsOneWidget);
  });
}
