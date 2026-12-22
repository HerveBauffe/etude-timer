import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/formatting.dart';
import '../../core/models.dart';
import '../../core/day_study.dart';
import '../../core/planning.dart';
import '../../core/stats.dart';
import '../../core/util.dart';
import '../controller.dart';
import '../layout.dart';
import '../theme.dart';
import '../widgets/click_friendly_draggable.dart';
import '../widgets/dialogs.dart';
import '../widgets/plan_actions.dart';
import '../widgets/segments.dart';
import '../widgets/wave.dart';

/// Onglet « Planning » : révisions et examens sur un calendrier (vue mois ou semaine),
/// limité aux cours du quadrimestre choisi. La vue mois montre par défaut une fenêtre glissante
/// (semaine passée, semaine courante et les 3 suivantes) ; les flèches ouvrent des mois complets.
class PlanningScreen extends StatefulWidget {
  final AppController c;

  /// Horloge (injectable pour les tests).
  final DateTime Function() now;
  PlanningScreen({super.key, required this.c, DateTime Function()? now}) : now = now ?? DateTime.now;

  @override
  State<PlanningScreen> createState() => _PlanningScreenState();
}

class _PlanningScreenState extends State<PlanningScreen> {
  bool _monthView = true;
  late DateTime _anchor = _today(); // vue semaine : un jour de la semaine affichée
  DateTime? _selected; // jour choisi dans la vue mois compacte (téléphone)

  /// Vue mois : null = fenêtre glissante, sinon le 1ᵉʳ du mois complet affiché.
  DateTime? _month;

  /// Fenêtre de 5 semaines déplacée à la molette : lundi de sa 1ʳᵉ ligne (null = autour d'aujourd'hui).
  DateTime? _windowStart;

  double _wheelAcc = 0;

  /// Examen touché : ses révisions (même cours) restent visibles, le reste s'estompe.
  String? _focusExamId;

  String? get _focusCourseId {
    final id = _focusExamId;
    if (id == null) return null;
    return c.store.data.plans.where((p) => p.id == id).firstOrNull?.courseId;
  }

  /// Élément estompé : une mise en évidence est active et il n'est ni l'examen choisi ni une
  /// révision de son cours.
  bool _dimmed(PlanItem p) {
    final course = _focusCourseId;
    if (course == null || p.id == _focusExamId) return false;
    return p.isExam || p.courseId != course;
  }

  bool _highlighted(PlanItem p) => _focusCourseId != null && !_dimmed(p);

  void _tapExam(PlanItem p) => setState(() => _focusExamId = _focusExamId == p.id ? null : p.id);

  /// Case d'un jour : désactive la mise en évidence si elle est active, sinon crée une révision.
  void _tapDay(DateTime day) {
    if (_focusCourseId != null) {
      setState(() => _focusExamId = null);
      return;
    }
    _add(PlanKind.revision, day);
  }

  BorderSide _outline(PlanItem p) =>
      _highlighted(p) ? BorderSide(color: GaletColors.of(context).ink, width: 1.5) : BorderSide.none;

  // ───────────── Glisser-déposer (révisions) ─────────────

  /// Bureau : glisser à la souris ; téléphone : appui long pour soulever (l'appui long sert alors
  /// aussi à l'édition : relâchée sans dépôt, la révision s'ouvre en édition).
  bool get _mouseDrag => switch (defaultTargetPlatform) {
        TargetPlatform.linux || TargetPlatform.windows || TargetPlatform.macOS => true,
        _ => false,
      };

  /// Rend une révision déplaçable (un examen reste fixe).
  Widget _draggable(PlanItem p, Widget child, {required double width}) {
    if (p.isExam) return child;
    final feedback = Material(
      type: MaterialType.transparency,
      child: SizedBox(width: width, child: Opacity(opacity: 0.9, child: child)),
    );
    final ghost = Opacity(opacity: 0.4, child: child);
    if (_mouseDrag) {
      return ClickFriendlyDraggable<PlanItem>(data: p, feedback: feedback, childWhenDragging: ghost, child: child);
    }
    return LongPressDraggable<PlanItem>(
      data: p,
      feedback: feedback,
      childWhenDragging: ghost,
      onDraggableCanceled: (_, _) => _edit(p),
      child: child,
    );
  }

