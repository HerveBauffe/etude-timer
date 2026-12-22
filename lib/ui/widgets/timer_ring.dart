import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'wave.dart';

/// Phase affichée par l'anneau : elle en donne la couleur (et celle du bouton principal).
enum RingPhase {
  work,
  overtime,
  pause,
  flow;

  /// Couleur de la phase, et couleur du texte posé dessus.
  (Color, Color) colors(GaletColors g) => switch (this) {
        RingPhase.pause => (g.petale, g.onPetale),
        RingPhase.overtime => (g.overtime, g.onOvertime),
        _ => (g.braise, g.onBraise),
      };
}

/// Anneau du minuteur : la part écoulée ondule, le reste est un arc lisse ; en dépassement, toute
/// l'onde se ferme. Au centre, les chiffres et le libellé.
///
/// Sobriété : l'anneau est reconstruit une fois par seconde, rien d'autre ne bouge (l'onde est fixe,
/// ni ombre ni flou) ; [RepaintBoundary] évite de redessiner le reste de l'écran avec lui.
class TimerRing extends StatelessWidget {
  final double size;
  final double progress;
  final RingPhase phase;
  final String digits;
  final String label;

  /// Minuteur en pause : rien ne tourne, l'anneau est `muted`.
  final bool paused;
  final VoidCallback? onTap;
  final String? semanticsLabel;

  const TimerRing({
    super.key,
    required this.size,
    required this.progress,
    required this.phase,
    required this.digits,
    required this.label,
    this.paused = false,
    this.onTap,
    this.semanticsLabel,
  });

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final s = size / kRingDesignSize;
    final color = paused ? g.muted : phase.colors(g).$1;

    final body = RepaintBoundary(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _RingPainter(
            progress: phase == RingPhase.overtime ? 1 : progress.clamp(0.0, 1.0).toDouble(),
            color: color,
            track: g.track,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Semantics(
                label: semanticsLabel ?? digits,
                excludeSemantics: true,
                child: _Digits(digits, width: 212 * s, style: timerDigitsStyle(context, size: 74 * s)),
              ),
              SizedBox(height: 6 * s),
              SizedBox(
                width: 190 * s,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: size >= 180 ? math.max(12, 15 * s) : 15 * s,
                    height: 1.25,
                    fontWeight: FontWeight.w600,
                    color: g.readable(color),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (onTap == null) return body;
    return Semantics(
      button: true,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: body),
    );
  }
}

/// Les cotes de l'anneau sont données pour cette taille.
const double kRingDesignSize = 300;

/// Chiffres du minuteur. Les chiffres d'Onest n'ont pas tous la même largeur (et leur variante à
/// largeur fixe isole les 1) : le dernier « : » reste donc à la place qu'il aurait avec des zéros,
/// pour que l'affichage ne tremble pas à chaque seconde. Rétrécis s'ils dépassent [width].
class _Digits extends StatelessWidget {
  final String text;
  final double width;
  final TextStyle style;
  const _Digits(this.text, {required this.width, required this.style});

  @override
  Widget build(BuildContext context) {
    TextPainter lay(String s, TextStyle st) =>
        TextPainter(text: TextSpan(text: s, style: st), textDirection: TextDirection.ltr, maxLines: 1)..layout();
    final zeros = text.replaceAll(RegExp('[0-9]'), '0');
    var st = DefaultTextStyle.of(context).style.merge(style);
    var ref = lay(zeros, st);
    if (ref.width > width) {
      final k = width / ref.width;
      st = st.copyWith(fontSize: st.fontSize! * k, letterSpacing: st.letterSpacing! * k);
      ref.dispose();
      ref = lay(zeros, st);
    }
    final own = lay(text, st);
    double colon(TextPainter p) =>
        p.getOffsetForCaret(TextPosition(offset: math.max(0, text.lastIndexOf(':'))), Rect.zero).dx;
    final left = (width - ref.width) / 2 + colon(ref) - colon(own);
    final height = own.height;
    ref.dispose();
    own.dispose();
    return SizedBox(
      width: width,
      height: height,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: left,
          child: Text(text, maxLines: 1, softWrap: false, textScaler: TextScaler.noScaling, style: st),
        ),
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color, track;
  _RingPainter({required this.progress, required this.color, required this.track});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / kRingDesignSize;
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // Reste à faire : arc lisse, séparé de l'onde par un petit jour de chaque côté.
    if (progress < 1) {
      paint
        ..color = track
        ..strokeWidth = 13 * s;
      if (progress == 0) {
        canvas.drawCircle(center, 134 * s, paint);
      } else {
        const gap = 9 / 360;
        final sweep = 1 - progress - 2 * gap;
        if (sweep > 0) {
          canvas.drawArc(Rect.fromCircle(center: center, radius: 134 * s),
              -math.pi / 2 + 2 * math.pi * (progress + gap), 2 * math.pi * sweep, false, paint);
        }
      }
    }
    if (progress > 0) {
      paint
        ..color = color
        ..strokeWidth = 15 * s;
      canvas.drawPath(wavePath(center: center, radius: 134 * s, amplitude: 7 * s, turn: progress), paint);
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.progress != progress || o.color != color || o.track != track;
}
