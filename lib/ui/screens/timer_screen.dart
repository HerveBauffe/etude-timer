import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/flow.dart';
import '../../core/formatting.dart';
import '../../core/stats.dart';
import '../../core/models.dart';
import '../../core/planning.dart';
import '../../core/pomodoro.dart';
import '../../core/util.dart';
import '../controller.dart';
import '../layout.dart';
import '../theme.dart';
import '../widgets/course_picker.dart';
import '../widgets/dialogs.dart';
import '../widgets/markers_panel.dart';
import '../widgets/motivation_cards.dart';
import '../widgets/segments.dart';
import '../widgets/timer_ring.dart';

/// Écran du minuteur : en-tête, repères du cours, anneau, barres du cycle, commandes et
/// cartes. Les éléments disparaissent dans l'ordre de [timerLayoutFor] quand la place manque ;
/// en dessous de 440 dp de haut, seul l'anneau reste et le toucher met en pause / reprend.
class TimerScreen extends StatelessWidget {
  final AppController c;

  /// La liste des cours est affichée à côté du minuteur. Sinon (téléphone, tablette en portrait),
  /// le choix du cours se fait par un bouton qui ouvre une feuille modale.
  final bool sidebarVisible;

  /// Le choix du cours se fait dans la barre du haut (téléphone) : pas de bouton dans l'en-tête.
  final bool topBarPicker;
  const TimerScreen({super.key, required this.c, this.sidebarVisible = true, this.topBarPicker = false});

  // Début de la phase affiché sous l'anneau : maintenant − temps écoulé, comme pour la séance
  // enregistrée à la fin du bloc. Après une pause, il est donc décalé d'autant (le moteur ne
  // garde pas l'heure de début réelle de la phase).
  String _pomodoroStart(PomodoroEngine p) =>
      _hhmm(p.now().subtract(Duration(milliseconds: (p.elapsedSeconds * 1000).round())));

  _RingView _pomodoroView() {
    final p = c.pomodoro;
    final s = c.store.data.settings;
    final n = s.blocksBeforeLongBreak;
    final paused = p.paused ? ' · en pause' : '';
    final ready = formatHMS(s.workMin * 60);
    switch (p.phase) {
      case PomoPhase.idle:
        return _RingView(ready, 'Prêt à démarrer', 0, RingPhase.work);
      case PomoPhase.work:
        final start = _pomodoroStart(p);
        final rem = p.remainingSeconds;
        if (rem > 0) {
          return _RingView(formatHMS(rem.ceil()), 'Bloc ${p.effectiveBlockIndex} sur $n$paused', p.elapsedSeconds / p.totalSeconds,
              RingPhase.work,
              start: start, end: _hhmm(p.now().add(Duration(seconds: rem.ceil()))));
        }
        return _RingView('+${formatHMS((-rem).floor())}', 'Objectif atteint, le temps continue$paused', 1,
            RingPhase.overtime,
            start: start, end: 'prête');
      case PomoPhase.shortBreak || PomoPhase.longBreak:
        final long = p.phase == PomoPhase.longBreak;
        final rem = p.remainingSeconds;
        return _RingView(formatHMS(rem.ceil()), '${long ? 'Grande pause' : 'Petite pause'}$paused',
            p.elapsedSeconds / p.totalSeconds, RingPhase.pause,
            start: _pomodoroStart(p),
            end: _hhmm(p.now().add(Duration(seconds: rem.ceil()))));
    }
  }