  /// Case d'un jour qui accepte une révision venue d'un autre jour ; `hover` : survolée.
  Widget _dropTarget(DateTime day, Widget Function(bool hover) build) {
    final key = dateKey(day);
    return DragTarget<PlanItem>(
      onWillAcceptWithDetails: (d) => !d.data.isExam && d.data.date != key,
      onAcceptWithDetails: (d) {
        c.store.movePlan(d.data.id, key);
        setState(() => _selected = day);
      },
      builder: (context, candidates, _) => build(candidates.isNotEmpty),
    );
  }

  DateTime _today() {
    final n = widget.now();
    return DateTime(n.year, n.month, n.day);
  }

  /// Lignes (lundi → dimanche) de la vue mois affichée.
  List<List<DateTime>> _rows() {
    final m = _month;
    if (m != null) return monthGrid(m.year, m.month);
    final w = _windowStart;
    if (w == null) return rollingWeeks(_today());
    return [
      for (var r = 0; r < 5; r++) [for (var i = 0; i < 7; i++) DateTime(w.year, w.month, w.day + 7 * r + i)],
    ];
  }

  bool _inRows(DateTime d) => _rows().any((w) => w.contains(d));

  /// Case « dans la période » (fond plein) : toutes en vue glissante, le mois seul sinon.
  bool _inPeriod(DateTime d) => _month == null || d.month == _month!.month;

  void _backToToday() => setState(() {
        _month = null;
        _windowStart = null;
        _anchor = _today();
        _selected = _today();
      });

  AppController get c => widget.c;

  // ───────────── Navigation ─────────────

  void _shift(int delta) {
    setState(() {
      if (!_monthView) {
        _anchor = DateTime(_anchor.year, _anchor.month, _anchor.day + 7 * delta);
        return;
      }
      final m = _month;
      if (m != null) {
        _month = DateTime(m.year, m.month + delta, 1);
      } else {
        // Depuis la fenêtre glissante : › mois suivant, ‹ mois courant, en entier. Fenêtre déplacée
        // à la molette : le mois de sa 2ᵉ semaine (son jeudi) tient lieu de mois courant.
        final w = _windowStart;
        final ref = w == null ? _today() : DateTime(w.year, w.month, w.day + 10);
        _month = DateTime(ref.year, ref.month + (delta > 0 ? 1 : 0), 1);
        _windowStart = null;
      }
    });
  }

  /// Défilement horizontal (molette inclinée, pavé tactile) : une semaine par cran, vers la droite =
  /// vers l'avant. Le défilement vertical garde son rôle (faire défiler la page si elle dépasse).
  void _onWheel(Offset delta) {
    if (delta.dx.abs() <= delta.dy.abs()) return; // geste surtout vertical
    _wheelAcc += delta.dx;
    if (_wheelAcc.abs() < 62.5) return; // 50 px jugé trop rapide : ralenti de 20 %
    final dir = _wheelAcc > 0 ? 1 : -1;
    _wheelAcc = 0;
    setState(() {
      if (!_monthView) {
        _anchor = DateTime(_anchor.year, _anchor.month, _anchor.day + 7 * dir);
        return;
      }
      final first = _rows().first.first;
      _windowStart = DateTime(first.year, first.month, first.day + 7 * dir);
      _month = null;
    });
  }

  String _title() {
    if (_monthView) {
      final m = _month;
      if (m == null) {
        final rows = _rows();
        final a = rows.first.first, b = rows.last.last;
        return '${a.day} ${monthsFrShort[a.month - 1]} – ${b.day} ${monthsFrShort[b.month - 1]}';
      }
      final l = monthLabel(m.year, m.month - 1);
      return l[0].toUpperCase() + l.substring(1);
    }
    final days = weekDays(_anchor);
    final a = days.first;
    final b = days.last;
    final left = a.month == b.month ? '${a.day}' : '${a.day} ${monthsFrShort[a.month - 1]}';
    return '$left – ${b.day} ${monthsFrShort[b.month - 1]} ${b.year}';
  }

