import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/formatting.dart';
import '../../core/models.dart';
import '../../core/planning.dart';
import '../../core/quadri.dart';
import '../../core/stats.dart';
import '../../core/util.dart';
import '../controller.dart';
import '../layout.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import '../widgets/heatmap.dart';
import '../widgets/bar_chart.dart';
import '../widgets/segments.dart';
import '../widgets/wave.dart';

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
              padding: const EdgeInsets.only(left: 4, bottom: 10),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(title, style: text.titleLarge?.copyWith(fontSize: 20)),
                  if (trailing != null) trailing,
                ],
              ),
            ),
          ),
          Card(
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
              // Au téléphone, le titre est déjà dans la barre du haut.
              if (!hasPhoneTopBar(context)) ...[
                Text('Statistiques', style: text.headlineMedium),
                const SizedBox(height: 4),
              ],
              Text(
                'Ton temps de travail effectif (les pauses ne sont pas comptées). Cours affichés : ${c.quadri.label}.',
                style: text.bodyMedium?.copyWith(color: g.muted),
              ),
              const SizedBox(height: 16),
              DropdownMenu<String?>(
                key: ValueKey(c.statsCourseId),
                width: math.min(360, MediaQuery.sizeOf(context).width - 56),
                initialSelection: c.statsCourseId,
                leadingIcon: const Tooltip(message: 'Filtrer par cours', child: Icon(Icons.filter_list)),
                dropdownMenuEntries: [for (final o in options) DropdownMenuEntry<String?>(value: o.id, label: o.label)],
                onSelected: (v) => c.setStatsCourse(v),
              ),
              const SizedBox(height: 20),
              _weekCard(cards.weekSeconds, byDate, now),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _totalCard("Aujourd'hui", cards.todaySeconds)),
                  const SizedBox(width: 12),
                  Expanded(child: _totalCard('Ce mois-ci', cards.monthSeconds)),
                ],
              ),
              section(
                'Temps par cours',
                trailing: Segments<String>(
                  height: 38,
                  items: const [('all', 'Tout'), ('month', 'Ce mois'), ('week', 'Cette semaine')],
                  selected: _perCoursePeriod,
                  onChanged: (v) => setState(() => _perCoursePeriod = v),
                ),
                child: _perCourse(context, visible, now),
              ),
              section(
                "Activité de l'année",
                child: Heatmap(minutesByDate: byDate, now: now),
              ),
              section(
                'Minutes étudiées par jour',
                trailing: Segments<int>(
                  height: 38,
                  items: const [(30, '30 j'), (90, '90 j'), (365, '365 j')],
                  selected: _rangeDays,
                  onChanged: (v) => setState(() => _rangeDays = v),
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

  static const _number = TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1.15);

  Widget _totalCard(String label, int seconds) {
    final g = GaletColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 14, color: g.muted)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(formatMinutesLabel(seconds), style: _number.copyWith(fontSize: 28, color: g.ink)),
            ),
          ],
        ),
      ),
    );
  }

  /// Semaine en cours : total en grand, puis un rond par jour (plein si le minimum par jour des
  /// réglages est atteint, contour s'il y a un peu de travail).
  Widget _weekCard(int seconds, Map<String, int> byDate, DateTime now) {
    final g = GaletColors.of(context);
    final min = c.store.data.settings.streakMinMinutes;
    final today = dateKey(now);
    Widget day(DateTime d) {
      final key = dateKey(d);
      final minutes = byDate[key] ?? 0;
      final done = minutes >= min;
      final isToday = key == today;
      final name = weekdaysFrShort[d.weekday % 7];
      return Tooltip(
        message: '$name ${d.day} : ${formatMinutesLabel(minutes * 60)}',
        child: Column(
          children: [
            Container(
              key: ValueKey('week-day-$key'),
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? g.chart : g.track,
                border: isToday
                    ? Border.all(color: g.ink, width: 2)
                    : minutes > 0 && !done
                    ? Border.all(color: g.chart, width: 2)
                    : null,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              name.substring(0, 1).toUpperCase(),
              style: TextStyle(
                fontSize: 13,
                fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                color: isToday ? g.ink : g.muted,
              ),
            ),
          ],
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 24,
            runSpacing: 16,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Cette semaine', style: TextStyle(fontSize: 14, color: g.muted)),
                  Text(
                    formatMinutesLabel(seconds),
                    style: _number.copyWith(fontSize: 44, letterSpacing: -1.5, color: g.ink),
                  ),
                ],
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [for (final d in weekDays(now)) day(d)],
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
                  child: RoundBar(
                    value: maxSecs == 0 ? 0 : r.seconds / maxSecs,
                    color: g.courseFill(r.course.id),
                    track: g.track,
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