  _RingView _flowView() {
    final f = c.flow;
    switch (f.phase) {
      case FlowPhase.working:
        final start = f.startedAt == null ? null : _hhmm(f.startedAt!);
        final paused = f.paused ? ' · en pause' : '';
        final goal = f.goal;
        if (goal != null) {
          final rem = f.goalRemainingSeconds;
          if (rem <= 0) {
            return _RingView('+${formatHMS((-rem).floor())}', 'Objectif atteint, le temps continue$paused', 1,
                RingPhase.overtime, start: start);
          }
          return _RingView(formatHMS(rem.ceil()), '${goal.label}$paused', f.goalProgress, RingPhase.flow,
              start: start, end: _hhmm(f.now().add(Duration(seconds: rem.ceil()))));
        }
        final e = f.elapsedSeconds;
        // Un tour d'anneau par heure : minutes écoulées dans l'heure en cours.
        return _RingView(formatHMS(e), 'Flow Zone$paused', (e % 3600) / 3600, RingPhase.flow, start: start);
      case FlowPhase.breakTime:
        final rem = f.breakRemainingSeconds;
        return _RingView(formatHMS(rem.ceil()), 'Pause méritée',
            f.breakTotalSeconds == 0 ? 0 : 1 - rem / f.breakTotalSeconds, RingPhase.pause);
      case FlowPhase.idle || FlowPhase.review:
        final goal = f.goal;
        final rem = f.goalRemainingSeconds;
        if (goal == null || rem <= 0) return const _RingView('00:00', 'Flow Zone', 0, RingPhase.flow);
        // Au repos, le temps jusqu'à une heure de fin s'affiche à la minute.
        return _RingView(formatHMS((rem / 60).ceil() * 60), goal.label, 0, RingPhase.flow);
    }
  }

  /// Action du toucher sur l'anneau quand les commandes sont masquées : pause / reprise, ou
  /// démarrage au repos.
  VoidCallback? _ringTap() {
    final hasCourse = c.selectedCourseId != null;
    if (c.mode == TimerMode.pomodoro) {
      if (c.pomodoro.isRunning) return c.toggleSessionPause;
      return hasCourse ? c.startPomodoro : null;
    }
    return switch (c.flow.phase) {
      FlowPhase.working => c.toggleSessionPause,
      FlowPhase.idle => hasCourse ? c.startFlow : null,
      _ => null,
    };
  }

  _RingView _view() => c.mode == TimerMode.pomodoro ? _pomodoroView() : _flowView();

  /// Heures sous l'anneau : « 14:05 → 14:30 », ou « Commencé à 14:05 » quand la fin est ouverte.
  Widget _times(BuildContext context) {
    final g = GaletColors.of(context);
    return ValueListenableBuilder<int>(
      valueListenable: c.tick,
      builder: (context, _, __) => Text(
        _view().times,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 15, color: g.muted),
      ),
    );
  }

  Widget _ring(TimerLayout layout) {
    return ValueListenableBuilder<int>(
      valueListenable: c.tick,
      builder: (context, _, __) {
        final v = _view();
        // En pause (y compris en dépassement), rien ne tourne : pas de braise sur l'anneau.
        final paused = c.mode == TimerMode.pomodoro
            ? c.pomodoro.isRunning && c.pomodoro.paused
            : c.flow.phase == FlowPhase.working && c.flow.paused;
        return TimerRing(
          size: layout.ringSize,
          progress: v.progress,
          phase: v.phase,
          digits: v.digits,
          label: v.label,
          paused: paused,
          onTap: layout.chrome ? null : _ringTap(),
          semanticsLabel: '${v.digits}, ${v.label}',
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = isCompactWidth(context);
    final course = c.store.courseById(c.activeCourseId);
    final markers = course == null ? 0 : c.store.openNotesFor(course.id).length;
    final inReview = c.mode == TimerMode.flow && c.flow.phase == FlowPhase.review;
    return CoursePickerShortcuts(
      c: c,
      onSearch: () => sidebarVisible ? c.courseSearchFocus.requestFocus() : showCoursePickerSheet(context, c, searchFocused: true),
      // Focus de repli pour que les raccourcis marchent même sans champ focalisé.
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        child: _body(compact, course, markers, inReview),
      ),
    );
  }

  Widget _body(bool compact, Course? course, int markers, bool inReview) {
    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 14 : 24, 12, compact ? 14 : 24, 12),
      child: LayoutBuilder(
        builder: (context, box) {
          if (inReview) return _FlowReview(c: c);
          // Clavier logiciel ouvert : le Scaffold rétrécit le corps (et retire l'encart de son
          // MediaQuery). La disposition est calculée sur la hauteur sans clavier, sinon le panneau
          // des repères en saisie serait démonté (focus perdu, clavier refermé) ; le bas de l'écran
          // passe simplement sous le clavier.
          final view = View.of(context);
          final keyboard = view.viewInsets.bottom / view.devicePixelRatio;
          final area = Size(box.maxWidth, box.maxHeight + keyboard);
          final layout = timerLayoutFor(area,
              markerLines: markers,
              compact: compact,
              markersRow: course != null,
              header: topBarPicker ? kHeaderPhone : kHeaderShort);
          final ring = SizedBox(
            key: const ValueKey('ring-space'),
            height: layout.ringSpace,
            child: Center(child: _ring(layout)),
          );
          // Même arbre avec ou sans clavier : sinon le panneau serait recréé et sa saisie perdue.
          Widget sized(Widget child) => ClipRect(
                clipBehavior: keyboard > 0 ? Clip.hardEdge : Clip.none,
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: area.height,
                  maxHeight: area.height,
                  child: child,
                ),
              );
          if (!layout.chrome) return sized(Center(child: ring));
          // En-tête, repères, anneau et commandes dans la colonne du minuteur ; les cartes peuvent
          // déborder de chaque côté quand la fenêtre est large ([cardsWidthFor]).
          final column = math.min(box.maxWidth, kTimerColumnWidth);
          return sized(Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: box.maxWidth,
              child: Column(
                children: [
                  SizedBox(
                    height: topBarPicker ? kHeaderPhone : kHeaderShort,
                    width: column,
                    child: topBarPicker
                        ? Align(alignment: Alignment.topCenter, child: _ModeChoice(c: c, expand: true))
                        : _Header(c: c, course: course, sidebarVisible: sidebarVisible),
                  ),
                  if (layout.note && course != null)
                    SizedBox(
                      height: markersHeightFor(markers),
                      width: column,
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: MarkersPanel(
                            key: ValueKey('repères-${course.id}'),
                            c: c,
                            courseId: course.id,
                            // Pendant une pause Pomodoro, les repères sont mis en avant.
                            emphasize: c.mode == TimerMode.pomodoro && c.pomodoro.isBreak,
                          ),
                        ),
                      ),
                    ),
                  // Grande hauteur (tablette) : la place en trop se partage de part et d'autre.
                  const Spacer(),
                  ring,
                  if (layout.times) SizedBox(height: kTimesHeight, child: Center(child: _times(context))),
                  SizedBox(
                    height: kControlsHeight,
                    width: column,
                    child: _Controls(c: c, course: course, markersVisible: layout.note, phase: () => _view().phase),
                  ),
                  const Spacer(),
                  if (layout.cards)
                    SizedBox(
                      height: layout.cardsHeight,
                      width: compact ? column : cardsWidthFor(box.maxWidth),
                      child: MotivationCards(c: c, compact: compact),
                    ),
                ],
              ),
            ),
          ));
        },
      ),
    );
  }
}

