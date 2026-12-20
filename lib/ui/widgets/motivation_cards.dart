import 'dart:math' as math;
import 'dart:ui' show FontFeature, PathMetric;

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

/// À partir de cette hauteur, la carte s'aère : nombres plus grands, nom du cours sous la révision
/// (cartes de 112 au bureau à la taille par défaut, de 100 sur téléphone : version serrée).
const double _kRoomyCard = 130;

/// Sous cette largeur de colonne de texte, la série (flamme) quitte la carte des galets pour que le
/// compte des galets reste entier.
const double _kStreakMinColumn = 110;

/// Les trois cartes sous le minuteur : la carte du jour (révision prévue aujourd'hui, ou le temps
/// du jour et « Planifier »), le tas de galets du jour, et le prochain examen (absente s'il n'y en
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
    final pebbles = todayPebbles(index.workSince(dateKey(startOfWeek(now))), now,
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
        p: pebbles,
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
  const _Card({required this.builder});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    return LayoutBuilder(builder: (context, box) {
      final roomy = box.maxHeight >= _kRoomyCard;
      return Container(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: roomy ? 14 : 8),
        decoration: BoxDecoration(color: g.panel, borderRadius: BorderRadius.circular(22)),
        child: builder(roomy, box.maxWidth - 32),
      );
    });
  }
}

TextStyle _headline(GaletColors g) =>
    TextStyle(fontFamily: kTitleFont, fontSize: 20, fontWeight: FontWeight.w600, color: g.ink, height: 1.15);

TextStyle _line(GaletColors g) => TextStyle(fontSize: 13, color: g.muted, height: 1.3);

const _tab = [FontFeature.tabularFigures()];

/// Le grand nombre d'une carte (galets du jour, jours avant l'examen) : même police que le minuteur,
/// pour que les cartes parlent la langue du disque.
TextStyle _number(GaletColors g, double size) => TextStyle(
    fontFamily: kDigitsFont, fontSize: size, fontWeight: FontWeight.w600, color: g.ink, height: 1.0, fontFeatures: _tab);

Widget _bar(GaletColors g, double ratio, Color color) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(value: ratio.clamp(0.0, 1.0), minHeight: 6, color: color, backgroundColor: g.track),
      ),
    );

/// « 10 h », « 7 h 30 » : objectif hebdomadaire sans décimales inutiles.
String _hours(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h h' : '$h h ${pad2(m)}';
}

String _plural(int n, String one, String many) => n <= 1 ? '$n $one' : '$n $many';

/// Bouton rond ▶ qui sélectionne un cours ; désactivé pendant une session (le cours ne peut pas
/// changer), comme les puces récentes.
class _PlayButton extends StatelessWidget {
  final AppController c;
  final String courseId;
  final double size;
  const _PlayButton({required this.c, required this.courseId, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final name = c.store.courseById(courseId)?.name ?? '';
    return Tooltip(
      message: 'Réviser $name',
      child: Opacity(
        opacity: c.busy ? 0.5 : 1,
        child: Material(
          color: g.selected,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: c.busy ? null : () => c.selectCourse(courseId),
            child: SizedBox(width: size, height: size, child: Icon(Icons.play_arrow_rounded, color: g.ink)),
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
          _PlayButton(c: c, courseId: r.plan.courseId, size: roomy ? 52 : 44),
        ],
      ]),
    );
  }

