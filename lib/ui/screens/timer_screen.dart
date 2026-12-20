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
import '../widgets/timer_disc.dart';

/// Écran du minuteur « Galet » : en-tête, repères du cours, disque, points du cycle, commandes et
/// cartes. Les éléments disparaissent dans l'ordre de [timerLayoutFor] quand la place manque ;
/// en dessous de 440 dp de haut, seul le disque reste et le toucher met en pause / reprend.
class TimerScreen extends StatelessWidget {
  final AppController c;

  /// La liste des cours est affichée à côté du minuteur. Sinon (téléphone, tablette en portrait),
  /// le choix du cours se fait par un bouton qui ouvre une feuille modale.
  final bool sidebarVisible;

  /// Le choix du cours se fait dans la barre du haut (téléphone) : pas de bouton dans l'en-tête.
  final bool topBarPicker;
  const TimerScreen({super.key, required this.c, this.sidebarVisible = true, this.topBarPicker = false});

  // Début de la phase affiché sur la planète : maintenant − temps écoulé, comme pour la séance
  // enregistrée à la fin du bloc. Après une pause, il est donc décalé d'autant (le moteur ne
  // garde pas l'heure de début réelle de la phase).
  String _pomodoroStart(PomodoroEngine p) =>
      _hhmm(p.now().subtract(Duration(milliseconds: (p.elapsedSeconds * 1000).round())));

  _DiscView _pomodoroView() {
    final p = c.pomodoro;
    final s = c.store.data.settings;
    final n = s.blocksBeforeLongBreak;
    final paused = p.paused ? ' · en pause' : '';
    final ready = formatHMS(s.workMin * 60);
    switch (p.phase) {
      case PomoPhase.idle:
        return _DiscView(ready, 'Prêt à démarrer', 0, DiscPhase.work);
      case PomoPhase.work:
        final start = _pomodoroStart(p);
        final rem = p.remainingSeconds;
        if (rem > 0) {
          return _DiscView(formatHMS(rem.ceil()), 'Bloc ${p.blockIndex} sur $n$paused', p.elapsedSeconds / p.totalSeconds,
              DiscPhase.work,
              startPlanet: start, endPlanet: _hhmm(p.now().add(Duration(seconds: rem.ceil()))));
        }
        return _DiscView('+${formatHMS((-rem).floor())}', 'Objectif atteint, le temps continue$paused', 1,
            DiscPhase.overtime,
            startPlanet: start, endPlanet: 'prête');
      case PomoPhase.shortBreak || PomoPhase.longBreak:
        final long = p.phase == PomoPhase.longBreak;
        final rem = p.remainingSeconds;
        return _DiscView(formatHMS(rem.ceil()), '${long ? 'Grande pause' : 'Petite pause'}$paused',
            p.elapsedSeconds / p.totalSeconds, DiscPhase.pause,
            startPlanet: _pomodoroStart(p),
            endPlanet: _hhmm(p.now().add(Duration(seconds: rem.ceil()))));
    }
  }

  _DiscView _flowView() {
    final f = c.flow;
    switch (f.phase) {
      case FlowPhase.working:
        final e = f.elapsedSeconds;
        // Un tour d'anneau par heure : minutes écoulées dans l'heure en cours.
        return _DiscView(formatHMS(e), 'Flow Zone${f.paused ? ' · en pause' : ''}', (e % 3600) / 3600, DiscPhase.flow,
            startPlanet: f.startedAt == null ? null : _hhmm(f.startedAt!));
      case FlowPhase.breakTime:
        final rem = f.breakRemainingSeconds;
        return _DiscView(formatHMS(rem.ceil()), 'Pause méritée',
            f.breakTotalSeconds == 0 ? 0 : 1 - rem / f.breakTotalSeconds, DiscPhase.pause);
      case FlowPhase.idle || FlowPhase.review:
        return const _DiscView('00:00', 'Flow Zone', 0, DiscPhase.flow);
    }
  }