/// Contenu de l'anneau pour l'état courant des moteurs.
class _RingView {
  final String digits;
  final String label;
  final double progress;
  final RingPhase phase;
  final String? start;
  final String? end;
  const _RingView(this.digits, this.label, this.progress, this.phase, {this.start, this.end});

  String get times => switch ((start, end)) {
        (null, _) => '',
        (final s?, null) => 'Commencé à $s',
        (final s?, 'prête') => 'Commencé à $s · pause prête',
        (final s?, final e?) => '$s → $e',
      };
}

String _hhmm(DateTime d) => '${pad2(d.hour)}:${pad2(d.minute)}';

// ───────────────────────── En-tête ─────────────────────────

class _Header extends StatelessWidget {
  final AppController c;
  final Course? course;
  final bool sidebarVisible;
  const _Header({required this.c, required this.course, required this.sidebarVisible});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final compact = isCompactWidth(context);
    final course = this.course;
    final busy = c.busy;

    Widget title;
    if (course == null) {
      title = Align(
        alignment: Alignment.centerLeft,
        child: sidebarVisible
            ? Text(
                'Choisis un cours dans la liste pour commencer.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 15, color: g.muted),
              )
            : FilledButton.tonalIcon(
                onPressed: () => showCoursePickerSheet(context, c),
                icon: const Icon(Icons.menu_book_outlined, size: 18),
                label: Text('Choisir un cours · ${c.quadri.label}', overflow: TextOverflow.ellipsis),
              ),
      );
    } else {
      final ue = c.store.ueById(course.ueId);
      title = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Flexible(
              child: Text(ue?.name ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, height: 1.2, color: g.muted)),
            ),
            if (!sidebarVisible && !busy) ...[
              const SizedBox(width: 8),
              Flexible(
                child: TextButton.icon(
                  onPressed: () => showCoursePickerSheet(context, c),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 22),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.swap_horiz, size: 16),
                  label: const Text('Changer',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13)),
                ),
              ),
            ],
          ]),
          Row(children: [
            courseDot(course.id, size: 16),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                course.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: compact ? 28 : 40,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                  color: g.ink,
                ),
              ),
            ),
          ]),
        ],
      );
    }

    // Première révision prévue (aujourd'hui/demain) pour un autre cours que l'actif.
    final suggestion = busy
        ? null
        : suggestedRevisions(c.store.data, c.store.now(), courseIds: pickerListedIds(c))
            .where((p) => p.courseId != c.activeCourseId && c.store.courseById(p.courseId) != null)
            .firstOrNull;

    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          Expanded(child: title),
          if (suggestion != null) ...[
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: math.min(220, box.maxWidth * 0.3)),
              child: ActionChip(
                key: const ValueKey('revision-prevue'),
                avatar: const Icon(Icons.edit_note, size: 16),
                label: Text(
                  'Révision prévue : ${c.store.courseById(suggestion.courseId)!.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onPressed: () => c.selectCourse(suggestion.courseId),
              ),
            ),
          ],
          const SizedBox(width: 12),
          // Le sélecteur de mode se réduit plutôt que de pousser le titre hors de l'écran.
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
            child: FittedBox(fit: BoxFit.scaleDown, child: _ModeChoice(c: c)),
          ),
        ],
      ),
    );
  }
}

