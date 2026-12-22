import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models.dart';
import '../../core/motivation.dart';
import '../../core/planning.dart';
import '../../core/stats.dart';
import '../../core/timetable.dart';
import '../../core/util.dart';
import '../controller.dart';
import '../screens/timetable_links_screen.dart';
import '../theme.dart';

const _kExamDays = 30;

/// Raccourcis du sélecteur de cours, à poser autour de la vue minuteur (et du panneau/de la feuille) :
/// Ctrl+K cherche un cours, Alt+1…3 choisissent l'un des cours récents.
class CoursePickerShortcuts extends StatelessWidget {
  final AppController c;

  /// Action de Ctrl+K ; par défaut, donne le focus au champ du panneau.
  final VoidCallback onSearch;

  /// Appelé après un choix par Alt+N (ex. fermer la feuille).
  final VoidCallback? onSelected;
  final Widget child;
  const CoursePickerShortcuts({
    super.key,
    required this.c,
    required this.onSearch,
    this.onSelected,
    required this.child,
  });

  void _pickRecent(int i) {
    if (c.busy) return;
    final ids = recentCourseIds(c.store.data, pickerListedIds(c));
    if (i >= ids.length) return;
    c.selectCourse(ids[i]);
    onSelected?.call();
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): onSearch,
        const SingleActivator(LogicalKeyboardKey.digit1, alt: true): () => _pickRecent(0),
        const SingleActivator(LogicalKeyboardKey.digit2, alt: true): () => _pickRecent(1),
        const SingleActivator(LogicalKeyboardKey.digit3, alt: true): () => _pickRecent(2),
      },
      child: child,
    );
  }
}

/// Cours listés par le sélecteur : ceux du filtre, plus le cours actif même masqué par le filtre.
Set<String> pickerListedIds(AppController c) {
  final ids = {...c.visibleIds};
  final active = c.activeCourseId;
  if (active != null && c.store.courseById(active) != null) ids.add(active);
  return ids;
}

/// Colonne « Cours » à gauche du minuteur (bureau), 296 de large.
class CoursePickerPanel extends StatelessWidget {
  final AppController c;
  const CoursePickerPanel({super.key, required this.c});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    return CoursePickerShortcuts(
      c: c,
      onSearch: c.courseSearchFocus.requestFocus,
      child: Container(
        width: 296,
        decoration: BoxDecoration(color: g.panel, borderRadius: BorderRadius.circular(kCardRadius)),
        child: CoursePickerBody(c: c, searchFocus: c.courseSearchFocus),
      ),
    );
  }
}

/// Feuille modale du sélecteur (téléphone, fenêtre étroite). [searchFocused] : champ focalisé à l'ouverture.
Future<void> showCoursePickerSheet(BuildContext context, AppController c, {bool searchFocused = false}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) {
      void close() => Navigator.of(sheetContext).pop();
      return CoursePickerShortcuts(
        c: c,
        onSearch: () {}, // le champ de la feuille a déjà le focus
        onSelected: close,
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.85,
          child: CoursePickerBody(c: c, autofocusSearch: searchFocused, onSelected: close),
        ),
      );
    },
  );
}

/// Contenu commun : recherche, récents, cours par UE.
class CoursePickerBody extends StatefulWidget {
  final AppController c;
  final FocusNode? searchFocus;
  final bool autofocusSearch;
  final VoidCallback? onSelected;
  const CoursePickerBody({super.key, required this.c, this.searchFocus, this.autofocusSearch = false, this.onSelected});

  @override
  State<CoursePickerBody> createState() => _CoursePickerBodyState();
}

class _CoursePickerBodyState extends State<CoursePickerBody> {
  final _query = TextEditingController();
  bool _archivesOpen = false;

  AppController get c => widget.c;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _select(String id) {
    if (c.busy) return;
    c.selectCourse(id);
    widget.onSelected?.call();
  }

