import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../core/day_study.dart';
import '../../core/formatting.dart';
import '../../core/models.dart';
import '../../core/motivation.dart';
import '../../core/planning.dart';
import '../../core/util.dart';
import '../controller.dart';
import '../theme.dart';
import 'plan_actions.dart';
import 'wave.dart';

/// À partir de cette hauteur, la carte s'aère : nombres plus grands, nom du cours sous la révision
/// (cartes de 112 au bureau à la taille par défaut, de 100 sur téléphone : version serrée).
const double _kRoomyCard = 130;

/// Sous cette largeur de colonne de texte, la carte de la semaine perd la série (flamme) et abrège
/// le compte de la semaine, pour que rien ne soit coupé.
const double _kStreakMinColumn = 108;

/// Les trois cartes sous le minuteur : la carte du jour (révision prévue aujourd'hui, ou le temps
/// du jour et « Planifier »), l'anneau des blocs du jour, et le prochain examen (absente s'il n'y en
/// a pas). Elles remplissent la hauteur reçue (marge du haut comprise) : de 112 à 150 au bureau
/// selon la fenêtre. [compact] = liste horizontale du téléphone.
class MotivationCards extends StatelessWidget {
  final AppController c;
  final bool compact;
  const MotivationCards({super.key, required this.c, required this.compact});

  @override
  Widget build(BuildContext context) {
    final data = c.store.data;
    final now = c.store.now();
    // Index par jour mis en cache par le contrôleur : seule la semaine en cours est parcourue ici.
    final index = c.dayIndex;
    final s = data.settings;
    final blocks = todayBlocks(index.workSince(dateKey(startOfWeek(now))), now,
        goalMinutes: s.weeklyGoalMinutes, blockMinutes: s.workMin);
    final streak = index.streak(now, minMinutes: s.streakMinMinutes);
    final exam = examProgress(data, now, index.visible);
    final today = dateKey(now);
    final plans = index.plansOn(today);
    final study = dayStudy(plans, index.studiedOn(today));
    final revision = todayRevision(plans, study);

    final cards = <Widget>[
      _TodayCard(key: const ValueKey('card-today'), c: c, revision: revision, study: study),
      _WeekCard(
        key: const ValueKey('card-week'),
        p: blocks,
        streak: streak,
        goalMinutes: s.weeklyGoalMinutes,
        streakMinMinutes: s.streakMinMinutes,
        todaySeconds: study.totalSeconds,
      ),
      if (exam != null) _ExamCard(key: const ValueKey('card-exam'), c: c, e: exam, showPlay: revision == null),
    ];
    const widths = [300.0, 240.0, 240.0];
    const flex = [130, 130, 100];

    return Padding(
      padding: EdgeInsets.only(top: compact ? 12 : 16),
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
                Expanded(flex: flex[i], child: cards[i]),
              ],
            ]),
    );
  }
}

/// Fond et marges d'une carte ; [builder] reçoit `roomy` (assez haute pour les étiquettes) et la
/// largeur disponible à l'intérieur de la carte.
class _Card extends StatelessWidget {
  final Widget Function(bool roomy, double width) builder;

  /// Carte mise en avant (révision du jour).
  final bool highlight;
  const _Card({required this.builder, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    return LayoutBuilder(builder: (context, box) {
      final roomy = box.maxHeight >= _kRoomyCard;
      return Container(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: roomy ? 14 : 8),
        decoration: BoxDecoration(color: highlight ? g.highlight : g.panel, borderRadius: BorderRadius.circular(kCardRadius)),
        child: builder(roomy, box.maxWidth - 32),
      );
    });
  }
}

TextStyle _headline(GaletColors g) =>
    TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: g.ink, height: 1.15);

TextStyle _line(GaletColors g) => TextStyle(fontSize: 13, color: g.muted, height: 1.3);

const _tab = [FontFeature.tabularFigures()];

/// Le grand nombre d'une carte (blocs du jour, jours avant l'examen), gras et serré comme le minuteur.
TextStyle _number(GaletColors g, double size) => TextStyle(
    fontSize: size, fontWeight: FontWeight.w800, letterSpacing: -0.03 * size, color: g.ink, height: 1.0);

Widget _bar(GaletColors g, double ratio, Color color) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: RoundBar(value: ratio, color: color, track: g.track),
    );

/// « 10 h », « 7 h 30 » : objectif hebdomadaire sans décimales inutiles.
String _hours(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h h' : '$h h ${pad2(m)}';
}

String _plural(int n, String one, String many) => n <= 1 ? '$n $one' : '$n $many';

/// Bouton festonné ▶ qui sélectionne un cours ; désactivé pendant une session (le cours ne peut pas
/// changer), comme les puces récentes.
class _PlayButton extends StatelessWidget {
  final AppController c;
  final String courseId;
  final double size;

