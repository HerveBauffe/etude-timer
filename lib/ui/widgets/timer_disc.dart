import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Phase affichée par le galet : détermine la couleur de l'anneau.
enum DiscPhase { work, overtime, pause, flow }

/// Galet du minuteur : disque clair dans un anneau de progression, deux
/// « planètes » sur l'anneau et un halo fixe en dépassement.
/// Toutes les dimensions sont exprimées pour une référence de 420 px.
///
/// Sobriété : le disque est reconstruit une fois par seconde, rien d'autre ne
/// bouge. Le halo est fixe (une pulsation forcerait 60 images/s avec un flou
/// et un calque d'opacité), et les ombres floues, qui ne changent pas, sont
/// isolées dans leurs propres calques ([RepaintBoundary]) pour ne pas être
/// redessinées à chaque seconde, pas plus que le reste de l'écran.
class TimerDisc extends StatelessWidget {
  final double size;
  final double progress;
  final DiscPhase phase;
  final String digits;
  final String label;
  final String? startPlanet;
  final String? endPlanet;
  final bool showPlanets;

  /// Minuteur en pause : rien ne tourne, donc ni braise ni halo (anneau `muted`).
  final bool paused;
  final VoidCallback? onTap;
  final String? semanticsLabel;

  const TimerDisc({
    super.key,
    required this.size,
    required this.progress,
    required this.phase,
    required this.digits,
    required this.label,
    this.startPlanet,
    this.endPlanet,
    this.showPlanets = true,
    this.paused = false,
    this.onTap,
    this.semanticsLabel,
  });

  bool get _overtime => phase == DiscPhase.overtime;

  /// Le halo n'existe qu'en dépassement, minuteur en marche.
  bool get _halo => _overtime && !paused;

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final s = size / 420;
    final ringColor = paused ? g.muted : (phase == DiscPhase.pause ? g.petale : g.braise);
    final ringProgress = _overtime ? 1.0 : progress.clamp(0.0, 1.0);
    final digitSize = digits.length > 5 ? 70.0 : 86.0;

    Widget planet(String text, double angleDeg, {bool cup = false}) {
      final a = angleDeg * math.pi / 180;
      final cx = (210 + 178 * math.cos(a)) * s;
      final cy = (210 + 178 * math.sin(a)) * s;
      final d = 80 * s;
      return Positioned(
        left: cx - d / 2,
        top: cy - d / 2,
        width: d,
        height: d,
        child: Semantics(
          label: text,
          excludeSemantics: true,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: g.raised.withValues(alpha: 0.92),
              border: Border.all(
                  color: g.ink.withValues(alpha: 0.12), width: 1),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (cup)
                  Icon(Icons.coffee_outlined,
                      size: 16 * s, color: g.petaleText),
                Text(text,
                    style: TextStyle(
                        fontSize: 13 * s,
                        color: g.ink,
                        fontFeatures: tabularFigures)),
              ],
            ),
          ),
        ),
      );
    }

    final body = RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (_halo)
              Positioned.fill(
                key: const ValueKey('disc-halo'),
                child: RepaintBoundary(
                  child: Center(
                    child: Container(
                      width: 388 * s,
                      height: 388 * s,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                              color: g.braise.withValues(alpha: 0.24),
                              blurRadius: 61 * s,
                              spreadRadius: 18 * s),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _RingPainter(
                    scale: s,
                    progress: ringProgress,
                    color: ringColor,
                    track: g.track,
                  ),
                ),
              ),
            ),
            // Disque et son ombre : fixes, dans leur propre calque.
            Center(
              child: RepaintBoundary(
                child: Container(
                  width: 300 * s,
                  height: 300 * s,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: g.disc,
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 60 * s,
                          offset: Offset(0, 24 * s)),
                    ],
                  ),
                ),
              ),
            ),
            Center(
              child: SizedBox(
                width: 300 * s,
                height: 300 * s,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Semantics(
                      label: semanticsLabel ?? digits,
                      excludeSemantics: true,
                      // Réduit les chiffres longs (« 1:18:42 ») pour qu'ils tiennent dans le disque.
                      child: SizedBox(
                        width: 300 * s * 0.85,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(digits,
                              maxLines: 1,
                              style: timerDigitsStyle(context,
                                  size: digitSize * s)),
                        ),
                      ),
                    ),
                    SizedBox(height: 6 * s),
                    SizedBox(
                      width: 300 * s * 0.85,
                      child: Text(label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 15 * s, color: g.discLabel)),
                    ),
                  ],
                ),
              ),
            ),
            if (showPlanets && startPlanet != null)
              planet(startPlanet!, -45),
            if (showPlanets && endPlanet != null)
              // En dépassement (« prête »), la pause n'est pas encore lancée : pas de tasse.
              planet(endPlanet!, 135, cup: endPlanet != 'prête'),
          ],
        ),
      ),
    );

    if (onTap == null) return body;
    return Semantics(
      button: true,
      child: GestureDetector(
          behavior: HitTestBehavior.opaque, onTap: onTap, child: body),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double scale, progress;
  final Color color, track;

  _RingPainter({
    required this.scale,
    required this.progress,
    required this.color,
    required this.track,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
        center: size.center(Offset.zero), radius: 178 * scale);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14 * scale
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint);
    if (progress > 0) {
      paint.color = color;
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, paint);
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.scale != scale ||
      o.progress != progress ||
      o.color != color ||
      o.track != track;
}