  List<Widget> _planned(GaletColors g, PlanItem p, int others, bool roomy) {
    final fill = study.fills.firstWhere((f) => f.plan.id == p.id, orElse: () => PlanFill(p, 0));
    final est = p.estimatedMinutes;
    final course = c.store.courseById(p.courseId)?.name ?? '';
    final done = formatMinutesLabel(fill.seconds);
    final headline = _headline(g).copyWith(fontSize: roomy ? 20 : 18);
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
          child: Text(course, style: _line(g), maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      if (est != null) _bar(g, fill.seconds / (est * 60), courseColor(p.courseId)) else const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: Text(est != null ? '$done sur ${estimateLabel(est)}' : '$done faites',
              style: _line(g).copyWith(fontFeatures: _tab), maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        if (others > 0) ...[
          const SizedBox(width: 8),
          Tooltip(
            message: _plural(others, 'autre révision', 'autres révisions'),
            child: Text('+$others', style: _line(g).copyWith(fontWeight: FontWeight.w700)),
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

// ───────────────────────── Galets du jour ─────────────────────────

class _WeekCard extends StatelessWidget {
  final TodayPebbles p;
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
    final n = p.courseIds.length;
    final base = _line(g);
    final bold = base.copyWith(fontWeight: FontWeight.w700, color: g.petaleText);
    final line = p.toPace > 0
        ? TextSpan(style: base, children: [
            const TextSpan(text: 'Encore '),
            TextSpan(text: _plural(p.toPace, 'bloc', 'blocs'), style: bold),
            TextSpan(text: ' pour tenir tes ${_hours(goalMinutes)}'),
          ])
        : TextSpan(style: base, children: [
            const TextSpan(text: 'Dans le rythme.\n'),
            TextSpan(text: 'Un de plus ?', style: bold),
          ]);
    return _Card(builder: (roomy, width) {
      // Le tas cède de la place au texte quand la carte est étroite.
      final pileWidth = (width * 0.32).clamp(52.0, roomy ? 84.0 : 72.0);
      final column = width - pileWidth - 12;
      final count = Text.rich(
        TextSpan(children: [
          TextSpan(text: '$n', style: _number(g, roomy ? 30 : 26)),
          TextSpan(text: n <= 1 ? ' galet' : ' galets', style: base.copyWith(fontSize: 14, color: g.ink)),
        ]),
        maxLines: 1,
        softWrap: false,
      );
      return Row(children: [
        SizedBox(
          width: pileWidth,
          child: CustomPaint(
            size: Size.infinite,
            painter: _PilePainter(
              colors: [for (final id in p.courseIds) courseColor(id)],
              dashed: p.dashed + (p.oneMore ? 1 : 0),
              emptyStroke: g.muted.withValues(alpha: 0.6),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: count)),
                if (streak.current > 0 && column >= _kStreakMinColumn) ...[
                  const Spacer(),
                  _flame(g, base),
                ],
              ]),
              SizedBox(height: roomy ? 6 : 4),
              Text.rich(line, maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Text('Semaine : ${p.weekDone} sur ${p.weekGoal}',
                  style: base.copyWith(fontSize: 12, fontFeatures: _tab), maxLines: 1, overflow: TextOverflow.ellipsis),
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

/// Tas de galets : les galets du jour (couleur du cours) puis les emplacements en pointillés, en
/// rangées depuis le bas, la largeur de rangée (3 à 6) choisie pour remplir au mieux la place. Si le
/// tas ne tient pas, les galets rétrécissent, jamais sous 60 % de leur taille (le haut est alors
/// coupé) ; avec de la place, ils grandissent jusqu'à 140 %.
/// Places des galets d'un tas de [n] dans [size] (du premier, en bas à gauche, au dernier, au
/// sommet), à l'échelle choisie par le tas. Exposé pour les tests de recouvrement.
@visibleForTesting
List<Rect> pebbleRects(int n, Size size) => _Pile.layout(n, size).rects;

/// Disposition d'un tas : chaque rangée est décalée d'un demi-galet par rapport à celle du dessous,
/// pour que chaque galet repose dans le creux entre deux autres, sans les toucher.
class _Pile {
  static const double pw = 22, ph = 15; // galet
  static const double dx = 24; // pas dans une rangée : 2 d'écart
  static const double dy = 13; // pas entre rangées : posé dans le creux, sans chevauchement

  final List<Rect> rects;
  final double scale;
  const _Pile(this.rects, this.scale);

  /// Largeurs des rangées, du bas vers le haut, pour [n] galets avec au plus [w] par rangée : des
  /// rangées pleines en bas, puis un sommet qui se resserre (w−1, w−2… 1).
  static List<int> rowsFor(int n, int w) {
    final rows = <int>[];
    var left = n;
    // Rangées pleines tant que le reste ne tient pas dans un sommet de w−1, w−2… 1.
    while (left > (w - 1) * w ~/ 2 && left > w) {
      rows.add(w);
      left -= w;
    }
    // Sommet : il commence d'un galet plus étroit que les rangées pleines du dessous.
    var k = rows.isEmpty ? math.min(w, left) : w - 1;
    while (left > 0) {
      k = math.min(k, left);
      rows.add(k);
      left -= k;
      k = math.max(1, k - 1);
    }
    return rows;
  }

  /// Centres en unités de galet (x : pas dx, y : rangée), avant mise à l'échelle. Une rangée centrée
  /// sur une rangée d'un nombre impair de galets de plus (ou de moins) est déjà décalée d'un
  /// demi-galet ; sinon (même largeur, ou 2 de moins), elle est décalée d'un demi-galet en
  /// alternance, vers la droite puis la gauche.
  static List<Offset> _centers(List<int> rows) {
    final out = <Offset>[];
    var shift = 0.0;
    for (var r = 0; r < rows.length; r++) {
      if (r > 0 && (rows[r] - rows[r - 1]).isEven) shift = shift > 0 ? shift - 0.5 : shift + 0.5;
      for (var j = 0; j < rows[r]; j++) {
        out.add(Offset(j - (rows[r] - 1) / 2 + shift, r.toDouble()));
      }
    }
    return out;
  }

  /// Le tas de [n] galets dans [size] : 3 à 6 galets en bas (en dessous, le tas devient une
  /// colonne) ; parmi les dispositions dont les galets gardent au moins 75 % de la plus grande taille
  /// possible, la plus large (un tas, pas un mur). Échelle bornée à [0,6 ; 1,4].
  static _Pile layout(int n, Size size) {
    final options = <(List<Offset>, double)>[];
    for (var w = 3; w <= math.max(3, math.min(6, n)); w++) {
      final c = _centers(rowsFor(n, w));
      final minX = c.map((o) => o.dx).reduce(math.min), maxX = c.map((o) => o.dx).reduce(math.max);
      final top = c.map((o) => o.dy).reduce(math.max);
      options.add((c, math.min(size.width / ((maxX - minX) * dx + pw), size.height / (top * dy + ph + 2))));
    }
    final bestFit = options.map((o) => o.$2).reduce(math.max);
    final (centers, fit) = options.lastWhere((o) => o.$2 >= bestFit * 0.75 && o.$2 >= 0.6, orElse: () => options.first);
    final scale = fit.clamp(0.6, 1.4);
    final minX = centers.map((o) => o.dx).reduce(math.min), maxX = centers.map((o) => o.dx).reduce(math.max);
    final mid = (minX + maxX) / 2;
    return _Pile([
      for (final o in centers)
        Rect.fromCenter(
          center: Offset(size.width / 2 + (o.dx - mid) * dx * scale, size.height - (ph / 2 + 1) * scale - o.dy * dy * scale),
          width: pw * scale,
          height: ph * scale,
        ),
    ], scale);
  }
}

/// Teinte plus sombre d'une couleur de cours : le liseré qui sépare les galets du même cours.
Color _edgeOf(Color c) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness - 0.25).clamp(0.0, 1.0)).toColor();
}

class _PilePainter extends CustomPainter {
  final List<Color> colors;
  final int dashed;
  final Color emptyStroke;
  _PilePainter({required this.colors, required this.dashed, required this.emptyStroke});

  @override
  void paint(Canvas canvas, Size size) {
    final n = colors.length + dashed;
    if (n == 0) return;
    final pile = _Pile.layout(n, size);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var k = 0; k < n; k++) {
      final r = pile.rects[k];
      canvas.save();
      canvas.translate(r.center.dx, r.center.dy);
      // Légère inclinaison déterministe par galet : un tas, pas une grille (assez faible pour ne
      // pas faire toucher les voisins).
      canvas.rotate((((k * 37) % 7) - 3) * 0.02);
      final shape = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: r.width, height: r.height), Radius.circular(r.height / 2));
      if (k < colors.length) {
        canvas.drawRRect(shape, Paint()..color = colors[k]);
        canvas.drawRRect(
            shape.deflate(0.5),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = _edgeOf(colors[k]));
      } else {
        _dashedPath(canvas, Path()..addRRect(shape), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = emptyStroke);
      }
      canvas.restore();
    }
    canvas.restore();
  }

  void _dashedPath(Canvas canvas, Path path, Paint paint) {
    for (final PathMetric m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 5) {
        canvas.drawPath(m.extractPath(d, math.min(d + 3, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_PilePainter old) =>
      old.dashed != dashed || old.emptyStroke != emptyStroke || !listEquals(old.colors, colors);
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
              if (planned > 0) _bar(g, e.studiedSeconds / (planned * 60), courseColor(e.exam.courseId)),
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
