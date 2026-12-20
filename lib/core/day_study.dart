import 'models.dart';
import 'motivation.dart';
import 'planning.dart';
import 'stats.dart';
import 'util.dart';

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
/// estimation (chacune jusqu'à son estimation, dans l'ordre) ; le reste va ensuite en entier à la
/// première non cochée sans estimation s'il y en a une ; sinon les cochées avec estimation se
/// remplissent, et le reste va à la dernière non cochée estimée, sinon à la première cochée sans
/// estimation, sinon à la dernière cochée estimée.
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
    final openFree = [for (final i in idx) if (!revisions[i].done && !estimated(i)) i];
    final doneFree = [for (final i in idx) if (revisions[i].done && !estimated(i)) i];
    void fill(List<int> list) {
      for (final i in list) {
        final cap = revisions[i].estimatedMinutes! * 60;
        final take = left < cap ? left : cap;
        parts[i] = take;
        left -= take;
      }
    }

    fill(openEst);
    // Le temps va aux révisions encore à faire avant les cochées : une non cochée sans estimation
    // prend le reste avant qu'une cochée estimée ne se remplisse.
    if (left > 0 && openFree.isNotEmpty) {
      parts[openFree.first] += left;
      left = 0;
    }
    fill(doneEst);
    if (left > 0) {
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

/// Révision mise en avant sur la carte du jour : parmi les non cochées, la première qui a reçu du
/// temps dans [study] (celle sur laquelle on travaille), sinon la première non cochée ; toutes
/// cochées : la dernière. [others] = nombre des autres révisions du jour. Null sans révision.
({PlanItem plan, int others})? todayRevision(List<PlanItem> plans, [DayStudy? study]) {
  final revisions = [for (final p in plans) if (!p.isExam) p];
  if (revisions.isEmpty) return null;
  final open = revisions.where((p) => !p.done).toList();
  final served = {
    if (study != null)
      for (final f in study.fills)
        if (f.seconds > 0) f.plan.id,
  };
  final working = open.where((p) => served.contains(p.id));
  final plan = working.isNotEmpty ? working.first : (open.isNotEmpty ? open.first : revisions.last);
  return (plan: plan, others: revisions.length - 1);
}

/// Index par jour des cours visibles : séances de travail, temps par jour et par cours, et éléments
/// du planning par jour. Calculé une fois par version des données et par filtre de quadrimestre
/// (`AppController.dayIndex`) ; les cartes du minuteur et le Planning le lisent au lieu de reparcourir
/// tout l'historique à chaque affichage. Les listes et tables rendues ne se modifient pas.
class DayIndex {
  /// Cours affichés par le filtre de quadrimestre.
  final Set<String> visible;

  /// Séances de travail des cours visibles.
  final List<Session> work;
  final Map<String, Map<String, int>> _studied;
  final Map<String, List<Session>> _workByDate;
  final List<String> _dates; // dates des séances, triées
  final Map<String, List<PlanItem>> _plans;
  Map<String, int>? _minutes;

  DayIndex._(this.visible, this.work, this._studied, this._workByDate, this._dates, this._plans);

  factory DayIndex.build(AppData data, {required Set<String> visible}) {
    final work = workSessions(data, courseIds: visible);
    final byDate = <String, List<Session>>{};
    for (final s in work) {
      byDate.putIfAbsent(s.date, () => <Session>[]).add(s);
    }
    final plans = <String, List<PlanItem>>{};
    for (final p in data.plans) {
      if (visible.contains(p.courseId)) plans.putIfAbsent(p.date, () => <PlanItem>[]).add(p);
    }
    return DayIndex._(
      Set.unmodifiable(visible),
      List.unmodifiable(work),
      {for (final e in secondsByDateAndCourse(work).entries) e.key: Map.unmodifiable(e.value)},
      byDate,
      byDate.keys.toList()..sort(),
      {for (final e in plans.entries) e.key: List.unmodifiable(e.value..sort(comparePlans))},
    );
  }

  /// Id de cours → secondes de travail ce jour-là (vide si rien).
  Map<String, int> studiedOn(String date) => _studied[date] ?? const {};

  /// Éléments du planning de ce jour, dans l'ordre de `plansOn` (examens, puis révisions par titre).
  List<PlanItem> plansOn(String date) => _plans[date] ?? const [];

  /// Séances de travail à partir de la date [from] incluse (la semaine en cours pour les galets).
  Iterable<Session> workSince(String from) sync* {
    for (final d in _dates) {
      if (d.compareTo(from) >= 0) yield* _workByDate[d]!;
    }
  }

  /// Série de jours au minimum, comme `studyStreak` sur [work], sans reparcourir les séances. Elle ne
  /// dépend que du jour de [now] et du seuil : calculée une fois par (jour, seuil), la plus longue
  /// série de l'historique une fois par seuil.
  Streak streak(DateTime now, {required int minMinutes}) =>
      _streaks.putIfAbsent('${dateKey(now)}|$minMinutes', () {
        final minutes = _minutes ??= {
          for (final e in _studied.entries) e.key: (e.value.values.fold(0, (a, b) => a + b) / 60).round(),
        };
        final best = _best.putIfAbsent(minMinutes, () => bestStreak(minutes, minMinutes: minMinutes));
        return streakFromMinutes(minutes, now, minMinutes: minMinutes, best: best);
      });

  final _best = <int, int>{};
  final _streaks = <String, Streak>{};
}