  // ───────────── Édition ─────────────

  Future<void> _add(PlanKind kind, DateTime day) async {
    final date = await addPlanWithDialog(context, c, kind: kind, date: dateKey(day));
    if (date == null || !mounted) return;
    // Se place sur la date de l'élément créé pour qu'il soit visible.
    final d = parseDateKey(date);
    if (d != null) {
      setState(() {
        _anchor = d;
        _selected = d;
        if (_monthView && !_inRows(d)) {
          _month = DateTime(d.year, d.month, 1);
          _windowStart = null;
        }
      });
    }
  }

  Future<void> _edit(PlanItem p) async {
    final r = await promptPlan(
      context,
      courses: planCourseOptions(c, alsoInclude: p.courseId),
      existing: p,
      date: p.date,
    );
    if (r == null) return;
    if (r.delete) {
      if (!mounted) return;
      final ok = await confirmDialog(
        context,
        title: 'Supprimer « ${p.title} » ?',
        message: p.isExam ? 'Cet examen sera retiré du planning.' : 'Cette révision sera retirée du planning.',
        confirmLabel: 'Supprimer',
        danger: true,
      );
      if (ok) c.store.deletePlan(p.id);
      return;
    }
    c.store.updatePlan(
      p.id,
      kind: r.kind,
      title: r.title,
      courseId: r.courseId,
      date: r.date,
      time: r.time,
      estimatedMinutes: r.estimatedMinutes,
      done: r.done,
    );
  }

  // ───────────── Éléments ─────────────

  String _tooltip(PlanItem p) {
    final parts = <String>[p.title, c.courseLabel(p.courseId)];
    if (p.isExam && p.time != null) parts.add('Examen à ${p.time}');
    if (!p.isExam && p.estimatedMinutes != null) parts.add('Durée estimée : ${estimateLabel(p.estimatedMinutes!)}');
    if (p.done) parts.add('Fait');
    return parts.join('\n');
  }

  /// Éléments du jour [day] des cours visibles (index par jour du contrôleur, mis en cache).
  List<PlanItem> _plansOn(DateTime day) => c.dayIndex.plansOn(dateKey(day));

  /// Temps étudié le jour [day] réparti sur ses éléments ; null pour un jour futur (inchangé).
  DayStudy? _studyOn(DateTime day, List<PlanItem> items) =>
      day.isAfter(_today()) ? null : dayStudy(items, c.dayIndex.studiedOn(dateKey(day)));

  /// Secondes attribuées à la révision [p] dans [study] (null : jour futur).
  int? _fillOf(DayStudy? study, PlanItem p) {
    if (study == null || p.isExam) return null;
    for (final f in study.fills) {
      if (f.plan.id == p.id) return f.seconds;
    }
    return null;
  }

  /// Libellé d'une révision sans temps étudié : « Titre · 6 h » (estimation) ou le titre seul.
  String _revisionLabel(PlanItem p) {
    final est = p.estimatedMinutes;
    return est != null ? '${p.title} · ${estimateLabel(est)}' : p.title;
  }