  /// UE avec leurs cours listés (filtrés par la recherche), triées par nom.
  List<(UE, List<Course>)> _groups(Set<String> listed, String q, {required bool archived}) {
    final d = c.store.data;
    final out = <(UE, List<Course>)>[];
    for (final u in d.ues.where((u) => u.archived == archived)) {
      final ueMatch = q.isNotEmpty && foldAccents(u.name).contains(q);
      final cs =
          d.courses
              .where(
                (x) =>
                    x.ueId == u.id &&
                    listed.contains(x.id) &&
                    (q.isEmpty || ueMatch || foldAccents(x.name).contains(q)),
              )
              .toList()
            ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      if (cs.isNotEmpty) out.add((u, cs));
    }
    out.sort((a, b) => a.$1.name.toLowerCase().compareTo(b.$1.name.toLowerCase()));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final d = c.store.data;
        final listed = pickerListedIds(c);
        // Horloge de l'appli (injectable), comme les cartes de motivation.
        final now = c.store.now();
        final today = dateKey(now);
        final todaySecs = <String, int>{};
        for (final s in workSessions(d)) {
          if (s.date == today) todaySecs[s.courseId] = (todaySecs[s.courseId] ?? 0) + s.seconds;
        }
        final examDays = <String, int>{};
        for (final id in listed) {
          final e = nextExam(d, now, courseIds: {id});
          if (e == null) continue;
          final n = daysUntil(e.date, now);
          if (n >= 0 && n <= _kExamDays) examDays[id] = n;
        }
        return ValueListenableBuilder<TextEditingValue>(
          valueListenable: _query,
          builder: (context, value, _) {
            final q = foldAccents(value.text.trim());
            final recents = recentCourseIds(d, listed);
            final planned = q.isEmpty ? suggestedRevisions(d, now, courseIds: listed) : const <PlanItem>[];
            // Cours d'aujourd'hui selon l'horaire ECAM (sans filtre de quadrimestre).
            final today = q.isEmpty ? todayRows(c.timetable, d, now) : const <TodayRow>[];
            final active = _groups(listed, q, archived: false);
            final archived = _groups(listed, q, archived: true);
            // En recherche, les archives sont dépliées d'office.
            final showArchives = _archivesOpen || q.isNotEmpty;
            Widget row(Course x) => _CourseRow(
              course: x,
              selected: c.activeCourseId == x.id,
              enabled: !c.busy,
              seconds: todaySecs[x.id] ?? 0,
              examDays: examDays[x.id],
              onTap: () => _select(x.id),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: _SearchPill(controller: _query, focus: widget.searchFocus, autofocus: widget.autofocusSearch),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                    children: [
                      if (today.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
                          child: Text("Aujourd'hui", style: TextStyle(fontSize: 13, color: g.muted)),
                        ),
                        for (final r in today)
                          if (r.courseId case final id? when c.store.courseById(id) != null)
                            KeyedSubtree(key: ValueKey('today-$id'), child: row(c.store.courseById(id)!))
                          else
                            _UnlinkedTodayRow(
                              label: r.label,
                              onTap: r.code == null ? null : () => TimetableLinksScreen.open(context, c, focusCode: r.code),
                            ),
                        const SizedBox(height: 4),
                      ],
                      if (q.isEmpty && planned.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
                          child: Text('Prévu', style: TextStyle(fontSize: 13, color: g.muted)),
                        ),
                        for (final p in planned)
                          if (c.store.courseById(p.courseId) case final pc?)
                            _PlannedRow(
                              key: ValueKey('prevu-${p.id}'),
                              title: '${p.title} · ${pc.name}',
                              when: daysUntilLabel(daysUntil(p.date, now)),
                              courseId: pc.id,
                              enabled: !c.busy,
                              onTap: () => _select(pc.id),
                            ),
                        const SizedBox(height: 4),
                      ],
                      if (q.isEmpty && recents.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
                          child: Text('Récents', style: TextStyle(fontSize: 13, color: g.muted)),
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (var i = 0; i < recents.length; i++)
                              if (c.store.courseById(recents[i]) case final rc?)
                                RecentCourseChip(
                                  name: rc.name,
                                  id: recents[i],
                                  index: i + 1,
                                  selected: c.activeCourseId == recents[i],
                                  enabled: !c.busy,
                                  onTap: () => _select(recents[i]),
                                ),
                          ],
                        ),
                      ],
                      if (active.isEmpty && archived.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                q.isEmpty ? 'Aucun cours en ${c.quadri.label} pour le moment.' : 'Aucun cours trouvé.',
                                style: TextStyle(fontSize: 15, color: g.muted),
                              ),
                              // Aucun cours listé : raccourci vers l'onglet Cours (ferme la feuille).
                              if (q.isEmpty) ...[
                                const SizedBox(height: 12),
                                FilledButton.tonalIcon(
                                  onPressed: () {
                                    c.setView(AppView.courses);
                                    widget.onSelected?.call();
                                  },
                                  icon: const Icon(Icons.school_outlined, size: 18),
                                  label: const Text('Gérer les cours'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      for (final (u, cs) in active) ...[_UeHeading(u.name), for (final x in cs) row(x)],
                      if (archived.isNotEmpty) ...[
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: q.isEmpty ? () => setState(() => _archivesOpen = !_archivesOpen) : null,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(6, 16, 6, 6),
                            child: Row(
                              children: [
                                Icon(showArchives ? Icons.expand_more : Icons.chevron_right, size: 16, color: g.muted),
                                const SizedBox(width: 4),
                                Text(
                                  'Archives (${archived.fold<int>(0, (n, e) => n + e.$2.length)})',
                                  style: TextStyle(fontSize: 13, color: g.muted),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (showArchives)
                          for (final (u, cs) in archived) ...[_UeHeading(u.name), for (final x in cs) row(x)],
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Révision prévue (aujourd'hui ou demain) : un appui choisit son cours.
class _PlannedRow extends StatelessWidget {
  final String title, when, courseId;
  final bool enabled;
  final VoidCallback onTap;
  const _PlannedRow({
    super.key,
    required this.title,
    required this.when,
    required this.courseId,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: enabled ? onTap : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(children: [
              courseDot(courseId, size: 12),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: g.ink)),
              ),
              const SizedBox(width: 8),
              Text(when, style: TextStyle(fontSize: 13, color: g.muted)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Cours du jour non lié à un cours de l'appli : grisé ; ouvre l'écran de liaison s'il a un code.
class _UnlinkedTodayRow extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const _UnlinkedTodayRow({required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: g.muted)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: g.muted)),
            ),
            const SizedBox(width: 8),
            Text('(non lié)', style: TextStyle(fontSize: 13, color: g.muted)),
          ]),
        ),
      ),
    );
  }
}

class _UeHeading extends StatelessWidget {
  final String name;
  const _UeHeading(this.name);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 16, 6, 4),
    child: Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 13, color: GaletColors.of(context).muted),
    ),
  );
}

