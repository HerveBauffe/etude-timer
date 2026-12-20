import 'dart:math' as math;

import 'formatting.dart';
import 'models.dart';
import 'planning.dart';
import 'stats.dart';
import 'util.dart';

/// Motivation : cours récents et galets de la semaine (fonctions pures).

/// Cours distincts visibles, du plus récent au plus ancien d'après la fin de leur dernière
/// séance de travail ou la dernière modification d'un repère (les pauses ne comptent pas).
List<String> recentCourseIds(AppData d, Set<String> visible, {int limit = 3}) {
  final last = <String, String>{};
  void seen(String courseId, String at) {
    if (!visible.contains(courseId)) return;
    final prev = last[courseId];
    if (prev == null || compareIso(at, prev) > 0) last[courseId] = at;
  }

  for (final s in d.sessions) {
    if (s.kind == SessionKind.work) seen(s.courseId, s.end);
  }
  for (final n in d.notes) {
    seen(n.courseId, n.updatedAt);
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

  final blockMin = blockMinutes < 1 ? 1 : blockMinutes; // garde-fou : jamais de division par 0
  final block = blockMin * 60;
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
    goal: (goalMinutes / blockMin).ceil(),
    weekSeconds: total,
    blocksToStayOnPace: missing < 0 ? 0 : missing,
  );
}

/// Plafond du tas de galets du jour : 130 % de la part quotidienne de l'objectif hebdomadaire
/// (en blocs), arrondi au-dessus, au moins 1. Objectif de 48 blocs → 9.
int pebbleCap(int goalBlocks) {
  final cap = (13 * goalBlocks + 69) ~/ 70; // ceil(1,3 × goal / 7) en entiers
  return cap < 1 ? 1 : cap;
}

/// Tas de galets du jour, sur la carte semaine de l'écran minuteur.
class TodayPebbles {
  /// Un id de cours par galet gagné aujourd'hui (ordre des galets de la semaine).
  final List<String> courseIds;

  /// Vrai nombre de blocs à faire aujourd'hui pour tenir l'objectif (affiché dans le texte).
  final int toPace;

  /// Galets en pointillés dessinés : [toPace] borné par le plafond ([pebbleCap]).
  final int dashed;

  /// Aucun galet en pointillés : un galet « Un de plus ? » reste au sommet du tas.
  final bool oneMore;

  /// Galets de la semaine et objectif de la semaine (en blocs).
  final int weekDone;
  final int weekGoal;

  const TodayPebbles({
    required this.courseIds,
    required this.toPace,
    required this.dashed,
    required this.oneMore,
    required this.weekDone,
    required this.weekGoal,
  });

  @override
  bool operator ==(Object other) =>
      other is TodayPebbles &&
      other.toPace == toPace &&
      other.dashed == dashed &&
      other.oneMore == oneMore &&
      other.weekDone == weekDone &&
      other.weekGoal == weekGoal &&
      other.courseIds.length == courseIds.length &&
      [for (var i = 0; i < courseIds.length; i++) courseIds[i] == other.courseIds[i]].every((e) => e);

  @override
  int get hashCode => Object.hash(toPace, dashed, oneMore, weekDone, weekGoal, Object.hashAll(courseIds));
}

