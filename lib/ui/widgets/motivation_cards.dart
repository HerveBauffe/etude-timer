import 'dart:math' as math;
import 'dart:ui' show FontFeature, PathMetric;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../core/formatting.dart';
import '../../core/motivation.dart';
import '../../core/planning.dart';
import '../../core/stats.dart';
import '../../core/util.dart';
import '../controller.dart';
import '../theme.dart';

/// Hauteur d'une carte (desktop) ; sur téléphone 100 (voir `kCompactCardsHeight`).
const double _kCardHeight = 112;
const double _kCompactCardHeight = 100;

/// Les trois cartes de motivation sous le minuteur : galets de la semaine, série d'étude et
/// progression vers le prochain examen (absente s'il n'y en a pas). [compact] = liste horizontale
/// du téléphone ; sinon grille à 3 colonnes (1,35 / 1 / 1).
class MotivationCards extends StatelessWidget {
  final AppController c;
  final bool compact;
  const MotivationCards({super.key, required this.c, required this.compact});

  @override
  Widget build(BuildContext context) {
    final data = c.store.data;
    final now = c.store.now();
    final visible = c.visibleIds;
    final work = workSessions(data, courseIds: visible);
    final s = data.settings;
    final pebbles = weeklyPebbles(work, now, goalMinutes: s.weeklyGoalMinutes, blockMinutes: s.workMin);
    final streak = studyStreak(work, now, minMinutes: s.streakMinMinutes);
    final exam = examProgress(data, now, visible);

    final cards = <Widget>[
      _PebblesCard(key: const ValueKey('card-pebbles'), p: pebbles, goalMinutes: s.weeklyGoalMinutes),
      _StreakCard(key: const ValueKey('card-streak'), streak: streak, now: now),
      if (exam != null) _ExamCard(key: const ValueKey('card-exam'), c: c, e: exam),
    ];
    const widths = [272.0, 220.0, 240.0];

    return Padding(
      padding: EdgeInsets.only(top: compact ? 12 : 16),
      child: SizedBox(
        height: compact ? _kCompactCardHeight : _kCardHeight,
        child: compact
            ? ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: cards.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => SizedBox(width: widths[i], child: cards[i]),
              )
            : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (var i = 0; i < cards.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(flex: i == 0 ? 135 : 100, child: cards[i]),
                ],
              ]),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    // La hauteur vient de la rangée ; les cartes basses du téléphone ont moins de marge verticale.
    return LayoutBuilder(
      builder: (context, box) => Container(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: box.maxHeight < _kCardHeight ? 8 : 14),
        decoration: BoxDecoration(color: g.panel, borderRadius: BorderRadius.circular(22)),
        child: child,
      ),
    );
  }
}

TextStyle _headline(GaletColors g) =>
    TextStyle(fontFamily: kTitleFont, fontSize: 20, fontWeight: FontWeight.w600, color: g.ink, height: 1.15);

TextStyle _line(GaletColors g) => TextStyle(fontSize: 13, color: g.muted, height: 1.3);

/// « 10 h », « 7 h 30 » : objectif hebdomadaire sans décimales inutiles.
String _hours(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h h' : '$h h ${pad2(m)}';
}

String _plural(int n, String one, String many) => n == 1 ? '$n $one' : '$n $many';

// ───────────────────────── Galets ─────────────────────────

