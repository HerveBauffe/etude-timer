import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/formatting.dart';
import '../../core/models.dart';
import '../../core/quadri.dart';
import '../../core/stats.dart';
import '../../core/util.dart';
import '../controller.dart';
import '../layout.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import '../widgets/heatmap.dart';
import '../widgets/bar_chart.dart';

class StatsScreen extends StatefulWidget {
  final AppController c;
  const StatsScreen({super.key, required this.c});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  int _rangeDays = 90;
  String _perCoursePeriod = 'all'; // 'all' | 'month' | 'week'
  late int _year;
  late int _month;

  AppController get c => widget.c;

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    _year = n.year;
    _month = n.month;
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month += delta;
      if (_month < 1) {
        _month = 12;
        _year--;
      } else if (_month > 12) {
        _month = 1;
        _year++;
      }
    });
  }

  List<({String? id, String label})> _courseOptions() {
    final d = c.store.data;
    final out = <({String? id, String label})>[(id: null, label: 'Tous les cours')];
    final items = [
      for (final x in d.courses)
        if (c.quadri.matches(x.quadri)) (id: x.id, label: c.courseLabel(x.id)),
    ]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    out.addAll(items);
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final g = GaletColors.of(context);
    final text = Theme.of(context).textTheme;
    final visible = c.visibleIds;
    final sessions = workSessions(c.store.data, courseId: c.statsCourseId, courseIds: visible);
    final cards = summaryCards(sessions, now);
    final byDate = minutesByDate(sessions);
    // Sur 365 jours, une barre par semaine (moyenne par jour) : 365 barres seraient trop fines.
    final weekly = _rangeDays > 90;
    final days = dailySeries(sessions, _rangeDays, now);
    final series = weekly ? weeklyAverages(days) : days;
    final weeks = monthWeeks(sessions, _year, _month);
    final monthTotal = monthTotalSeconds(sessions, _year, _month);
    final blocus = blocusRows(sessions, c.store.data.blocus);
    final options = _courseOptions();

    Widget section(String title, {Widget? trailing, required Widget child}) => Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Toute la largeur : sans elle, `spaceBetween` n'a pas de place à répartir et les
          // boutons collent au titre.
          SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 6,
                children: [
                  Text(title, style: text.titleMedium?.copyWith(fontSize: 17, fontWeight: FontWeight.w700)),
                  if (trailing != null) trailing,
                ],
              ),
            ),
          ),
          Card(
            color: g.panel,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        ],
      ),
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(isCompactWidth(context) ? 12 : 24, 8, isCompactWidth(context) ? 12 : 24, 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Statistiques', style: text.headlineSmall),
              const SizedBox(height: 4),
              Text(
                'Ton temps de travail effectif (les pauses ne sont pas comptées). Cours affichés : ${c.quadri.label}.',
                style: text.bodyMedium?.copyWith(color: g.muted),
              ),
              const SizedBox(height: 16),
              DropdownMenu<String?>(
                key: ValueKey(c.statsCourseId),
                width: math.min(360, MediaQuery.sizeOf(context).width - 56),
                initialSelection: c.statsCourseId,
                label: const Text('Filtrer par cours'),
                leadingIcon: const Icon(Icons.filter_list),
                dropdownMenuEntries: [for (final o in options) DropdownMenuEntry<String?>(value: o.id, label: o.label)],
                onSelected: (v) => c.setStatsCourse(v),
              ),
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, box) {
                  final cols = box.maxWidth >= 640 ? 3 : 1;
                  final w = (box.maxWidth - (cols - 1) * 12) / cols;
                  Widget card(String label, int secs) => SizedBox(
                    width: w,
                    child: Card(
                      color: g.panel,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: TextStyle(fontSize: 14, color: g.muted)),
                            const SizedBox(height: 6),
                            Text(
                              formatMinutesLabel(secs),
                              style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w500,
                                color: g.ink,
                                fontFeatures: tabularFigures,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      card("Aujourd'hui", cards.todaySeconds),
                      card('Cette semaine', cards.weekSeconds),
                      card('Ce mois-ci', cards.monthSeconds),
                    ],
                  );
                },
              ),
              section(
                'Temps par cours',
                trailing: SegmentedButton<String>(
                  showSelectedIcon: false,
                  style: _pillStyle(g),
                  segments: const [
                    ButtonSegment(value: 'all', label: Text('Tout')),
                    ButtonSegment(value: 'month', label: Text('Ce mois')),
                    ButtonSegment(value: 'week', label: Text('Cette semaine')),
                  ],
                  selected: {_perCoursePeriod},
                  onSelectionChanged: (v) => setState(() => _perCoursePeriod = v.first),
                ),
                child: _perCourse(context, visible, now),
              ),
              section(
                "Activité de l'année",
                child: Heatmap(minutesByDate: byDate, now: now),
              ),
              section(
                'Minutes étudiées par jour',
                trailing: SegmentedButton<int>(
                  showSelectedIcon: false,
                  style: _pillStyle(g),
                  segments: const [
                    ButtonSegment(value: 30, label: Text('30 j')),
                    ButtonSegment(value: 90, label: Text('90 j')),
                    ButtonSegment(value: 365, label: Text('365 j')),
                  ],
                  selected: {_rangeDays},
                  onSelectionChanged: (s) => setState(() => _rangeDays = s.first),
                ),
                child: MinutesBarChart(points: series, weekly: weekly),
              ),
              section(
                'Détail mensuel',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Mois précédent',
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => _shiftMonth(-1),
                    ),
                    SizedBox(
                      width: 140,
                      child: Text(monthLabel(_year, _month - 1), textAlign: TextAlign.center, style: text.titleSmall),
                    ),
                    IconButton(
                      tooltip: 'Mois suivant',
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () => _shiftMonth(1),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'Total du mois : ',
                            style: text.bodyMedium?.copyWith(color: g.muted),
                          ),
                          TextSpan(text: formatMinutesLabel(monthTotal), style: text.titleMedium),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (weeks.isEmpty)
                      Text('Aucune activité ce mois-ci.', style: text.bodyMedium?.copyWith(color: g.muted))
                    else
                      Table(
                        columnWidths: const {0: FixedColumnWidth(80), 2: IntrinsicColumnWidth()},
                        children: [
                          _headerRow(context, const ['Semaine', 'Période', 'Temps']),
                          for (final w in weeks)
                            _row(context, [
                              w.label,
                              '${shortDate(w.from)} – ${shortDate(w.to)}',
                              formatMinutesLabel(w.seconds),
                            ]),
                        ],
                      ),
                  ],
                ),
              ),
              section(
                'Temps par blocus',
                trailing: FilledButton.tonalIcon(
                  onPressed: _addBlocus,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Nouveau blocus'),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Table(
                      columnWidths: const {
                        1: IntrinsicColumnWidth(),
                        2: IntrinsicColumnWidth(),
                        3: IntrinsicColumnWidth(),
                      },
                      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                      children: [
                        _headerRow(context, const ['Blocus', 'Période', 'Temps', '']),
                        for (final r in blocus) _blocusRow(context, r),
                        TableRow(
                          children: [
                            _cell(context, 'Total (toute la période)', bold: true),
                            _cell(context, ''),
                            _cell(context, formatMinutesLabel(totalSeconds(sessions)), bold: true, right: true),
                            const SizedBox.shrink(),
                          ],
                        ),
                      ],
                    ),
                    if (blocus.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          "Aucun blocus défini pour l'instant. Un blocus = une période (début → fin) ; chaque blocus a son propre total, "
                          'calculé pour le cours choisi ci-dessus.',
                          style: text.bodySmall?.copyWith(color: g.muted),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Tableau « temps d'étude séparé par cours » : suit le filtre de quadrimestre, pas le filtre de cours.
  Widget _perCourse(BuildContext context, Set<String> visible, DateTime now) {
    final g = GaletColors.of(context);
    final text = Theme.of(context).textTheme;
    final from = switch (_perCoursePeriod) {
      'month' => '${now.year.toString().padLeft(4, '0')}-${pad2(now.month)}-01',
      'week' => dateKey(startOfWeek(now)),
      _ => null,
    };
    final rows = courseTotals(c.store.data, visible, fromKey: from, toKey: from == null ? null : dateKey(now));
    if (rows.isEmpty) {
      return Text('Aucun cours en ${c.quadri.label}.', style: text.bodyMedium?.copyWith(color: g.muted));
    }
    final maxSecs = rows.first.seconds;
    final total = rows.fold<int>(0, (a, r) => a + r.seconds);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final r in rows)
          SizedBox(
            height: 44,
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Row(
                    children: [
                      courseDot(r.course.id, size: 10, key: ValueKey('dot-${r.course.id}')),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          c.quadri == QuadriFilter.both ? '${r.course.name} · Q${r.course.quadri}' : r.course.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 15, color: g.ink),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 4,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: Container(
                      height: 6,
                      color: g.track,
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: maxSecs == 0 ? 0 : (r.seconds / maxSecs).clamp(0.0, 1.0),
                        child: ColoredBox(color: g.courseFill(r.course.id), child: const SizedBox(height: 6)),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 84,
                  child: Text(
                    formatMinutesLabel(r.seconds),
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 15, color: g.ink, fontFeatures: tabularFigures),
                  ),
                ),
              ],
            ),
          ),
        Container(
          height: 44,
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: g.track)),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Text('Total', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ),
              Text(
                formatMinutesLabel(total),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, fontFeatures: tabularFigures),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Choix segmentés en pilules : sélection `ink` sur `ground`, en gras.
  ButtonStyle _pillStyle(GaletColors g) => ButtonStyle(
    visualDensity: VisualDensity.compact,
    shape: const WidgetStatePropertyAll(StadiumBorder()),
    side: const WidgetStatePropertyAll(BorderSide.none),
    backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? g.ink : g.track),
    foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? g.ground : g.muted),
    textStyle: WidgetStateProperty.resolveWith(
      (s) => TextStyle(fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w400),
    ),
  );

  Widget _cell(BuildContext context, String t, {bool bold = false, bool right = false, bool muted = false}) {
    final g = GaletColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      child: Text(
        t,
        textAlign: right ? TextAlign.right : TextAlign.left,
        style: TextStyle(
          fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
          color: muted ? g.muted : g.ink,
          fontFeatures: tabularFigures,
        ),
      ),
    );
  }

  TableRow _headerRow(BuildContext context, List<String> cols) => TableRow(
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: GaletColors.of(context).track)),
    ),
    children: [for (var i = 0; i < cols.length; i++) _cell(context, cols[i], muted: true, right: i == 2)],
  );

  TableRow _row(BuildContext context, List<String> cols) =>
      TableRow(children: [for (var i = 0; i < cols.length; i++) _cell(context, cols[i], right: i == cols.length - 1)]);

  TableRow _blocusRow(BuildContext context, BlocusRow r) {
    final b = r.blocus;
    return TableRow(
      children: [
        _cell(context, b.name),
        _cell(context, '${shortDateKey(b.startDate)} – ${shortDateKey(b.endDate)}', muted: true),
        _cell(context, formatMinutesLabel(r.seconds), right: true),
        Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Modifier',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: () => _editBlocus(b),
            ),
            IconButton(
              tooltip: 'Supprimer',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => _deleteBlocus(b),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _addBlocus() async {
    final r = await promptBlocus(
      context,
      title: 'Nouveau blocus',
      message: "Ex. la période de révision avant une session d'examens.",
    );
    if (r != null) c.store.addBlocus(r.name, r.startDate, r.endDate);
  }

  Future<void> _editBlocus(Blocus b) async {
    final r = await promptBlocus(
      context,
      title: 'Modifier le blocus',
      initialName: b.name,
      initialStart: b.startDate,
      initialEnd: b.endDate,
      confirmLabel: 'Mettre à jour',
    );
    if (r != null) c.store.updateBlocus(b.id, name: r.name, startDate: r.startDate, endDate: r.endDate);
  }

  Future<void> _deleteBlocus(Blocus b) async {
    final ok = await confirmDialog(
      context,
      title: 'Supprimer ce blocus ?',
      message: "Seule la période est supprimée, ton temps d'étude déjà enregistré reste intact.",
      confirmLabel: 'Supprimer',
      danger: true,
    );
    if (ok) c.store.deleteBlocus(b.id);
  }
}