  /// Action du toucher sur le disque quand les commandes sont masquées : pause / reprise, ou
  /// démarrage au repos.
  VoidCallback? _discTap() {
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

  Widget _disc(TimerLayout layout) {
    return ValueListenableBuilder<int>(
      valueListenable: c.tick,
      builder: (context, _, __) {
        final v = c.mode == TimerMode.pomodoro ? _pomodoroView() : _flowView();
        // En pause (y compris en dépassement), rien ne tourne : pas de braise sur le disque.
        final paused = c.mode == TimerMode.pomodoro
            ? c.pomodoro.isRunning && c.pomodoro.paused
            : c.flow.phase == FlowPhase.working && c.flow.paused;
        return TimerDisc(
          size: layout.discSize,
          progress: v.progress,
          phase: v.phase,
          digits: v.digits,
          label: v.label,
          startPlanet: v.startPlanet,
          endPlanet: v.endPlanet,
          showPlanets: layout.planets,
          paused: paused,
          onTap: layout.chrome ? null : _discTap(),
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
          final layout = timerLayoutFor(area, markerLines: markers, compact: compact, markersRow: course != null);
          final square = SizedBox.square(dimension: layout.discSize, child: _disc(layout));
          // Seule la hauteur utile du disque est réservée : la marge de sa boîte déborde.
          final disc = SizedBox(
            key: const ValueKey('disc-space'),
            height: layout.discSpace,
            width: layout.discSize,
            child: OverflowBox(
              minHeight: layout.discSize,
              maxHeight: layout.discSize,
              child: square,
            ),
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
          if (!layout.chrome) return sized(Center(child: disc));
          // En-tête, repères, disque et commandes dans la colonne du minuteur ; les cartes peuvent
          // déborder de chaque côté quand la fenêtre est large ([cardsWidthFor]).
          final column = math.min(box.maxWidth, kTimerColumnWidth);
          return sized(Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: box.maxWidth,
              child: Column(
                children: [
                  SizedBox(
                    height: kHeaderShort,
                    width: column,
                    child: _Header(c: c, course: course, sidebarVisible: sidebarVisible, topBarPicker: topBarPicker),
                  ),
                  if (layout.note && course != null)
                    SizedBox(
                      height: headerHeightFor(markers) - kHeaderShort,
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
                  disc,
                  SizedBox(
                    height: kControlsHeight,
                    width: column,
                    child: _Controls(c: c, course: course, markersVisible: layout.note),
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

/// Contenu du disque pour l'état courant des moteurs.
class _DiscView {
  final String digits;
  final String label;
  final double progress;
  final DiscPhase phase;
  final String? startPlanet;
  final String? endPlanet;
  const _DiscView(this.digits, this.label, this.progress, this.phase, {this.startPlanet, this.endPlanet});
}

String _hhmm(DateTime d) => '${pad2(d.hour)}:${pad2(d.minute)}';

// ───────────────────────── En-tête ─────────────────────────

class _Header extends StatelessWidget {
  final AppController c;
  final Course? course;
  final bool sidebarVisible;
  final bool topBarPicker;
  const _Header({required this.c, required this.course, required this.sidebarVisible, required this.topBarPicker});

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
        child: sidebarVisible || topBarPicker
            ? Text(
                topBarPicker
                    ? 'Choisis un cours en haut pour commencer.'
                    : 'Choisis un cours dans la liste pour commencer.',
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
            if (!sidebarVisible && !topBarPicker && !busy) ...[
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
                  fontFamily: kTitleFont,
                  fontSize: compact ? 28 : 40,
                  height: 1.1,
                  fontWeight: FontWeight.w600,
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
            child: FittedBox(fit: BoxFit.scaleDown, child: _ModePill(c: c)),
          ),
        ],
      ),
    );
  }
}

/// Interrupteur Pomodoro / Flow Zone, bloqué pendant une séance.
class _ModePill extends StatelessWidget {
  final AppController c;
  const _ModePill({required this.c});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    // Le mode ne change pas tant qu'un minuteur tourne (pause Pomodoro comprise).
    final busy = c.timerActive;

    Widget segment(String label, TimerMode m) {
      final selected = c.mode == m;
      final enabled = !busy && !selected;
      return Semantics(
        button: true,
        selected: selected,
        enabled: enabled,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: enabled ? () => c.setMode(m) : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? g.selected : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? g.ink : g.muted.withValues(alpha: busy ? 0.5 : 1),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: g.raised, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          segment('Pomodoro', TimerMode.pomodoro),
          segment('Flow Zone', TimerMode.flow),
        ],
      ),
    );
  }
}

// ───────────────────────── Commandes ─────────────────────────

class _Controls extends StatelessWidget {
  final AppController c;
  final Course? course;

  /// Le panneau des repères est affiché : « + repère » y ouvre un champ, sinon une boîte de dialogue.
  final bool markersVisible;
  const _Controls({required this.c, required this.course, required this.markersVisible});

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

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final hasCourse = c.selectedCourseId != null;
    final s = c.store.data.settings;
    final n = s.blocksBeforeLongBreak;
    final p = c.pomodoro;
    final f = c.flow;
    final courseId = course?.id;

    // Bouton secondaire (gauche) et bouton principal : (icône, info-bulle, action).
    // null : emplacement vide (Flow Zone hors travail).
    final (IconData, String, VoidCallback?)? side;
    final (IconData, String, VoidCallback?) main;
    if (c.mode == TimerMode.pomodoro) {
      side = (Icons.skip_next, 'Passer', p.isRunning ? c.skipPomodoroPhase : null);
      main = switch (p.phase) {
        PomoPhase.idle => (
            Icons.play_arrow,
            'Démarrer le bloc ${p.nextBlockIndex}/$n (${s.workMin} min)',
            hasCourse ? c.startPomodoro : null
          ),
        _ => (p.paused ? Icons.play_arrow : Icons.pause, p.paused ? 'Reprendre' : 'Pause', c.togglePomodoroPause),
      };
    } else {
      side = f.phase == FlowPhase.working ? (Icons.stop, 'Arrêter', c.stopFlow) : null;
      main = switch (f.phase) {
        FlowPhase.working => (
            f.paused ? Icons.play_arrow : Icons.pause,
            f.paused ? 'Reprendre' : 'Pause',
            c.toggleFlowPause
          ),
        FlowPhase.breakTime => (Icons.stop, 'Arrêter la pause', c.stopFlowBreak),
        _ => (Icons.play_arrow, 'Démarrer', hasCourse ? c.startFlow : null),
      };
    }

    return Column(
      children: [
        const SizedBox(height: 10),
        SizedBox(height: 12, child: c.mode == TimerMode.pomodoro ? _CycleDots(p: p, n: n) : null),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (side == null)
              const SizedBox.square(dimension: 56)
            else
              _RoundButton(size: 56, icon: side.$1, tooltip: side.$2, onPressed: side.$3),
            const SizedBox(width: 24),
            _RoundButton(size: 80, icon: main.$1, tooltip: main.$2, onPressed: main.$3, primary: true),
            const SizedBox(width: 24),
            MenuAnchor(
              style: MenuStyle(backgroundColor: WidgetStatePropertyAll(g.raised)),
              builder: (context, menu, _) => _RoundButton(
                size: 56,
                icon: Icons.more_horiz,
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
                MenuItemButton(
                  leadingIcon: const Icon(Icons.bookmark_add_outlined, size: 18),
                  onPressed: courseId == null ? null : () => _newMarker(context, courseId),
                  child: const Text('+ repère'),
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
          ],
        ),
      ],
    );
  }
}

/// Bouton rond : principal (80, braise, lueur) ou secondaire (56, `raised`).
class _RoundButton extends StatelessWidget {
  final double size;
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool primary;
  const _RoundButton({
    required this.size,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.primary = false,
  });

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final bg = primary ? g.braise : g.raised;
    // Encre du disque sur la braise, explicite : la couleur primaire du thème n'est pas la braise.
    final fg = primary ? g.discInk : g.ink;
    final glow = primary && onPressed != null;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: glow ? [BoxShadow(color: g.braise.withValues(alpha: 0.45), blurRadius: 28)] : null,
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon),
        iconSize: primary ? 36 : 26,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          fixedSize: Size.square(size),
          minimumSize: Size.square(size),
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: bg.withValues(alpha: 0.4),
          disabledForegroundColor: fg.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}

/// Un point par bloc du cycle : fait `ink`, en cours `braise`, à faire vide.
class _CycleDots extends StatelessWidget {
  final PomodoroEngine p;
  final int n;
  const _CycleDots({required this.p, required this.n});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    Color color(int i) {
      final done = switch (p.phase) {
        PomoPhase.idle => i < p.nextBlockIndex,
        PomoPhase.work => i < p.blockIndex,
        PomoPhase.shortBreak || PomoPhase.longBreak => i <= p.blockIndex,
      };
      if (done) return g.ink;
      if (p.phase == PomoPhase.work && i == p.blockIndex) return g.braise;
      return g.emptyDot;
    }

    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 1; i <= n; i++)
            Container(
              width: 12,
              height: 12,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(color: color(i), shape: BoxShape.circle),
            ),
        ],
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
            decoration: BoxDecoration(color: g.panel, borderRadius: BorderRadius.circular(22)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Séance terminée',
                    style: TextStyle(fontFamily: kTitleFont, fontSize: 22, fontWeight: FontWeight.w600, color: g.ink)),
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
