import 'dart:convert';

import 'models.dart';
import 'util.dart';

/// Fusionne deux jeux de données. Fonction pure, symétrique (merge(a,b) == merge(b,a)) :
/// deux machines qui fusionnent dans des ordres différents convergent vers le même résultat.
///
/// * Chaque entité : la plus récente (`updatedAt`) gagne.
/// * Suppressions : une « pierre tombale » plus récente que l'entité l'emporte ;
///   une entité modifiée APRÈS sa suppression est conservée (la pierre est alors retirée).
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

  List<T> mergeList<T extends Entity>(List<T> la, List<T> lb) {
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

  // Copies profondes : on ne modifie jamais les arguments.
  AppData copy(AppData d) => AppData.fromJson(d.toJson());
  final ca = copy(a);
  final cb = copy(b);

  final sa = compareIso(ca.settingsUpdatedAt, cb.settingsUpdatedAt);
  final pickA = sa > 0 ||
      (sa == 0 && jsonEncode(ca.settings.toJson()).compareTo(jsonEncode(cb.settings.toJson())) >= 0);

  final merged = AppData(
    updatedAt: compareIso(ca.updatedAt, cb.updatedAt) >= 0 ? ca.updatedAt : cb.updatedAt,
    folders: mergeList(ca.folders, cb.folders),
    ues: mergeList(ca.ues, cb.ues),
    courses: mergeList(ca.courses, cb.courses),
    sessions: mergeList(ca.sessions, cb.sessions),
    blocus: mergeList(ca.blocus, cb.blocus),
    plans: mergeList(ca.plans, cb.plans),
    tombstones: tomb,
    settings: pickA ? ca.settings : cb.settings,
    settingsUpdatedAt: pickA ? ca.settingsUpdatedAt : cb.settingsUpdatedAt,
  );
  merged.normalize();

  final limit = (now ?? DateTime.now()).subtract(const Duration(days: 365)).millisecondsSinceEpoch;
  merged.tombstones.removeWhere((_, v) => (DateTime.tryParse(v)?.millisecondsSinceEpoch ?? 0) < limit);
  return merged;
}