class _SearchPill extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focus;
  final bool autofocus;
  const _SearchPill({required this.controller, required this.focus, required this.autofocus});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(color: g.raised, borderRadius: BorderRadius.circular(22)),
      child: Row(
        children: [
          Icon(Icons.search, size: 18, color: g.muted),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focus,
              autofocus: autofocus,
              style: TextStyle(fontSize: 15, color: g.ink),
              cursorColor: g.ink,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                hintText: 'Rechercher un cours',
                hintStyle: TextStyle(fontSize: 15, color: g.muted),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: g.selected, borderRadius: BorderRadius.circular(8)),
            child: Text('Ctrl K', style: TextStyle(fontSize: 12, color: g.muted)),
          ),
        ],
      ),
    );
  }
}

/// Puce d'un cours récent. [index] : numéro du raccourci Alt affiché (null = pas d'indication).
class RecentCourseChip extends StatelessWidget {
  final String name, id;
  final int? index;
  final bool selected, enabled;
  final double height, maxWidth;
  final VoidCallback onTap;
  const RecentCourseChip({
    super.key,
    required this.name,
    required this.id,
    this.index,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.height = 40,
    this.maxWidth = 264,
  });

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final fg = selected ? g.ground : g.ink;
    return Opacity(
      opacity: enabled || selected ? 1 : 0.5,
      child: Material(
        color: selected ? g.ink : g.raised,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: enabled ? onTap : null,
          child: Container(
            height: height,
            constraints: BoxConstraints(maxWidth: maxWidth),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                courseDot(id, size: 10),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: fg),
                  ),
                ),
                if (index != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    'Alt $index',
                    style: TextStyle(fontSize: 12, color: selected ? g.ground.withValues(alpha: 0.7) : g.muted),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CourseRow extends StatelessWidget {
  final Course course;
  final bool selected, enabled;
  final int seconds;
  final int? examDays;
  final VoidCallback onTap;
  const _CourseRow({
    required this.course,
    required this.selected,
    required this.enabled,
    required this.seconds,
    required this.examDays,
    required this.onTap,
  });

  String _time() {
    final m = seconds ~/ 60;
    if (m < 1) return seconds > 0 ? '<1 min' : '';
    final h = m ~/ 60;
    return h > 0 ? '$h h ${pad2(m % 60)}' : '$m min';
  }

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final time = _time();
    return Opacity(
      opacity: enabled || selected ? 1 : 0.5,
      child: Material(
        color: selected ? g.selected : Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  courseDot(course.id, size: 12),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      course.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, color: g.ink),
                    ),
                  ),
                  if (examDays != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: g.petale.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'J-$examDays',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: g.petaleText),
                      ),
                    ),
                  ],
                  if (time.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(
                      time,
                      style: TextStyle(
                        fontSize: 13,
                        color: g.muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