  /// Sur la carte mise en avant : couleur d'accent.
  final bool accent;
  const _PlayButton({required this.c, required this.courseId, this.size = 44, this.accent = false});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final name = c.store.courseById(courseId)?.name ?? '';
    return Tooltip(
      message: 'Réviser $name',
      child: Opacity(
        opacity: c.busy ? 0.5 : 1,
        child: Material(
          color: accent ? g.accent : g.selected,
          shape: const ScallopBorder(),
          child: InkWell(
            customBorder: const ScallopBorder(),
            onTap: c.busy ? null : () => c.selectCourse(courseId),
            child: SizedBox(width: size, height: size, child: Icon(Icons.play_arrow_rounded, color: accent ? g.onAccent : g.ink)),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Aujourd'hui ─────────────────────────

class _TodayCard extends StatelessWidget {
  final AppController c;
  final ({PlanItem plan, int others})? revision;
  final DayStudy study;
  const _TodayCard({super.key, required this.c, required this.revision, required this.study});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final r = revision;
    return _Card(
      highlight: r != null,
      builder: (roomy, width) => Row(children: [
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...(r == null ? _nothingPlanned(context, g, roomy, width) : _planned(g, r.plan, r.others, roomy)),
            ],
          ),
        ),
        if (r != null) ...[
          const SizedBox(width: 12),
          _PlayButton(c: c, courseId: r.plan.courseId, size: roomy ? 56 : 48, accent: true),
        ],
      ]),
    );
  }

  List<Widget> _planned(GaletColors g, PlanItem p, int others, bool roomy) {
    final fill = study.fills.firstWhere((f) => f.plan.id == p.id, orElse: () => PlanFill(p, 0));
    final est = p.estimatedMinutes;
    final course = c.store.courseById(p.courseId)?.name ?? '';
    final done = formatMinutesLabel(fill.seconds);
    final headline = _headline(g).copyWith(fontSize: roomy ? 20 : 18, color: g.onHighlight);
    final line = _line(g).copyWith(color: g.onHighlight);
    return [
      // Le titre de la révision passe sur deux lignes plutôt que d'être coupé à la première.
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: EdgeInsets.only(top: (headline.fontSize! * 1.15 - 10) / 2),
          child: courseDot(p.courseId, size: 10),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(p.title,
              style: headline.copyWith(decoration: p.done ? TextDecoration.lineThrough : null),
              maxLines: 2,
              overflow: TextOverflow.ellipsis),
        ),
      ]),
      if (roomy)
        Padding(
          padding: const EdgeInsets.only(top: 2, left: 18),
          child: Text(course, style: line, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      if (est != null) _bar(g, fill.seconds / (est * 60), g.courseFill(p.courseId)) else const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: Text(est != null ? '$done sur ${estimateLabel(est)}' : '$done faites',
              style: line.copyWith(fontFeatures: _tab), maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        if (others > 0) ...[
          const SizedBox(width: 8),
          Tooltip(
            message: _plural(others, 'autre révision', 'autres révisions'),
            child: Text('+$others', style: line.copyWith(fontWeight: FontWeight.w700)),
          ),
        ],
      ]),
    ];
  }

  List<Widget> _nothingPlanned(BuildContext context, GaletColors g, bool roomy, double width) {
    final rows = study.unplanned;
    final shown = rows.take(2).toList();
    void plan() => addPlanWithDialog(context, c, kind: PlanKind.revision, date: dateKey(c.store.now()));
    return [
      Row(children: [
        Expanded(
          child: Text("Rien de prévu aujourd'hui", style: _headline(g), maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: 8),
        // Carte étroite (fenêtre de bureau juste assez large pour le panneau des cours) : bouton rond.
        Tooltip(
          message: 'Planifier une révision',
          child: width >= 300
              ? FilledButton.tonal(
                  onPressed: plan,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  child: const Text('Planifier'),
                )
              : IconButton.filledTonal(
                  onPressed: plan,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.add_rounded),
                ),
        ),
      ]),
      SizedBox(height: roomy ? 6 : 2),
      if (rows.isEmpty)
        Text("Pas encore étudié aujourd'hui", style: _line(g), maxLines: 1)
      else
        for (var i = 0; i < shown.length; i++)
          _StudiedRow(
            courseId: shown[i].courseId,
            name: c.store.courseById(shown[i].courseId)?.name ?? '',
            seconds: shown[i].seconds,
            more: i == shown.length - 1 && rows.length > 2 ? rows.length - 2 : 0,
          ),
    ];
  }
}