  /// Ligne « ● Cours ··· 1 h » d'un cours étudié sans révision ce jour-là.
  Widget _studiedLine(String courseId, int seconds, {double fontSize = 11.5}) {
    final g = GaletColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 6, right: 4, bottom: 2, top: 1),
      child: Row(children: [
        courseDot(courseId, size: 7),
        const SizedBox(width: 5),
        Expanded(
          child: Text(c.store.courseById(courseId)?.name ?? '',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: fontSize, color: g.ink)),
        ),
        const SizedBox(width: 4),
        Text(formatMinutesLabel(seconds),
            style: TextStyle(fontSize: fontSize, color: g.muted, fontFeatures: tabularFigures)),
      ]),
    );
  }

  /// Sous les cartes d'un jour (vue semaine, liste du téléphone) : cours étudiés sans révision et
  /// total du jour ; rien pour un jour futur ou sans temps.
  List<Widget> _studiedSummary(DayStudy? study) {
    if (study == null || study.totalSeconds == 0) return const [];
    final g = GaletColors.of(context);
    return [
      const SizedBox(height: 6),
      for (final l in study.unplanned)
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: _studiedLine(l.courseId, l.seconds, fontSize: 13),
        ),
      Padding(
        padding: const EdgeInsets.only(left: 6, top: 2),
        child: Text('Total : ${formatMinutesLabel(study.totalSeconds)}',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: g.ink, fontFeatures: tabularFigures)),
      ),
    ];
  }

  Widget _chip(PlanItem p, {int? seconds}) {
    final scheme = Theme.of(context).colorScheme;
    final exam = p.isExam;
    // Les examens sont l'accent pétale (la braise est réservée au minuteur en marche).
    final bg = exam ? GaletColors.of(context).petale : (p.done ? scheme.surfaceContainerHighest : scheme.secondaryContainer);
    final fg = exam ? GaletColors.of(context).onPetale : (p.done ? scheme.onSurfaceVariant : scheme.onSecondaryContainer);
    // Temps étudié : sur une petite ligne sous le titre (« 3 h 10 / 6 h »), sinon le titre serait coupé.
    final studied = !exam && seconds != null && seconds > 0;
    final label = exam
        ? '${p.time ?? ''} ${p.title}'.trim()
        : studied
            ? p.title
            : _revisionLabel(p);
    final progress = !studied
        ? null
        : p.estimatedMinutes != null
            ? '${formatMinutesLabel(seconds)} / ${estimateLabel(p.estimatedMinutes!)}'
            : formatMinutesLabel(seconds);
    // Remplissage à la couleur du cours : temps étudié ce jour-là / estimation.
    final est = p.estimatedMinutes;
    final ratio = exam || seconds == null || est == null ? 0.0 : (seconds / (est * 60)).clamp(0.0, 1.0);
    final chip = Tooltip(
      message: _tooltip(p),
      waitDuration: const Duration(milliseconds: 400),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Material(
          color: bg,
          clipBehavior: ratio > 0 ? Clip.antiAlias : Clip.none,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9), side: _outline(p)),
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            // Une révision ouvre le minuteur, un examen met en évidence les révisions de son cours ;
            // l'édition passe par appui long ou clic droit.
            onTap: () => exam ? _tapExam(p) : c.openRevision(p),
            onLongPress: exam || _mouseDrag ? () => _edit(p) : null,
            onSecondaryTap: () => _edit(p),
            child: Stack(children: [
              if (ratio > 0)
                Positioned.fill(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: ratio,
                    child: ColoredBox(color: courseColor(p.courseId).withValues(alpha: 0.3)),
                  ),
                ),
              Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: Row(children: [
                courseDot(p.courseId, size: 7),
                const SizedBox(width: 4),
                Icon(exam ? Icons.assignment_outlined : (p.done ? Icons.check_circle_outline : Icons.edit_note), size: 13, color: fg),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: fg,
                      fontWeight: exam ? FontWeight.w600 : FontWeight.w400,
                      decoration: p.done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
              ]),
              ),
              if (progress != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(23, 0, 6, 3),
                  child: Text(progress,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: fg, fontFeatures: tabularFigures)),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
    return _draggable(p, Opacity(opacity: _dimmed(p) ? 0.3 : 1, child: chip), width: 150);
  }

  Widget _weekCard(PlanItem p, {bool fill = false, int? seconds}) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final exam = p.isExam;
    final est = p.estimatedMinutes;
    final studied = !exam && seconds != null && seconds > 0;
    final subtitle = [
      c.courseLabel(p.courseId),
      if (exam && p.time != null) 'à ${p.time}',
      if (studied)
        est != null ? '${formatMinutesLabel(seconds)} / ${estimateLabel(est)}' : formatMinutesLabel(seconds)
      else if (!exam && est != null)
        '~ ${estimateLabel(est)}',
    ].join(' · ');
    final card = SizedBox(
      width: fill ? double.infinity : 300,
      child: Material(
        color: exam ? GaletColors.of(context).petale : scheme.secondaryContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kInnerRadius), side: _outline(p)),
        child: InkWell(
          borderRadius: BorderRadius.circular(kInnerRadius),
          onTap: () => exam ? _tapExam(p) : c.openRevision(p),
          onLongPress: exam || _mouseDrag ? () => _edit(p) : null,
          onSecondaryTap: () => _edit(p),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(children: [
              Icon(exam ? Icons.assignment_outlined : Icons.edit_note, size: 20, color: exam ? GaletColors.of(context).onPetale : scheme.onSecondaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    p.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall?.copyWith(
                      color: exam ? GaletColors.of(context).onPetale : scheme.onSecondaryContainer,
                      decoration: p.done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  Row(children: [
                    courseDot(p.courseId, size: 7),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(color: exam ? GaletColors.of(context).onPetale : scheme.onSecondaryContainer),
                      ),
                    ),
                  ]),
                  // Temps étudié ce jour-là sur ce cours / estimation, à la couleur du cours.
                  if (studied && est != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, right: 8),
                      child: RoundBar(
                        value: seconds / (est * 60),
                        height: 5,
                        color: GaletColors.of(context).courseFill(p.courseId),
                        track: GaletColors.of(context).track,
                      ),
                    ),
                ]),
              ),
              if (!exam)
                Tooltip(
                  message: 'Marquer comme fait',
                  child: Checkbox(
                    value: p.done,
                    onChanged: (v) => c.store.setPlanDone(p.id, v ?? false),
                  ),
                ),
              if (!exam)
                IconButton(
                  tooltip: 'Modifier',
                  icon: Icon(Icons.edit_outlined, size: 18, color: scheme.onSecondaryContainer),
                  onPressed: () => _edit(p),
                ),
            ]),
          ),
        ),
      ),
    );
    return _draggable(p, Opacity(opacity: _dimmed(p) ? 0.3 : 1, child: card), width: fill ? 320 : 300);
  }

  // ───────────── Vues ─────────────

  Widget _monthBody() {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final weeks = _rows();
    final today = _today();
    return Column(children: [
      Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(weekdaysFrShort[(i + 1) % 7], textAlign: TextAlign.center, style: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
            ),
          ),
      ]),
      for (final week in weeks)
        SizedBox(
          height: 124,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final day in week) Expanded(child: _monthCell(day, today)),
          ]),
        ),
    ]);
  }

  Widget _monthCell(DateTime day, DateTime today) => _dropTarget(day, (hover) => _monthCellBody(day, today, hover));

  Widget _monthCellBody(DateTime day, DateTime today, bool hover) {
    final scheme = Theme.of(context).colorScheme;
    final inMonth = _inPeriod(day);
    final isToday = day == today;
    final items = _plansOn(day);
    final study = _studyOn(day, items);
    final lines = study?.unplanned ?? const [];
    final total = study?.totalSeconds ?? 0;
    // Les révisions puis les lignes « cours étudié » se partagent la hauteur de la case (124) :
    // une puce avec du temps étudié a deux lignes. On garde la place de « +N autres » s'il en reste.
    const room = 92.0, chipH = 24.0, studiedChipH = 40.0, lineH = 17.0, moreH = 16.0;
    final heights = [
      for (final p in items) (_fillOf(study, p) ?? 0) > 0 ? studiedChipH : chipH,
      for (final _ in lines) lineH,
    ];
    var fit = 0;
    var used = 0.0;
    while (fit < heights.length) {
      final rest = heights.length - fit - 1;
      if (used + heights[fit] + (rest > 0 ? moreH : 0) > room) break;
      used += heights[fit];
      fit++;
    }
    final shown = items.take(fit).toList();
    final shownLines = lines.take(fit - shown.length).toList();
    final more = items.length + lines.length - shown.length - shownLines.length;
    final g = GaletColors.of(context);
    final base = inMonth ? scheme.surfaceContainerLow : Colors.transparent;
    return Padding(
      key: ValueKey('month-cell-${dateKey(day)}'),
      padding: const EdgeInsets.all(2),
      child: Material(
        color: hover ? g.selected : (total > 0 ? g.dayTint(heatLevel(total ~/ 60)) : base),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kInnerRadius),
          side: isToday ? BorderSide(color: GaletColors.of(context).ink, width: 1.5) : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(kInnerRadius),
          onTap: () => _tapDay(day),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
            child: ClipRect(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.only(left: 4, right: 4, bottom: 3),
                  child: Row(children: [
                    Text(
                      '${day.day}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                        color: inMonth ? scheme.onSurface : scheme.onSurfaceVariant.withValues(alpha: 0.5),
                      ),
                    ),
                    const Spacer(),
                    if (total > 0)
                      Text(
                        formatMinutesLabel(total),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: g.ink,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                  ]),
                ),
                for (final p in shown) _chip(p, seconds: _fillOf(study, p)),
                for (final l in shownLines) _studiedLine(l.courseId, l.seconds),
                if (more > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text('+$more autre${more > 1 ? 's' : ''}', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _weekBody() {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final today = _today();
    return Column(children: [
      for (final day in weekDays(_anchor))
        _dropTarget(day, (hover) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Material(
            color: hover ? GaletColors.of(context).selected : scheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: day == today ? BorderSide(color: GaletColors.of(context).ink, width: 1.5) : BorderSide.none,
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () => _tapDay(day),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: 84,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 6, top: 4),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(weekdaysFrShort[day.weekday % 7], style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant)),
                        Text('${day.day} ${monthsFrShort[day.month - 1]}', style: text.titleSmall),
                      ]),
                    ),
                  ),
                  Expanded(
                    child: Builder(builder: (context) {
                      final items = _plansOn(day);
                      final study = _studyOn(day, items);
                      if (items.isEmpty && (study?.totalSeconds ?? 0) == 0) {
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text('—', style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                        );
                      }
                      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (items.isNotEmpty)
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            for (final p in items) _weekCard(p, seconds: _fillOf(study, p)),
                          ]),
                        ..._studiedSummary(study),
                      ]);
                    }),
                  ),
                ]),
              ),
            ),
          ),
        )),
    ]);
  }

  // ───────────── Vue mois compacte (téléphone / petite fenêtre) ─────────────

  /// Jour affiché sous le calendrier compact : celui choisi s'il est dans la période affichée,
  /// sinon aujourd'hui (s'il y est) ou le premier jour de la semaine ou du mois.
  DateTime _effectiveSelected() {
    final s = _selected;
    if (!_monthView) {
      final days = weekDays(_anchor);
      final t = _today();
      return days.contains(s) ? s! : (days.contains(t) ? t : days.first);
    }
    final m = _month;
    bool shown(DateTime d) => m == null ? _inRows(d) : (d.year == m.year && d.month == m.month);
    if (s != null && shown(s)) return s;
    final t = _today();
    if (shown(t)) return t;
    return m ?? _rows()[1].first;
  }

  /// Jour proposé par défaut aux boutons « Révision » / « Examen ».
  DateTime _defaultDay({required bool compact}) {
    if (compact) return _effectiveSelected();
    if (!_monthView) return _anchor;
    final m = _month;
    final t = _today();
    if (m == null) return _inRows(t) ? t : _rows()[1].first;
    return m.month == t.month && m.year == t.year ? t : m;
  }

  Widget _compactMonthBody() {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final weeks = _rows();
    final today = _today();
    final sel = _effectiveSelected();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(weekdaysFrShort[(i + 1) % 7].substring(0, 1).toUpperCase(),
                  textAlign: TextAlign.center, style: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
            ),
          ),
      ]),
      for (final week in weeks)
        SizedBox(
          height: 52,
          child: Row(children: [
            for (final day in week) Expanded(child: _compactCell(day, today, sel)),
          ]),
        ),
      _dayList(sel),
    ]);
  }

  /// Vue semaine du téléphone : sept jours en rangée (un appui choisit, une révision s'y dépose),
  /// puis la liste du jour choisi.
  Widget _compactWeekBody() {
    final today = _today();
    final sel = _effectiveSelected();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 88,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final day in weekDays(_anchor))
            Expanded(child: _dropTarget(day, (hover) => _compactCellBody(day, today, sel, hover, weekday: true))),
        ]),
      ),
      _dayList(sel),
    ]);
  }

  /// Éléments du jour [day] et temps étudié, sous le calendrier compact.
  Widget _dayList(DateTime day) {
    final text = Theme.of(context).textTheme;
    final items = _plansOn(day);
    final study = _studyOn(day, items);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 16),
      Text(
        '${weekdaysFrShort[day.weekday % 7]} ${day.day} ${monthsFrShort[day.month - 1]}',
        style: text.titleMedium,
      ),
      const SizedBox(height: 8),
      if (items.isEmpty)
        Text('Rien de prévu ce jour-là.', style: text.bodyMedium?.copyWith(color: GaletColors.of(context).muted))
      else
        for (final p in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _weekCard(p, fill: true, seconds: _fillOf(study, p)),
          ),
      ..._studiedSummary(study),
    ]);
  }

  Widget _compactCell(DateTime day, DateTime today, DateTime sel) =>
      _dropTarget(day, (hover) => _compactCellBody(day, today, sel, hover));

  /// Case d'un jour du calendrier compact ; [weekday] : avec le jour de la semaine (vue semaine).
  Widget _compactCellBody(DateTime day, DateTime today, DateTime sel, bool hover, {bool weekday = false}) {
    final g = GaletColors.of(context);
    final inMonth = weekday || _inPeriod(day);
    final isToday = day == today;
    final isSel = day == sel;
    final fg = isSel && !hover ? g.onAccent : (inMonth ? g.ink : g.muted.withValues(alpha: 0.5));
    final items = _plansOn(day);
    final hasExam = items.any((p) => p.isExam);
    final revisions = items.where((p) => !p.isExam).length;
    final allDimmed = items.isNotEmpty && items.every(_dimmed);
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: hover ? g.selected : (isSel ? g.accent : (inMonth ? g.panel : Colors.transparent)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kInnerRadius),
          side: isToday ? BorderSide(color: GaletColors.of(context).ink, width: 1.5) : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(kInnerRadius),
          // Un jour sans élément du cours mis en évidence la désactive ; un jour de ce cours la garde,
          // pour parcourir ses révisions.
          onTap: () => setState(() {
            _selected = day;
            final course = _focusCourseId;
            if (course != null && !items.any((p) => p.courseId == course)) _focusExamId = null;
          }),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (weekday)
              Text(
                weekdaysFrShort[day.weekday % 7].substring(0, 1).toUpperCase(),
                style: TextStyle(fontSize: 13, color: isSel && !hover ? g.onAccent : g.muted),
              ),
            Text(
              '${day.day}',
              style: TextStyle(
                fontSize: weekday ? 20 : 15,
                fontWeight: weekday || isToday || isSel ? FontWeight.w700 : FontWeight.w500,
                color: fg,
              ),
            ),
            const SizedBox(height: 3),
            Opacity(
              opacity: allDimmed ? 0.3 : 1,
              child: SizedBox(
                height: 8,
                child: FittedBox(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (hasExam) _dot(isSel ? fg : g.petale, big: true),
                    for (var i = 0; i < revisions.clamp(0, 3); i++) _dot(isSel ? fg : g.muted),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _dot(Color color, {bool big = false}) => Container(
        width: big ? 8 : 6,
        height: big ? 8 : 6,
        margin: const EdgeInsets.symmetric(horizontal: 1.5),
        decoration: BoxDecoration(color: color, shape: big ? BoxShape.rectangle : BoxShape.circle, borderRadius: big ? BorderRadius.circular(2) : null),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final now = widget.now();
    final next = nextExam(c.store.data, now, courseIds: c.visibleIds);

    return LayoutBuilder(builder: (context, box) {
      final compact = box.maxWidth < 720;
      final pad = compact ? 12.0 : 24.0;
      final nextLine = Text(
        next == null
            ? 'Aucun examen planifié.'
            : 'Prochain examen : ${next.title} — ${c.courseLabel(next.courseId)} · ${daysUntilLabel(daysUntil(next.date, now))}'
                '${next.time != null ? ' à ${next.time}' : ''}',
        style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      );
      final addRevision = OutlinedButton.icon(
        onPressed: () => _add(PlanKind.revision, _defaultDay(compact: compact)),
        icon: const Icon(Icons.edit_note, size: 18),
        label: const Text('Révision'),
      );
      final addExam = OutlinedButton.icon(
        onPressed: () => _add(PlanKind.exam, _defaultDay(compact: compact)),
        icon: const Icon(Icons.assignment_outlined, size: 18),
        label: const Text('Examen'),
      );
      final modeToggle = Segments<bool>(
        items: const [(false, 'Semaine'), (true, 'Mois')],
        selected: _monthView,
        expand: compact,
        onChanged: (month) => setState(() {
          // Au téléphone, le jour choisi reste affiché d'une vue à l'autre.
          if (compact) {
            final day = _effectiveSelected();
            _selected = day;
            _anchor = day;
          }
          _monthView = month;
          if (compact && month && !_inRows(_selected!)) {
            _month = DateTime(_selected!.year, _selected!.month, 1);
            _windowStart = null;
          }
        }),
      );
      final title = Text(_title(), textAlign: TextAlign.center, style: text.titleMedium);

      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, 8, pad, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (compact) ...[
                  // Tablette en portrait : pas de barre du haut pour donner le titre.
                  if (!hasPhoneTopBar(context)) ...[
                    Text('Planning', style: text.headlineMedium),
                    const SizedBox(height: 8),
                  ],
                  Row(children: [Expanded(child: addRevision), const SizedBox(width: 8), Expanded(child: addExam)]),
                  const SizedBox(height: 8),
                  nextLine,
                  const SizedBox(height: 10),
                  modeToggle,
                  const SizedBox(height: 4),
                  Row(children: [
                    IconButton(tooltip: _monthView ? 'Mois précédent' : 'Semaine précédente', icon: const Icon(Icons.chevron_left), onPressed: () => _shift(-1)),
                    Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: title)),
                    IconButton(tooltip: _monthView ? 'Mois suivant' : 'Semaine suivante', icon: const Icon(Icons.chevron_right), onPressed: () => _shift(1)),
                    IconButton(tooltip: "Aujourd'hui", icon: const Icon(Icons.today), onPressed: _backToToday),
                  ]),
                ] else ...[
                  Row(children: [
                    Text('Planning', style: text.headlineMedium),
                    const SizedBox(width: 12),
                    Text(c.quadri.label, style: text.titleMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    const Spacer(),
                    addRevision,
                    const SizedBox(width: 8),
                    addExam,
                  ]),
                  const SizedBox(height: 4),
                  nextLine,
                  const SizedBox(height: 12),
                  Row(children: [
                    modeToggle,
                    const SizedBox(width: 12),
                    IconButton(tooltip: _monthView ? 'Mois précédent' : 'Semaine précédente', icon: const Icon(Icons.chevron_left), onPressed: () => _shift(-1)),
                    SizedBox(width: 190, child: title),
                    IconButton(tooltip: _monthView ? 'Mois suivant' : 'Semaine suivante', icon: const Icon(Icons.chevron_right), onPressed: () => _shift(1)),
                    TextButton(onPressed: _backToToday, child: const Text("Aujourd'hui")),
                  ]),
                ],
                const SizedBox(height: 10),
                Expanded(
                  child: Listener(
                    onPointerSignal: (e) {
                      if (e is PointerScrollEvent && e.scrollDelta.dx.abs() > e.scrollDelta.dy.abs()) {
                        GestureBinding.instance.pointerSignalResolver
                            .register(e, (e) => _onWheel((e as PointerScrollEvent).scrollDelta));
                      }
                    },
                    onPointerPanZoomStart: (_) => _wheelAcc = 0,
                    onPointerPanZoomUpdate: (e) => _onWheel(-e.localPanDelta),
                    child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: _monthView
                        ? (compact ? _compactMonthBody() : _monthBody())
                        : (compact ? _compactWeekBody() : _weekBody()),
                  ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
