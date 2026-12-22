import 'dart:io';

import 'package:etude_timer/ui/widgets/wave.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:etude_timer/ui/widgets/timer_ring.dart';

Widget _host(Widget child, {bool reduce = false}) {
  Widget body = Scaffold(body: Center(child: child));
  if (reduce) {
    body = MediaQuery(
        data: const MediaQueryData(disableAnimations: true), child: body);
  }
  return MaterialApp(theme: buildTheme(Brightness.dark), home: body);
}

TimerRing _ring({
  double size = 300,
  double progress = 0.4,
  RingPhase phase = RingPhase.work,
  String digits = '18:42',
  String label = 'Bloc 2 sur 4',
  bool paused = false,
  VoidCallback? onTap,
}) =>
    TimerRing(size: size, progress: progress, phase: phase, digits: digits, label: label, paused: paused, onTap: onTap);

/// Couleur de l'anneau de progression (le peintre est privé : lu dynamiquement).
Color _ringColor(WidgetTester t) {
  final paint = t.widgetList<CustomPaint>(
          find.descendant(of: find.byType(TimerRing), matching: find.byType(CustomPaint)))
      .firstWhere((p) => p.painter != null);
  return (paint.painter as dynamic).color as Color;
}

void main() {
  testWidgets('affiche chiffres et libellé', (t) async {
    await t.pumpWidget(_host(_ring()));
    expect(find.text('18:42'), findsOneWidget);
    expect(find.text('Bloc 2 sur 4'), findsOneWidget);
  });

  testWidgets('onTap est appelé', (t) async {
    var n = 0;
    await t.pumpWidget(_host(_ring(onTap: () => n++)));
    await t.tap(find.text('18:42'));
    expect(n, 1);
  });

  // Sobriété : aucune animation continue, sinon pumpAndSettle dépasserait son délai.
  for (final reduce in [false, true]) {
    testWidgets('dépassement : rien d\'animé (reduce: $reduce)', (t) async {
      await t.pumpWidget(_host(_ring(phase: RingPhase.overtime), reduce: reduce));
      await t.pumpAndSettle();
      expect(t.binding.hasScheduledFrame, isFalse);
    });
  }

  // Les temps longs restent dans l'anneau, même au plus petit.
  for (final digits in ['1:18:42', '+1:02:14', '+03:12', '18:42']) {
    for (final size in [144.0, 208.0, 376.0]) {
      testWidgets('$digits à $size : dans l\'anneau, sans débordement', (t) async {
        await t.pumpWidget(_host(_ring(
            size: size, digits: digits, phase: RingPhase.flow, label: 'Objectif atteint, le temps continue · en pause')));
        expect(t.takeException(), isNull);
        final ring = t.getRect(find.byType(TimerRing));
        final text = t.getRect(find.text(digits));
        // Le trou de l'anneau fait 239 sur 300 ; les chiffres en prennent 212 au plus.
        expect(text.width, lessThanOrEqualTo(212 / 300 * size + 0.5));
        expect(ring.contains(text.topLeft) && ring.contains(text.bottomRight), isTrue);
      });
    }
  }

  testWidgets('le « : » ne bouge pas quand les secondes changent', (t) async {
    // Vraie police : avec celle des tests, tous les chiffres ont la même largeur.
    final font = FontLoader(kAppFont)
      ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/Onest.ttf').readAsBytesSync())));
    await font.load();
    double colon(String s) {
      final box = t.renderObject<RenderParagraph>(find.descendant(of: find.text(s), matching: find.byType(RichText)));
      final i = s.lastIndexOf(':');
      return box.localToGlobal(box.getOffsetForCaret(TextPosition(offset: i), Rect.zero)).dx;
    }

    final seen = <double>{};
    for (final s in ['18:42', '18:41', '11:11', '10:00']) {
      await t.pumpWidget(_host(_ring(digits: s)));
      seen.add((colon(s) * 10).round() / 10);
    }
    expect(seen, hasLength(1));
  });

  testWidgets('anneau touchable exposé comme bouton', (t) async {
    final h = t.ensureSemantics();
    await t.pumpWidget(_host(_ring(onTap: () {})));
    expect(t.getSemantics(find.byType(TimerRing)), matchesSemantics(isButton: true, hasTapAction: true));
    h.dispose();
  });

  testWidgets('couleur de la phase', (t) async {
    const g = GaletColors.dark;
    for (final (phase, color) in [
      (RingPhase.work, g.braise),
      (RingPhase.flow, g.braise),
      (RingPhase.overtime, g.overtime),
      (RingPhase.pause, g.petale),
    ]) {
      await t.pumpWidget(_host(_ring(phase: phase)));
      expect(_ringColor(t), color);
    }
  });

  // En pause, rien ne tourne : la braise (« un minuteur tourne ») disparaît.
  for (final phase in RingPhase.values) {
    testWidgets('en pause ($phase) : anneau muted', (t) async {
      await t.pumpWidget(_host(_ring(phase: phase, paused: true)));
      expect(_ringColor(t), GaletColors.dark.muted);
    });
  }

  group('wavePath', () {
    Path wave(double turn) => wavePath(center: Offset.zero, radius: 100, amplitude: 5, turn: turn);

    test('0 : vide', () => expect(wave(0).computeMetrics(), isEmpty));

    test('un quart de tour : du haut vers la droite', () {
      final m = wave(0.25).computeMetrics().single;
      final a = m.getTangentForOffset(0)!.position, b = m.getTangentForOffset(m.length)!.position;
      expect(a.dx, closeTo(0, 0.01));
      expect(a.dy, closeTo(-105, 0.01)); // une bosse en haut
      expect(b.dy, closeTo(0, 0.01));
      expect(b.dx, inInclusiveRange(95, 105));
      expect(m.isClosed, isFalse);
    });

    test('tour complet : fermé, entre 95 et 105 du centre', () {
      final m = wave(1).computeMetrics().single;
      expect(m.isClosed, isTrue);
      for (var d = 0.0; d < m.length; d += 7) {
        expect(m.getTangentForOffset(d)!.position.distance, inInclusiveRange(94.5, 105.01));
      }
    });
  });
}
