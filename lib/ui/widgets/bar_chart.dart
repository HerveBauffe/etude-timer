import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/formatting.dart';
import '../../core/stats.dart';
import '../../core/util.dart';
import '../layout.dart';
import '../theme.dart';

/// Histogramme « minutes étudiées par jour » dessiné à la main (aucune dépendance).
///
/// Une barre par point ; avec [weekly], chaque point est une semaine (moyenne par jour, voir
/// `weeklyAverages`). Les bords des barres sont alignés sur les pixels pour rester nets.
class MinutesBarChart extends StatefulWidget {
  final List<DayPoint> points;
  final bool weekly;
  final double height;
  const MinutesBarChart({super.key, required this.points, this.weekly = false, this.height = 220});

  @override
  State<MinutesBarChart> createState() => _MinutesBarChartState();
}

class _MinutesBarChartState extends State<MinutesBarChart> {
  int? _hoverIndex;
  static const EdgeInsets pad = EdgeInsets.fromLTRB(40, 16, 16, 26);

  @override
  void didUpdateWidget(MinutesBarChart old) {
    super.didUpdateWidget(old);
    // Changement de période : l'index survolé ne correspond plus à la même barre.
    if (old.points.length != widget.points.length || old.weekly != widget.weekly) _hoverIndex = null;
  }

  /// Haut de l'axe : multiple de 20 jusqu'à 120 min, puis de 60, pour 4 graduations entières.
  int _niceMax() {
    final m = widget.points.fold<int>(20, (a, p) => p.minutes > a ? p.minutes : a);
    return m <= 120 ? (m / 20).ceil() * 20 : (m / 60).ceil() * 60;
  }

  String _hint() => isMobilePlatform ? 'Touche une barre pour voir le détail' : 'Survole une barre pour voir le détail';

  String _label(DayPoint p) {
    final d = parseDateKey(p.date);
    if (d == null) return _hint();
    final day = '${d.day} ${monthsFrShort[d.month - 1]} ${d.year}';
    final time = formatMinutesLabel(p.minutes * 60);
    return widget.weekly ? 'Semaine du $day — moy. $time par jour' : '$day — $time';
  }

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final pts = widget.points;
    if (pts.isEmpty) {
      return const SizedBox(height: 80, child: Center(child: Text('Pas encore de données pour cette période.')));
    }
    final hi = _hoverIndex;
    final hover = hi != null && hi < pts.length ? pts[hi] : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 20,
          child: Text(
            hover == null ? _hint() : _label(hover),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: g.muted),
          ),
        ),
        LayoutBuilder(builder: (context, c) {
          void pick(Offset pos) {
            final innerW = c.maxWidth - pad.left - pad.right;
            if (innerW <= 0) return;
            final f = ((pos.dx - pad.left) / innerW).clamp(0.0, 0.999999);
            final i = (f * pts.length).floor();
            if (i != _hoverIndex) setState(() => _hoverIndex = i);
          }

          return MouseRegion(
            onExit: (_) => setState(() => _hoverIndex = null),
            onHover: (e) => pick(e.localPosition),
            child: GestureDetector(
              onTapDown: (d) => pick(d.localPosition),
              onHorizontalDragUpdate: (d) => pick(d.localPosition),
              child: CustomPaint(
                size: Size(c.maxWidth, widget.height),
                painter: _BarPainter(
                  points: pts,
                  niceMax: _niceMax(),
                  hoverIndex: hover == null ? null : hi,
                  bar: g.chart,
                  grid: g.track,
                  labelStyle: TextStyle(fontFamily: kAppFont, fontSize: 12, color: g.muted),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _BarPainter extends CustomPainter {
  final List<DayPoint> points;
  final int niceMax;
  final int? hoverIndex;
  final Color bar;
  final Color grid;
  final TextStyle labelStyle;

  _BarPainter({
    required this.points,
    required this.niceMax,
    required this.hoverIndex,
    required this.bar,
    required this.grid,
    required this.labelStyle,
  });

  /// Écrit [s] ; [after] : n'écrit rien si le texte commencerait avant. Renvoie son bord droit.
  double _text(Canvas canvas, String s, Offset anchor, {TextAlign align = TextAlign.center, double? after}) {
    final tp = TextPainter(text: TextSpan(text: s, style: labelStyle), textDirection: TextDirection.ltr)..layout();
    final dx = switch (align) {
      TextAlign.right => -tp.width,
      TextAlign.center => -tp.width / 2,
      _ => 0.0,
    };
    final left = anchor.dx + dx;
    if (after != null && left < after) return after;
    tp.paint(canvas, Offset(left, anchor.dy - tp.height / 2));
    return left + tp.width;
  }

  @override
  void paint(Canvas canvas, Size size) {
    const pad = _MinutesBarChartState.pad;
    final w = size.width - pad.left - pad.right;
    final h = size.height - pad.top - pad.bottom;
    if (w <= 0 || h <= 0) return;
    final slot = w / points.length;
    final gap = math.max(1.0, slot * 0.25);
    double y(num v) => pad.top + h - v / niceMax * h;
    final base = y(0).roundToDouble();

    // Grille + graduations (lignes alignées sur le demi-pixel pour un trait net de 1 px).
    const steps = 4;
    final gridPaint = Paint()..color = grid..strokeWidth = 1;
    for (var i = 0; i <= steps; i++) {
      final v = niceMax ~/ steps * i;
      final gy = y(v).roundToDouble() + 0.5;
      canvas.drawLine(Offset(pad.left, gy), Offset(size.width - pad.right, gy), gridPaint);
      _text(canvas, '$v', Offset(pad.left - 8, gy), align: TextAlign.right);
    }

    // Barres, bords arrondis au pixel ; un jour à zéro ne dessine rien.
    final dim = hoverIndex != null;
    for (var i = 0; i < points.length; i++) {
      final m = points[i].minutes;
      if (m <= 0) continue;
      final left = (pad.left + i * slot + gap / 2).roundToDouble();
      final right = math.max(left + 1, (pad.left + (i + 1) * slot - gap / 2).roundToDouble());
      final top = math.min(base - 1, y(m).roundToDouble());
      final r = Radius.circular(math.min(3, (right - left) / 2));
      final color = dim && i != hoverIndex ? bar.withValues(alpha: 0.75) : bar;
      canvas.drawRRect(
        RRect.fromLTRBAndCorners(left, top, right, base, topLeft: r, topRight: r),
        Paint()
          ..color = color
          ..isAntiAlias = true,
      );
    }

    // Étiquettes de l'axe X (~8 repères), centrées sous les barres ; celles qui se toucheraient sont omises.
    final every = (points.length / 8).ceil().clamp(1, 1 << 20);
    var after = 0.0;
    for (var i = 0; i < points.length; i++) {
      if (i % every == 0 || i == points.length - 1) {
        final d = parseDateKey(points[i].date);
        if (d != null) {
          after = _text(canvas, '${d.day}/${d.month}', Offset(pad.left + (i + 0.5) * slot, size.height - 8), after: after) + 6;
        }
      }
    }
  }

  @override
  bool shouldRepaint(_BarPainter o) =>
      o.points != points || o.hoverIndex != hoverIndex || o.bar != bar || o.niceMax != niceMax;
}
