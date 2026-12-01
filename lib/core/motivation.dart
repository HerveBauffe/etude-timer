import 'formatting.dart';
import 'models.dart';
import 'stats.dart';
import 'util.dart';

/// Motivation : cours récents et galets de la semaine (fonctions pures).

/// Cours distincts visibles, du plus récent au plus ancien d'après la fin de leur dernière
/// séance de travail ou note (les pauses ne comptent pas).
List<String> recentCourseIds(AppData d, Set<String> visible, {int limit = 3}) {
  final last = <String, String>{};
  for (final s in d.sessions) {
    if (s.kind == SessionKind.brk || !visible.contains(s.courseId)) continue;
    final prev = last[s.courseId];
    if (prev == null || compareIso(s.end, prev) > 0) last[s.courseId] = s.end;
  }
  final ids = last.keys.toList()
    ..sort((a, b) {
      final c = compareIso(last[b]!, last[a]!);
      return c != 0 ? c : a.compareTo(b); // égalité : id croissant, ordre déterministe
    });
  return ids.take(limit).toList();
}

/// Les galets de la semaine en cours : un galet par bloc complet de travail.
class WeeklyPebbles {
  /// Un id de cours par galet, dans l'ordre de la première séance de la semaine du cours.
  final List<String> courseIds;

  /// Nombre de galets visé pour la semaine.
  final int goal;
  final int weekSeconds;

  /// Blocs à faire d'ici ce soir pour rester dans le rythme de l'objectif.
  final int blocksToStayOnPace;

  const WeeklyPebbles({
    required this.courseIds,
    required this.goal,
    required this.weekSeconds,
    required this.blocksToStayOnPace,
  });
}

WeeklyPebbles weeklyPebbles(
  Iterable<Session> work,
  DateTime now, {
  required int goalMinutes,
  required int blockMinutes,
}) {
  final from = dateKey(startOfWeek(now));
  final to = dateKey(startOfWeek(now).add(const Duration(days: 6, hours: 12)));
  final week = work
      .where((s) => s.kind == SessionKind.work && s.date.compareTo(from) >= 0 && s.date.compareTo(to) <= 0)
      .toList()
    ..sort((a, b) => compareIso(a.start, b.start));

  final block = blockMinutes * 60;
  final perCourse = <String, int>{}; // l'ordre d'insertion = première séance de la semaine
  var total = 0;
  for (final s in week) {
    perCourse[s.courseId] = (perCourse[s.courseId] ?? 0) + s.seconds;
    total += s.seconds;
  }
  final ids = <String>[
    for (final e in perCourse.entries) ...List.filled(e.value ~/ block, e.key),
  ];

  final dayIndex = (now.weekday + 6) % 7; // lundi = 0
  final target = goalMinutes * 60 * (dayIndex + 1) / 7;
  final missing = ((target - total) / block).ceil();
  return WeeklyPebbles(
    courseIds: ids,
    goal: (goalMinutes / blockMinutes).ceil(),
    weekSeconds: total,
    blocksToStayOnPace: missing < 0 ? 0 : missing,
  );
}

/// Série de jours d'étude consécutifs.
class Streak {
  final int current;
  final int best;

  /// Les 7 derniers jours, du plus ancien à aujourd'hui : objectif atteint ou non.
  final List<bool> last7;
  final bool todayMet;

  const Streak(this.current, this.best, this.last7, this.todayMet);

  @override
  bool operator ==(Object other) =>
      other is Streak &&
      other.current == current &&
      other.best == best &&
      other.todayMet == todayMet &&
      other.last7.length == last7.length &&
      [for (var i = 0; i < last7.length; i++) last7[i] == other.last7[i]].every((e) => e);

  @override
  int get hashCode => Object.hash(current, best, todayMet, Object.hashAll(last7));
}

/// Un jour est atteint si son total de travail est au moins [minMinutes]. La série courante
/// se termine aujourd'hui si atteint, sinon hier (la journée n'est pas encore perdue).
Streak studyStreak(Iterable<Session> work, DateTime now, {required int minMinutes}) {
  final minutes = minutesByDate(work.where((s) => s.kind == SessionKind.work));
  bool met(DateTime d) => (minutes[dateKey(d)] ?? 0) >= minMinutes;
  DateTime day(int back) =>
      DateTime(now.year, now.month, now.day - back); // sûr face au changement d'heure

  final todayMet = met(day(0));
  var current = 0;
  for (var i = todayMet ? 0 : 1; met(day(i)); i++) {
    current++;
  }

  // Plus longue série de tout l'historique : dates atteintes triées, jours calendaires consécutifs.
  final dates = minutes.entries.where((e) => e.value >= minMinutes).map((e) => e.key).toList()
    ..sort();
  var best = 0, run = 0;
  String? prev;
  for (final k in dates) {
    final p = DateTime.tryParse(k);
    final next = prev == null ? null : DateTime.parse(prev);
    final consecutive =
        p != null && next != null && dateKey(DateTime(next.year, next.month, next.day + 1)) == k;
    run = consecutive ? run + 1 : 1;
    if (run > best) best = run;
    prev = k;
  }

  return Streak(current, best < current ? current : best, [
    for (var i = 6; i >= 0; i--) met(day(i)),
  ], todayMet);
}