/// Ligne « ● Cours ······ 1 h 10 » (temps étudié aujourd'hui sur un cours), « +N » en bout.
class _StudiedRow extends StatelessWidget {
  final String courseId, name;
  final int seconds, more;
  const _StudiedRow({required this.courseId, required this.name, required this.seconds, this.more = 0});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final style = _line(g).copyWith(color: g.ink);
    return Row(children: [
      courseDot(courseId, size: 8),
      const SizedBox(width: 8),
      Expanded(child: Text(name, style: style, maxLines: 1, overflow: TextOverflow.ellipsis)),
      const SizedBox(width: 8),
      Text(formatMinutesLabel(seconds), style: _line(g).copyWith(fontFeatures: _tab)),
      if (more > 0) ...[
        const SizedBox(width: 8),
        Text('+$more', style: _line(g).copyWith(fontWeight: FontWeight.w700)),
      ],
    ]);
  }
}

// ───────────────────────── Semaine : anneau des blocs du jour ─────────────────────────

class _WeekCard extends StatelessWidget {
  final TodayBlocks p;
  final Streak streak;
  final int goalMinutes;

  /// Minimum du jour pour la série, et temps déjà étudié aujourd'hui (pour « encore 30 min »).
  final int streakMinMinutes, todaySeconds;
  const _WeekCard({
    super.key,
    required this.p,
    required this.streak,
    required this.goalMinutes,
    required this.streakMinMinutes,
    required this.todaySeconds,
  });

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final base = _line(g);
    final behind = p.toPace > 0;
    return _Card(builder: (roomy, width) {
      // L'anneau prend toute la hauteur de la carte, mais cède de la place au texte si elle est étroite.
      final ringWidth = math.min(width * 0.42, roomy ? 122.0 : 96.0);
      final gap = width < 200 ? 10.0 : 16.0;
      final wide = width - ringWidth - gap >= _kStreakMinColumn;
      // Espaces insécables : « 35 h » ne se coupe pas en fin de ligne.
      final goal = _hours(goalMinutes).replaceAll(' ', '\u00A0');
      final sub = Text(behind ? 'pour tenir tes $goal' : 'Un de plus ?',
          style: base, maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis);
      return Row(children: [
        SizedBox(width: ringWidth, child: _DayRing(p: p)),
        SizedBox(width: gap),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(behind ? 'Encore ${_plural(p.toPace, 'bloc', 'blocs')}' : 'Dans le rythme',
                    style: _headline(g).copyWith(fontSize: roomy ? 20 : 18), maxLines: 1, softWrap: false),
              ),
              const SizedBox(height: 2),
              if (wide) FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: sub) else sub,
              SizedBox(height: roomy ? 10 : 6),
              // La flamme se place à côté du compte de la semaine, ou dessous s'il n'y a pas la place.
              Wrap(spacing: 12, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(wide ? 'Semaine : ${p.weekDone} sur ${p.weekGoal}' : 'Sem. ${p.weekDone}/${p.weekGoal}',
                    style: base.copyWith(fontSize: 12, fontFeatures: _tab), maxLines: 1, overflow: TextOverflow.ellipsis),
                if (streak.current > 0 && wide) _flame(g, base),
              ]),
            ],
          ),
        ),
      ]);
    });
  }

  /// Série : la flamme prend la couleur d'accent une fois le minimum du jour atteint, grise avant.
  Widget _flame(GaletColors g, TextStyle base) {
    final met = streak.todayMet;
    final days = "Série : ${_plural(streak.current, 'jour', 'jours')} d'affilée";
    final left = streakMinMinutes * 60 - todaySeconds;
    return Tooltip(
      message: met ? '$days. Minimum du jour atteint' : '$days. Minimum du jour : encore ${formatMinutesLabel(left)}',
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.local_fire_department_rounded, size: 16, color: met ? g.petaleText : g.muted),
        const SizedBox(width: 2),
        Text('${streak.current} j',
            style: base.copyWith(fontSize: 13, color: met ? g.ink : g.muted, fontFeatures: _tab), maxLines: 1),
      ]),
    );
  }
}

