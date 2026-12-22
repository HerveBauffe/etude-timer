import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Ondulation autour d'un cercle : [lobes] bosses de ± [amplitude] autour de [radius], à partir du
/// haut et dans le sens horaire, sur [turn] tour (1 = contour fermé).
Path wavePath({
  required Offset center,
  required double radius,
  required double amplitude,
  double turn = 1,
  int lobes = 10,
}) {
  final path = Path();
  final t = turn.clamp(0.0, 1.0);
  if (t == 0) return path;
  // Un point tous les 2 degrés : l'œil ne distingue pas les segments.
  final n = math.max(2, (180 * t).ceil());
  for (var i = 0; i <= n; i++) {
    final a = 2 * math.pi * t * i / n;
    final r = radius + amplitude * math.cos(lobes * a);
    final x = center.dx + r * math.sin(a), y = center.dy - r * math.cos(a);
    i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
  }
  if (t == 1) path.close();
  return path;
}

/// Forme festonnée (boutons ▶ des cartes).
class ScallopBorder extends ShapeBorder {
  const ScallopBorder();

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final r = rect.shortestSide / 2;
    return wavePath(center: rect.center, radius: r * 0.93, amplitude: r * 0.07);
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => getOuterPath(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => this;
}

/// Barre de progression aux bouts ronds.
class RoundBar extends StatelessWidget {
  final double value, height;
  final Color color, track;
  const RoundBar({super.key, required this.value, required this.color, required this.track, this.height = 7});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: LinearProgressIndicator(
          value: value.isFinite ? value.clamp(0.0, 1.0) : 0,
          minHeight: height,
          color: color,
          backgroundColor: track,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      );
}