class _PebblesCard extends StatelessWidget {
  final WeeklyPebbles p;
  final int goalMinutes;
  const _PebblesCard({super.key, required this.p, required this.goalMinutes});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final n = p.courseIds.length;
    final goalLabel = _hours(goalMinutes);
    final k = p.blocksToStayOnPace;
    final base = _line(g);
    final bold = base.copyWith(fontWeight: FontWeight.w700, color: g.petaleText);
    final line = k > 0
        ? TextSpan(style: base, children: [
            const TextSpan(text: 'Encore '),
            TextSpan(text: _plural(k, 'bloc', 'blocs'), style: bold),
            TextSpan(text: " aujourd'hui pour tenir tes $goalLabel"),
          ])
        : TextSpan(style: base, text: 'Dans le rythme pour tes $goalLabel');
    return _Card(
      child: Row(children: [
        SizedBox(
          width: 118,
          height: 84,
          child: CustomPaint(
            painter: _JarPainter(
              colors: [for (final id in p.courseIds) courseColor(id)],
              goal: p.goal,
              fill: g.ground,
              emptyStroke: g.muted.withValues(alpha: 0.55),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${_plural(n, 'galet', 'galets')} sur ${p.goal}',
                  style: _headline(g), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Text.rich(line, maxLines: 3, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Bocal de galets : rangées remplies depuis le bas, de gauche à droite, puis emplacements vides
/// en pointillés jusqu'à l'objectif. Si tout ne tient pas à taille normale, les galets rétrécissent.
class _JarPainter extends CustomPainter {
  final List<Color> colors;
  final int goal;
  final Color fill;
  final Color emptyStroke;
  _JarPainter({required this.colors, required this.goal, required this.fill, required this.emptyStroke});

  @override
  void paint(Canvas canvas, Size size) {
    final jar = RRect.fromRectAndCorners(
      Offset.zero & size,
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: const Radius.circular(32),
      bottomRight: const Radius.circular(32),
    );
    canvas.drawRRect(jar, Paint()..color = fill);
    canvas.save();
    canvas.clipRRect(jar);

    const pad = 8.0, gap = 2.0;
    final total = math.max(colors.length, goal);
    if (total == 0) {
      canvas.restore();
      return;
    }
    final w = size.width - 2 * pad, h = size.height - 2 * pad;
    // Échelle décroissante jusqu'à ce que tous les emplacements tiennent (pas de débordement).
    var scale = 1.0;
    int cols(double s) => math.max(1, (w / (18 * s + gap)).floor());
    int rows(double s) => math.max(1, (h / (13 * s + gap)).floor());
    while (scale > 0.25 && cols(scale) * rows(scale) < total) {
      scale -= 0.05;
    }
    final nc = cols(scale);
    final cellW = w / nc;
    final cellH = 13 * scale + gap;

    for (var i = 0; i < total; i++) {
      final row = i ~/ nc, col = i % nc;
      // Variation déterministe par indice : taille 15–18 × 11–13 et légère rotation.
      final pw = (15 + (i * 7) % 4) * scale, ph = (11 + (i * 5) % 3) * scale;
      final angle = (((i * 37) % 13) - 6) * 0.025;
      final cx = pad + cellW * (col + 0.5);
      final cy = size.height - pad - cellH * (row + 0.5);
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(angle);
      final r = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: pw, height: ph), Radius.circular(ph * 0.5));
      if (i < colors.length) {
        canvas.drawRRect(r, Paint()..color = colors[i]);
      } else {
        _dashed(canvas, Path()..addRRect(r), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = emptyStroke);
      }
      canvas.restore();
    }
    canvas.restore();
  }

  void _dashed(Canvas canvas, Path path, Paint paint) {
    for (final PathMetric m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 5) {
        canvas.drawPath(m.extractPath(d, math.min(d + 3, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_JarPainter old) =>
      old.goal != goal ||
      old.fill != fill ||
      old.emptyStroke != emptyStroke ||
      !listEquals(old.colors, colors);
}

// ───────────────────────── Série ─────────────────────────

class _StreakCard extends StatelessWidget {
  final Streak streak;
  final DateTime now;
  const _StreakCard({super.key, required this.streak, required this.now});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    const initials = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    final head = streak.current == 0 ? 'Pas encore de série' : "${_plural(streak.current, 'jour', 'jours')} d'affilée";
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(head, style: _headline(g), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text('Record : ${_plural(streak.best, 'jour', 'jours')}', style: _line(g), maxLines: 1),
          const SizedBox(height: 8),
          Row(children: [
            for (var i = 0; i < 7; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              _Day(
                met: streak.last7[i],
                today: i == 6,
                // i = 6 est aujourd'hui ; les autres reculent jour par jour.
                initial: initials[DateTime(now.year, now.month, now.day - (6 - i)).weekday - 1],
                g: g,
              ),
            ],
          ]),
        ],
      ),
    );
  }
}

class _Day extends StatelessWidget {
  final bool met, today;
  final String initial;
  final GaletColors g;
  const _Day({required this.met, required this.today, required this.initial, required this.g});

  @override
  Widget build(BuildContext context) {
    final color = !met ? g.emptyDot : (today ? g.braise : g.ink);
    return SizedBox(
      width: 14,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: met && today ? [BoxShadow(color: g.braise.withValues(alpha: 0.5), blurRadius: 8)] : null,
          ),
        ),
        const SizedBox(height: 3),
        Text(initial, style: TextStyle(fontSize: 11, color: g.muted, height: 1.1)),
      ]),
    );
  }
}

// ───────────────────────── Examen ─────────────────────────

class _ExamCard extends StatelessWidget {
  final AppController c;
  final ExamProgress e;
  const _ExamCard({super.key, required this.c, required this.e});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final course = c.store.courseById(e.exam.courseId);
    final name = course?.name ?? e.exam.title;
    final color = courseColor(e.exam.courseId);
    final when = e.days > 1 ? 'dans ${e.days} jours' : daysUntilLabel(e.days);
    final studied = formatMinutesLabel(e.studiedSeconds);
    final planned = e.plannedMinutes;
    final ratio = planned <= 0 ? 0.0 : (e.studiedSeconds / (planned * 60)).clamp(0.0, 1.0);
    const tab = [FontFeature.tabularFigures()];
    return _Card(
      child: Row(children: [
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Expanded(child: Text(name, style: _headline(g), maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
              const SizedBox(height: 2),
              Text('Examen $when', style: _line(g), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 8),
              if (planned > 0) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(value: ratio, minHeight: 5, color: color, backgroundColor: g.track),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                planned > 0 ? '$studied / ${formatMinutesLabel(planned * 60)}' : '$studied révisées',
                style: TextStyle(fontSize: 12, color: g.muted, fontFeatures: tab),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        // Pendant une session, le cours ne peut pas changer : ▶ désactivé, comme les puces récentes.
        Tooltip(
          message: 'Réviser $name',
          child: Opacity(
            opacity: c.busy ? 0.5 : 1,
            child: Material(
              color: g.selected,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: c.busy ? null : () => c.selectCourse(e.exam.courseId),
                child: SizedBox(width: 44, height: 44, child: Icon(Icons.play_arrow_rounded, color: g.ink)),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