/// Choix Pomodoro / Flow Zone, bloqué tant qu'un minuteur tourne (pause Pomodoro comprise).
class _ModeChoice extends StatelessWidget {
  final AppController c;
  final bool expand;
  const _ModeChoice({required this.c, this.expand = false});

  @override
  Widget build(BuildContext context) => Segments<TimerMode>(
        items: const [(TimerMode.pomodoro, 'Pomodoro'), (TimerMode.flow, 'Flow Zone')],
        selected: c.mode,
        onChanged: c.timerActive ? null : c.setMode,
        expand: expand,
      );
}

// ───────────────────────── Commandes ─────────────────────────

class _Controls extends StatelessWidget {
  final AppController c;
  final Course? course;

  /// Le panneau des repères est affiché : ⋯ → « Repère » y ouvre un champ, sinon une boîte de dialogue.
  final bool markersVisible;

  /// Phase courante : couleur du bouton principal et du bloc en cours.
  final RingPhase Function() phase;
  const _Controls({required this.c, required this.course, required this.markersVisible, required this.phase});

  Future<void> _newMarker(BuildContext context, String courseId) async {
    if (markersVisible) {
      c.requestNewMarker();
      return;
    }
    final text = await promptText(
      context,
      title: 'Nouveau repère',
      message: 'Où tu en es, pour la prochaine fois (page, chapitre, exercice…).',
      label: 'Repère',
      confirmLabel: 'Enregistrer',
    );
    if (text != null && text.isNotEmpty) c.addNote(courseId, text);
  }

  Future<void> _quickTime(BuildContext context, String courseId) async {
    final r = await promptDuration(
      context,
      title: 'Ajouter du temps manuellement',
      message: "Utile si tu as oublié de lancer ou d'arrêter le minuteur.",
    );
    if (r != null) c.store.addManualTime(courseId: courseId, seconds: r.minutes * 60, date: r.date);
  }

