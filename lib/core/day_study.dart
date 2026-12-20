import 'models.dart';

/// Temps étudié un jour donné, réparti sur les révisions de ce jour (fonctions pures).
/// Utilisé par la carte du jour de l'écran minuteur et par le Planning.

/// Date AAAA-MM-JJ → (id de cours → secondes de travail ce jour-là). Les pauses ne comptent pas.
Map<String, Map<String, int>> secondsByDateAndCourse(Iterable<Session> work) {
  final out = <String, Map<String, int>>{};
  for (final s in work) {
    if (s.kind != SessionKind.work) continue;
    final day = out.putIfAbsent(s.date, () => <String, int>{});
    day[s.courseId] = (day[s.courseId] ?? 0) + s.seconds;
  }
  return out;
}

/// Part du temps du jour attribuée à une révision.
class PlanFill {
  final PlanItem plan;
  final int seconds;
  const PlanFill(this.plan, this.seconds);
}

/// Temps d'un jour : part de chaque révision, cours étudiés sans révision, total.
class DayStudy {
  /// Révisions du jour (pas les examens), dans l'ordre reçu.
  final List<PlanFill> fills;

  /// Cours étudiés ce jour-là sans révision prévue, du plus long au plus court (puis par id).
  final List<({String courseId, int seconds})> unplanned;

  final int totalSeconds;

  const DayStudy(this.fills, this.unplanned, this.totalSeconds);
}

/// Répartit le temps de chaque cours sur ses révisions du jour : d'abord les non cochées avec
/// estimation (chacune jusqu'à son estimation, dans l'ordre), puis les cochées avec estimation ;
/// le reste va en entier à la première non cochée sans estimation, sinon à la dernière non cochée
/// estimée, sinon à la première cochée sans estimation, sinon à la dernière cochée estimée.
/// Les parts additionnent toujours exactement le temps du cours.
///
/// [plans] : éléments du jour déjà filtrés et triés (`plansOn`) ; [byCourse] : secondes par cours.
DayStudy dayStudy(List<PlanItem> plans, Map<String, int> byCourse) {
  final revisions = [for (final p in plans) if (!p.isExam) p];
  final parts = List<int>.filled(revisions.length, 0);
  final courses = {for (final p in revisions) p.courseId};

  for (final course in courses) {
    var left = byCourse[course] ?? 0;
    final idx = [for (var i = 0; i < revisions.length; i++) if (revisions[i].courseId == course) i];
    bool estimated(int i) => revisions[i].estimatedMinutes != null;
    final openEst = [for (final i in idx) if (!revisions[i].done && estimated(i)) i];
    final doneEst = [for (final i in idx) if (revisions[i].done && estimated(i)) i];
    for (final i in [...openEst, ...doneEst]) {
      final cap = revisions[i].estimatedMinutes! * 60;
      final take = left < cap ? left : cap;
      parts[i] = take;
      left -= take;
    }
    if (left > 0) {
      final openFree = [for (final i in idx) if (!revisions[i].done && !estimated(i)) i];
      final doneFree = [for (final i in idx) if (revisions[i].done && !estimated(i)) i];
      final target = openFree.isNotEmpty
          ? openFree.first
          : openEst.isNotEmpty
              ? openEst.last
              : doneFree.isNotEmpty
                  ? doneFree.first
                  : doneEst.last;
      parts[target] += left;
    }
  }

  final unplanned = [
    for (final e in byCourse.entries)
      if (!courses.contains(e.key) && e.value > 0) (courseId: e.key, seconds: e.value),
  ]..sort((a, b) {
      final c = b.seconds.compareTo(a.seconds);
      return c != 0 ? c : a.courseId.compareTo(b.courseId);
    });
  final total = byCourse.values.fold<int>(0, (a, s) => a + s);
  return DayStudy(
    [for (var i = 0; i < revisions.length; i++) PlanFill(revisions[i], parts[i])],
    unplanned,
    total,
  );
}

/// Révision mise en avant sur la carte du jour : la première non cochée, sinon la dernière cochée ;
/// [others] = nombre des autres révisions du jour. Null s'il n'y a aucune révision.
({PlanItem plan, int others})? todayRevision(List<PlanItem> plans) {
  final revisions = [for (final p in plans) if (!p.isExam) p];
  if (revisions.isEmpty) return null;
  final open = revisions.where((p) => !p.done);
  return (plan: open.isNotEmpty ? open.first : revisions.last, others: revisions.length - 1);
}