/// Anneau du jour : un segment par bloc, ceux déjà faits dans la couleur de leur cours, les autres
/// en gris jusqu'au nombre de blocs qu'il faut aujourd'hui pour tenir l'objectif. Au centre, le
/// nombre de blocs faits.
class _DayRing extends StatelessWidget {
  final TodayBlocks p;
  const _DayRing({required this.p});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final n = p.courseIds.length;
    final unit = n <= 1 ? 'bloc' : 'blocs';
    final behind = p.toPace > 0;
    return Semantics(
      label: behind ? "$n $unit sur ${p.total} aujourd'hui" : "$n $unit aujourd'hui",
      excludeSemantics: true,
      child: Center(
        child: AspectRatio(
          aspectRatio: 1,
          child: LayoutBuilder(builder: (context, box) {
            final d = box.biggest.shortestSide;
            final stroke = (d * 0.085).clamp(5.0, 10.0);
            return CustomPaint(
              key: const ValueKey('day-ring'),
              painter: _DayRingPainter(
                colors: [for (final id in p.courseIds) g.courseFill(id)],
                total: p.total,
                stroke: stroke,
                empty: g.selected,
              ),
              // Le texte reste dans le trou de l'anneau, quelle que soit la taille des caractères.
              child: Center(
                child: SizedBox.square(
                  dimension: (d - 2 * stroke) * 0.72,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('$n', style: _number(g, d * 0.34)),
                      // Petit anneau : le nombre seul, la légende serait illisible.
                      if (d >= 72)
                        Text(behind ? 'sur ${p.total}' : unit,
                            style: _line(g).copyWith(fontSize: d >= 110 ? 13 : 12, height: 1.2, fontFeatures: _tab)),
                    ]),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// Écart visible entre deux segments de l'anneau du jour.
const double _kRingGap = 3;

/// Vrai si [total] segments aux bouts ronds restent lisibles sur un anneau de ce [radius] ; sinon
/// (trop de blocs, ou un seul) l'anneau est continu.
@visibleForTesting
bool ringIsSegmented(int total, double radius, double stroke) =>
    total > 1 && 2 * math.pi * radius / total >= stroke + _kRingGap + 3;

class _DayRingPainter extends CustomPainter {
  /// Une couleur par bloc fait, dans l'ordre ; les blocs d'un même cours se suivent.
  final List<Color> colors;
  final int total;
  final double stroke;
  final Color empty;
  _DayRingPainter({required this.colors, required this.total, required this.stroke, required this.empty});

  @override
  void paint(Canvas canvas, Size size) {
    final radius = (size.shortestSide - stroke) / 2;
    if (radius <= 0) return;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: radius);
    const top = -math.pi / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    if (ringIsSegmented(total, radius, stroke)) {
      final pitch = 2 * math.pi / total;
      // Les bouts ronds dépassent d'une demi-épaisseur de chaque côté.
      final inset = (stroke + _kRingGap) / 2 / radius;
      for (var i = 0; i < total; i++) {
        paint.color = i < colors.length ? colors[i] : empty;
        canvas.drawArc(rect, top + i * pitch + inset, pitch - 2 * inset, false, paint);
      }
      return;
    }

    canvas.drawCircle(rect.center, radius, paint..color = empty);
    if (total == 0) return;
    // Du dernier cours au premier : chaque arc recouvre le début du suivant, les jonctions sont nettes.
    var end = colors.length;
    while (end > 0) {
      var start = end - 1;
      while (start > 0 && colors[start - 1] == colors[end - 1]) {
        start--;
      }
      paint.color = colors[end - 1];
      canvas.drawArc(rect, top + 2 * math.pi * start / total, 2 * math.pi * (end - start) / total, false, paint);
      end = start;
    }
  }

  @override
  bool shouldRepaint(_DayRingPainter old) =>
      old.total != total || old.stroke != stroke || old.empty != empty || !listEquals(old.colors, colors);
}

// ───────────────────────── Examen ─────────────────────────

class _ExamCard extends StatelessWidget {
  final AppController c;
  final ExamProgress e;

  /// ▶ seulement s'il n'y a pas de révision prévue aujourd'hui (sinon il est sur la carte du jour).
  final bool showPlay;
  const _ExamCard({super.key, required this.c, required this.e, required this.showPlay});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    // Le nom de l'examen (« Sign & syst (écrit) ») ; la pastille donne le cours.
    final name = e.exam.title;
    final planned = e.plannedMinutes;
    final studied = formatMinutesLabel(e.studiedSeconds);
    Widget when(bool roomy) {
      return e.days > 1
          ? Text.rich(TextSpan(children: [
              TextSpan(text: '${e.days}', style: _number(g, roomy ? 30 : 26)),
              TextSpan(text: ' jours', style: _line(g).copyWith(fontSize: 14, color: g.ink)),
            ]), maxLines: 1)
          : Text(daysUntilLabel(e.days), style: _headline(g).copyWith(fontSize: roomy ? 24 : 20), maxLines: 1);
    }

    return _Card(
      builder: (roomy, width) => Row(children: [
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              when(roomy),
              SizedBox(height: roomy ? 6 : 4),
              Row(children: [
                courseDot(e.exam.courseId, size: 8),
                const SizedBox(width: 6),
                Expanded(child: Text(name, style: _line(g), maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
              if (planned > 0) _bar(g, e.studiedSeconds / (planned * 60), g.courseFill(e.exam.courseId)),
              Text(
                planned > 0 ? '$studied / ${formatMinutesLabel(planned * 60)}' : '$studied révisées',
                style: TextStyle(fontSize: 12, color: g.muted, fontFeatures: _tab),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        if (showPlay) ...[
          const SizedBox(width: 10),
          _PlayButton(c: c, courseId: e.exam.courseId),
        ],
      ]),
    );
  }
}
