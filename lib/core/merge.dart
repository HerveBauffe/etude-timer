import 'dart:convert';

import 'models.dart';
import 'util.dart';

/// Fusionne deux jeux de données. Fonction pure, symétrique (merge(a,b) == merge(b,a)) :
/// deux machines qui fusionnent dans des ordres différents convergent vers le même résultat.
///
/// * Chaque entité : la plus récente (`updatedAt`) gagne.
/// * Suppressions : une « pierre tombale » plus récente que l'entité l'emporte ;
///   une entité modifiée APRÈS sa suppression est conservée (la pierre est alors retirée).
///   Idem pour un parent dont un enfant a été ajouté/modifié après sa suppression
///   (séance, planning ou repère → cours ; cours → UE), pour ne pas perdre du temps d'étude.
/// * Réglages : le plus récent (`settingsUpdatedAt`) gagne.
/// * Données orphelines (séance sans cours, etc.) nettoyées.
AppData mergeData(AppData a, AppData b, {DateTime? now}) {
  final tomb = <String, String>{};
  for (final src in [a.tombstones, b.tombstones]) {
    src.forEach((id, at) {
      final cur = tomb[id];
      if (cur == null || compareIso(at, cur) > 0) tomb[id] = at;
    });
  }

  // Dernière version de chaque entité (par id), indépendamment de l'ordre des arguments.
  Map<String, T> latest<T extends Entity>(List<T> la, List<T> lb) {
    final byId = <String, T>{};
    for (final e in [...la, ...lb]) {
      final cur = byId[e.id];
      if (cur == null) {
        byId[e.id] = e;
        continue;
      }
      final c = compareIso(e.updatedAt, cur.updatedAt);
      if (c > 0 || (c == 0 && jsonEncode(e.toJson()).compareTo(jsonEncode(cur.toJson())) > 0)) {
        byId[e.id] = e;
      }
    }
    return byId;
  }

  List<T> filterTomb<T extends Entity>(Map<String, T> byId) {
    final out = <T>[];
    for (final e in byId.values) {
      final t = tomb[e.id];
      if (t != null) {
        if (compareIso(t, e.updatedAt) >= 0) continue; // supprimé après la dernière modif
        tomb.remove(e.id); // modifié après la suppression : on garde
      }
      out.add(e);
    }
    return out;
  }

  List<T> mergeList<T extends Entity>(List<T> la, List<T> lb) => filterTomb(latest(la, lb));

  // Retire la pierre tombale d'un parent si un enfant vivant a été modifié après la suppression
  // (ex. séance enregistrée hors ligne sur un cours supprimé ailleurs) : le parent est conservé.
  // Seulement si le parent existe encore d'un côté ; sinon les enfants restent orphelins.
  Set<String> reviveParents(Map<String, Entity> parents, Iterable<Entity> children,
      String Function(Entity) parentId, {Set<String> alsoRevivedBy = const {}}) {
    final revived = <String>{};
    for (final ch in children) {
      final pid = parentId(ch);
      final t = tomb[pid];
      if (t == null || !parents.containsKey(pid)) continue;
      if (compareIso(ch.updatedAt, t) > 0 || alsoRevivedBy.contains(ch.id)) revived.add(pid);
    }
    for (final id in revived) {
      tomb.remove(id);
    }
    return revived;
  }

  // Copies profondes : on ne modifie jamais les arguments.
  AppData copy(AppData d) => AppData.fromJson(d.toJson());
  final ca = copy(a);
  final cb = copy(b);

  // Réglages : le plus récent gagne. À égalité d'horodatage, on préfère le côté dont les objectifs
  // diffèrent des valeurs par défaut : une ancienne version (2.3.x) ignore la clé `goals` et réécrit
  // data.json avec le même `settingsUpdatedAt`, ce qui ferait sinon revenir les objectifs à 600/60.
  // Si les deux côtés (ou aucun) ont des objectifs personnalisés, on compare le JSON (symétrique).
  final sa = compareIso(ca.settingsUpdatedAt, cb.settingsUpdatedAt);
  final bool pickA;
  if (sa != 0) {
    pickA = sa > 0;
  } else {
    final ga = _hasCustomGoals(ca.settings);
    final gb = _hasCustomGoals(cb.settings);
    pickA = ga != gb
        ? ga
        : jsonEncode(ca.settings.toJson()).compareTo(jsonEncode(cb.settings.toJson())) >= 0;
  }

  // Ordre : enfants d'abord, pour savoir quels cours puis quelles UE « ressusciter ».
  final sessions = mergeList(ca.sessions, cb.sessions);
  final plans = mergeList(ca.plans, cb.plans);
  final notes = mergeList(ca.notes, cb.notes);
  final courseMap = latest(ca.courses, cb.courses);
  final revivedCourses = reviveParents(courseMap, <Entity>[...sessions, ...plans, ...notes],
      (e) => switch (e) {
            final Session s => s.courseId,
            final PlanItem p => p.courseId,
            final Note n => n.courseId,
            _ => '',
          });
  final courses = filterTomb(courseMap);
  final ueMap = latest(ca.ues, cb.ues);
  reviveParents(ueMap, courses, (e) => (e as Course).ueId, alsoRevivedBy: revivedCourses);
  final ues = filterTomb(ueMap);

  final merged = AppData(
    updatedAt: compareIso(ca.updatedAt, cb.updatedAt) >= 0 ? ca.updatedAt : cb.updatedAt,
    folders: mergeList(ca.folders, cb.folders),
    ues: ues,
    courses: courses,
    sessions: sessions,
    blocus: mergeList(ca.blocus, cb.blocus),
    plans: plans,
    notes: notes,
    timetableLinks: mergeList(ca.timetableLinks, cb.timetableLinks),
    tombstones: tomb,
    settings: pickA ? ca.settings : cb.settings,
    settingsUpdatedAt: pickA ? ca.settingsUpdatedAt : cb.settingsUpdatedAt,
  );
  merged.normalize();

  final limit = (now ?? DateTime.now()).subtract(const Duration(days: 365)).millisecondsSinceEpoch;
  merged.tombstones.removeWhere((_, v) => (DateTime.tryParse(v)?.millisecondsSinceEpoch ?? 0) < limit);
  return merged;
}

/// Vrai si les objectifs diffèrent des valeurs par défaut (600 min/semaine, 60 min/jour).
bool _hasCustomGoals(Settings s) {
  final d = Settings();
  return s.weeklyGoalMinutes != d.weeklyGoalMinutes || s.streakMinMinutes != d.streakMinMinutes;
}