/// Galets gagnés aujourd'hui : galets de la semaine moins ceux de la semaine sans les séances du
/// jour (même règle que [weeklyPebbles], la semaine et le jour ne se contredisent jamais).
TodayPebbles todayPebbles(
  Iterable<Session> work,
  DateTime now, {
  required int goalMinutes,
  required int blockMinutes,
}) {
  final all = work.toList();
  final today = dateKey(now);
  final week = weeklyPebbles(all, now, goalMinutes: goalMinutes, blockMinutes: blockMinutes);
  final before = weeklyPebbles(all.where((s) => s.date != today), now,
      goalMinutes: goalMinutes, blockMinutes: blockMinutes);
  final left = <String, int>{};
  for (final id in before.courseIds) {
    left[id] = (left[id] ?? 0) + 1;
  }
  final ids = <String>[];
  for (final id in week.courseIds) {
    final n = left[id] ?? 0;
    if (n > 0) {
      left[id] = n - 1;
    } else {
      ids.add(id);
    }
  }
  final room = pebbleCap(week.goal) - ids.length;
  final dashed = math.min(week.blocksToStayOnPace, room < 0 ? 0 : room);
  return TodayPebbles(
    courseIds: ids,
    toPace: week.blocksToStayOnPace,
    dashed: dashed,
    oneMore: dashed == 0,
    weekDone: week.courseIds.length,
    weekGoal: week.goal,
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
Streak studyStreak(Iterable<Session> work, DateTime now, {required int minMinutes}) =>
    streakFromMinutes(minutesByDate(work.where((s) => s.kind == SessionKind.work)), now, minMinutes: minMinutes);

/// [studyStreak] à partir des minutes de travail par date (AAAA-MM-JJ), déjà regroupées. [best]
/// = [bestStreak] déjà calculé pour ce seuil (il ne dépend pas de [now]), sinon calculé ici.
Streak streakFromMinutes(Map<String, int> minutes, DateTime now, {required int minMinutes, int? best}) {
  final threshold = minMinutes < 1 ? 1 : minMinutes; // un jour vide n'est jamais atteint
  bool met(DateTime d) => (minutes[dateKey(d)] ?? 0) >= threshold;
  DateTime day(int back) =>
      DateTime(now.year, now.month, now.day - back); // sûr face au changement d'heure

  final todayMet = met(day(0));
  var current = 0;
  for (var i = todayMet ? 0 : 1; met(day(i)); i++) {
    current++;
  }

  final longest = best ?? bestStreak(minutes, minMinutes: minMinutes);
  return Streak(current, longest < current ? current : longest, [
    for (var i = 6; i >= 0; i--) met(day(i)),
  ], todayMet);
}

/// Progression vers le prochain examen : temps étudié contre temps de révision planifié.
class ExamProgress {
  final PlanItem exam;

  /// Jours restants avant l'examen (0 = aujourd'hui).
  final int days;

  /// Secondes de travail du cours depuis la première révision (ou 28 jours avant l'examen).
  final int studiedSeconds;

  /// Somme des durées estimées des révisions planifiées jusqu'à l'examen.
  final int plannedMinutes;

  const ExamProgress({
    required this.exam,
    required this.days,
    required this.studiedSeconds,
    required this.plannedMinutes,
  });

  @override
  bool operator ==(Object other) =>
      other is ExamProgress &&
      other.exam == exam &&
      other.days == days &&
      other.studiedSeconds == studiedSeconds &&
      other.plannedMinutes == plannedMinutes;

  @override
  int get hashCode => Object.hash(exam, days, studiedSeconds, plannedMinutes);
}

/// Prochain examen d'un cours visible, ou null s'il n'y en a pas.
ExamProgress? examProgress(AppData d, DateTime now, Set<String> visible) {
  final exam = nextExam(d, now, courseIds: visible);
  if (exam == null) return null;

  var planned = 0;
  String? first; // date de la première révision, bornes incluses
  for (final p in d.plans) {
    if (p.isExam || p.courseId != exam.courseId || p.date.compareTo(exam.date) > 0) continue;
    planned += p.estimatedMinutes ?? 0;
    if (first == null || p.date.compareTo(first) < 0) first = p.date;
  }
  if (first == null) {
    final e = parseDateKey(exam.date);
    first = e == null ? exam.date : dateKey(DateTime(e.year, e.month, e.day - 28));
  }

  final today = dateKey(now);
  var seconds = 0;
  for (final s in d.sessions) {
    if (s.kind != SessionKind.work || s.courseId != exam.courseId) continue;
    if (s.date.compareTo(first) >= 0 && s.date.compareTo(today) <= 0) seconds += s.seconds;
  }
  return ExamProgress(
    exam: exam,
    days: daysUntil(exam.date, now),
    studiedSeconds: seconds,
    plannedMinutes: planned,
  );
}

/// Plus longue série de tout l'historique au seuil [minMinutes] : dates atteintes triées, jours
/// calendaires consécutifs.
int bestStreak(Map<String, int> minutes, {required int minMinutes}) {
  final threshold = minMinutes < 1 ? 1 : minMinutes;
  final dates = minutes.entries.where((e) => e.value >= threshold).map((e) => e.key).toList()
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

  return best;
}