  Future<void> _goalUntil(BuildContext context) async {
    final from = c.flow.goal?.until ?? c.flow.now().add(const Duration(hours: 1));
    final t = await showTimePicker(
      context: context,
      helpText: "Travailler jusqu'à",
      initialTime: TimeOfDay.fromDateTime(from),
      builder: (ctx, child) =>
          MediaQuery(data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (t != null) c.setFlowGoalUntil(t.hour, t.minute);
  }

  /// Choix de l'objectif Flow : bouton de gauche au repos, ⋯ → « Objectif » pendant une séance.
  List<Widget> _goalItems(BuildContext context) {
    final f = c.flow;
    final goal = f.goal;
    Widget item(String label, bool on, VoidCallback? onPressed) => MenuItemButton(
          leadingIcon: Icon(Icons.check_rounded, size: 18, color: on ? null : Colors.transparent),
          onPressed: onPressed,
          child: Text(label),
        );
    return [
      for (final m in const [30, 45, 60, 90, 120])
        item(
          formatMinutesLabel(m * 60),
          goal?.seconds == m * 60,
          // Durée déjà dépassée par la séance en cours : sans effet utile.
          f.elapsedSeconds >= m * 60 ? null : () => c.setFlowGoal(FlowGoal.duration(m * 60)),
        ),
      item(goal?.until == null ? "Jusqu'à une heure…" : '${goal!.label}…', goal?.until != null,
          () => _goalUntil(context)),
      if (goal != null) item('Sans objectif', false, () => c.setFlowGoal(null)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final hasCourse = c.selectedCourseId != null;
    final s = c.store.data.settings;
    final n = s.blocksBeforeLongBreak;
    final p = c.pomodoro;
    final f = c.flow;
    final courseId = course?.id;

    // Bouton secondaire (gauche) : (icône, info-bulle, action) ; principal : avec un libellé court.
    // null : bouton « Objectif » (Flow Zone hors travail).
    final (IconData, String, VoidCallback?)? side;
    final (IconData, String, String, VoidCallback?) main;
    if (c.mode == TimerMode.pomodoro) {
      side = (Icons.skip_next_rounded, 'Passer', p.isRunning ? c.skipPomodoroPhase : null);
      main = switch (p.phase) {
        PomoPhase.idle => (
            Icons.play_arrow_rounded,
            'Démarrer',
            'Démarrer le bloc ${p.effectiveBlockIndex}/$n (${s.workMin} min)',
            hasCourse ? c.startPomodoro : null
          ),
        _ => (
            p.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            p.paused ? 'Reprendre' : 'Pause',
            p.paused ? 'Reprendre' : 'Pause',
            c.togglePomodoroPause
          ),
      };
    } else {
      side = f.phase == FlowPhase.working ? (Icons.stop_rounded, 'Arrêter', c.stopFlow) : null;
      main = switch (f.phase) {
        FlowPhase.working => (
            f.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            f.paused ? 'Reprendre' : 'Pause',
            f.paused ? 'Reprendre' : 'Pause',
            c.toggleFlowPause
          ),
        FlowPhase.breakTime => (Icons.stop_rounded, 'Arrêter', 'Arrêter la pause', c.stopFlowBreak),
        _ => (Icons.play_arrow_rounded, 'Démarrer', 'Démarrer', hasCourse ? c.startFlow : null),
      };
    }

    return _PhaseBuilder(
      c: c,
      phase: phase,
      builder: (context, phase) => Column(children: [
        const SizedBox(height: 6),
        SizedBox(height: 8, child: c.mode == TimerMode.pomodoro ? _CycleBars(p: p, n: n, current: phase.colors(g).$1) : null),
        const SizedBox(height: 12),
        Container(
          height: 72,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: g.panel, borderRadius: BorderRadius.circular(36)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (side == null)
              MenuAnchor(
                builder: (context, menu, _) => _SideButton(
                  icon: f.goal == null ? Icons.outlined_flag_rounded : Icons.flag_rounded,
                  tooltip: 'Objectif',
                  selected: f.goal != null,
                  onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                ),
                menuChildren: _goalItems(context),
              )
            else
              _SideButton(icon: side.$1, tooltip: side.$2, onPressed: side.$3),
            const SizedBox(width: 6),
            Flexible(
              child: _MainButton(
                  icon: main.$1, label: main.$2, tooltip: main.$3, onPressed: main.$4, colors: phase.colors(g)),
            ),
            const SizedBox(width: 6),
            MenuAnchor(
              builder: (context, menu, _) => _SideButton(
                icon: Icons.more_horiz_rounded,
                tooltip: "Plus d'actions",
                onPressed: () => menu.isOpen ? menu.close() : menu.open(),
              ),
              menuChildren: [
                if (c.mode == TimerMode.pomodoro && p.isRunning)
                  MenuItemButton(
                    leadingIcon: const Icon(Icons.stop_circle_outlined, size: 18),
                    onPressed: c.stopPomodoro,
                    child: const Text('Arrêter'),
                  ),
                if (c.mode == TimerMode.flow && f.phase == FlowPhase.working)
                  SubmenuButton(
                    leadingIcon: const Icon(Icons.outlined_flag_rounded, size: 18),
                    menuChildren: _goalItems(context),
                    child: const Text('Objectif'),
                  ),
                MenuItemButton(
                  leadingIcon: const Icon(Icons.bookmark_add_outlined, size: 18),
                  onPressed: courseId == null ? null : () => _newMarker(context, courseId),
                  child: const Text('Repère'),
                ),
                MenuItemButton(
                  leadingIcon: const Icon(Icons.more_time, size: 18),
                  onPressed: courseId == null ? null : () => _quickTime(context, courseId),
                  child: const Text('Temps'),
                ),
                MenuItemButton(
                  leadingIcon: const Icon(Icons.history, size: 18),
                  onPressed: courseId == null ? null : () => _showHistory(context, c, courseId),
                  child: const Text('Historique'),
                ),
              ],
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Reconstruit [builder] quand la phase change (fin d'un bloc à l'horloge), pas à chaque seconde.
class _PhaseBuilder extends StatefulWidget {
  final AppController c;
  final RingPhase Function() phase;
  final Widget Function(BuildContext, RingPhase) builder;
  const _PhaseBuilder({required this.c, required this.phase, required this.builder});

  @override
  State<_PhaseBuilder> createState() => _PhaseBuilderState();
}

class _PhaseBuilderState extends State<_PhaseBuilder> {
  late RingPhase _phase = widget.phase();

  @override
  void initState() {
    super.initState();
    widget.c.tick.addListener(_check);
  }

  @override
  void didUpdateWidget(_PhaseBuilder old) {
    super.didUpdateWidget(old);
    if (old.c != widget.c) {
      old.c.tick.removeListener(_check);
      widget.c.tick.addListener(_check);
    }
    _phase = widget.phase();
  }

  @override
  void dispose() {
    widget.c.tick.removeListener(_check);
    super.dispose();
  }

  void _check() {
    final now = widget.phase();
    if (now != _phase) setState(() => _phase = now);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _phase);
}

/// Bouton secondaire : rond, contour seul.
class _SideButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// Un choix est actif (objectif Flow) : fond plein.
  final bool selected;
  const _SideButton({required this.icon, required this.tooltip, required this.onPressed, this.selected = false});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon),
      iconSize: 26,
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(56),
        minimumSize: const Size.square(56),
        backgroundColor: selected ? g.selected : null,
        foregroundColor: g.ink,
        disabledForegroundColor: g.ink.withValues(alpha: 0.4),
        side: BorderSide(color: g.outline, width: 1.5),
      ),
    );
  }
}

/// Bouton principal : large pilule à la couleur de la phase, avec un libellé.
class _MainButton extends StatelessWidget {
  final IconData icon;
  final String label, tooltip;
  final VoidCallback? onPressed;
  final (Color, Color) colors;
  const _MainButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onPressed,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = colors;
    return Tooltip(
      message: tooltip,
      child: FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 28),
        label: Text(label, maxLines: 1, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2)),
        style: FilledButton.styleFrom(
          fixedSize: const Size(168, 56),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: bg.withValues(alpha: 0.4),
          disabledForegroundColor: fg.withValues(alpha: 0.6),
          textStyle: const TextStyle(fontFamily: kAppFont, fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// Une barre par bloc du cycle : fait `ink`, en cours [current], à faire vide.
class _CycleBars extends StatelessWidget {
  final PomodoroEngine p;
  final int n;
  final Color current;
  const _CycleBars({required this.p, required this.n, required this.current});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    Color color(int i) {
      final done = switch (p.phase) {
        PomoPhase.idle => i < p.effectiveBlockIndex,
        PomoPhase.work => i < p.effectiveBlockIndex,
        PomoPhase.shortBreak || PomoPhase.longBreak => !p.awayTooLong && i <= p.blockIndex,
      };
      if (done) return g.ink;
      if (p.phase == PomoPhase.work && i == p.effectiveBlockIndex) return current;
      return g.emptyDot;
    }

    return ExcludeSemantics(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: math.min(260, n * 40)),
        child: Row(children: [
          for (var i = 1; i <= n; i++)
            Expanded(
              child: Container(
                height: 7,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(color: color(i), borderRadius: BorderRadius.circular(4)),
              ),
            ),
        ]),
      ),
    );
  }
}

// ───────────────────────── Bilan Flow Zone ─────────────────────────

class _FlowReview extends StatelessWidget {
  final AppController c;
  const _FlowReview({required this.c});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final secs = c.flow.reviewSeconds;
    final pct = c.store.data.settings.flowBreakPercent;
    final earned = c.flow.earnedBreakSeconds(secs);
    final courseId = c.store.courseById(c.activeCourseId)?.id;
    // Le bilan défile si la fenêtre est très basse.
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: g.panel, borderRadius: BorderRadius.circular(kCardRadius)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Séance terminée',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: g.ink)),
                const SizedBox(height: 12),
                Text(formatHMS(secs), style: timerDigitsStyle(context, size: 56).copyWith(color: g.ink)),
                const SizedBox(height: 4),
                Text('de travail', style: TextStyle(fontSize: 14, color: g.muted)),
                const SizedBox(height: 10),
                Text('+ ${formatHMS(earned)} de pause méritée ($pct %)',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: g.petaleText)),
                if (courseId != null) ...[
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Où tu en es', style: TextStyle(fontSize: 13, color: g.muted)),
                  ),
                  const SizedBox(height: 6),
                  MarkersPanel(c: c, courseId: courseId, emphasize: true),
                ],
                const SizedBox(height: 16),
                Wrap(spacing: 12, runSpacing: 8, alignment: WrapAlignment.center, children: [
                  OutlinedButton(
                    onPressed: () => c.confirmFlowReview(withBreak: false),
                    child: const Text('Enregistrer sans pause'),
                  ),
                  FilledButton(
                    onPressed: () => c.confirmFlowReview(withBreak: true),
                    child: const Text('Enregistrer et lancer la pause'),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Historique ─────────────────────────

/// Feuille « Historique » : une ligne par jour (total du cours), avec correction (✎) et suppression.
Future<void> _showHistory(BuildContext context, AppController c, String courseId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.75,
      child: ListenableBuilder(
        listenable: c,
        builder: (context, _) => _History(c: c, courseId: courseId),
      ),
    ),
  );
}

class _History extends StatelessWidget {
  final AppController c;
  final String courseId;
  const _History({required this.c, required this.courseId});

  Future<void> _edit(BuildContext context, DayTotal d) async {
    final initial = (d.seconds / 60).round().clamp(1, 24 * 60);
    final r = await promptDuration(
      context,
      title: 'Corriger le total du jour',
      initialMinutes: initial,
      initialDate: d.date,
      confirmLabel: 'Mettre à jour',
      lockDate: true,
    );
    if (r == null) return;
    // Total inchangé : on garde les secondes exactes.
    c.store.setDayTotal(courseId, d.date, r.minutes == initial ? d.seconds : r.minutes * 60);
  }

  Future<void> _delete(BuildContext context, DayTotal d) async {
    final ok = await confirmDialog(
      context,
      title: 'Supprimer ce jour ?',
      message: 'Tout le temps de ce jour pour ce cours sera supprimé. Cette action est définitive.',
      confirmLabel: 'Supprimer',
      danger: true,
    );
    if (ok) c.store.deleteDay(courseId, d.date);
  }

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final items = dailyTotalsForCourse(c.store.data, courseId);
    final name = c.store.courseById(courseId)?.name ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('Historique · $name', style: Theme.of(context).textTheme.titleMedium),
        ),
        Expanded(
          child: items.isEmpty
              ? Center(child: Text('Aucune séance pour ce cours.', style: TextStyle(color: g.muted)))
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(indent: 16, endIndent: 16),
                  itemBuilder: (context, i) => _row(context, items[i], g),
                ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, DayTotal d, GaletColors g) {
    return ListTile(
      leading: Icon(Icons.timer_outlined, color: g.muted),
      title: Text(relativeDate('${d.date}T12:00:00')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Text(formatMinutesLabel(d.seconds), style: const TextStyle(fontFeatures: tabularFigures)),
          ),
          IconButton(
            tooltip: 'Corriger le total du jour',
            icon: const Icon(Icons.edit_outlined, size: 20),
            onPressed: () => _edit(context, d),
          ),
          IconButton(
            tooltip: 'Supprimer ce jour',
            icon: const Icon(Icons.close, size: 20),
            onPressed: () => _delete(context, d),
          ),
        ],
      ),
    );
  }
}
