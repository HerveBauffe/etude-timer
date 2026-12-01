import 'models.dart';
import 'timetable.dart';
import 'util.dart';

/// Import des examens de l'horaire ECAM dans le planning. Fonction pure : calcule les créations,
/// mises à jour et suppressions ; `DataStore.applyExamImport` les applique.
///
/// * Identité : `ecam-CODE-AAAA-MM-JJ`, identique sur toutes les machines (la fusion les réunit).
/// * Un examen supprimé (pierre tombale) n'est jamais recréé.
/// * Un examen modifié à la main (empreinte différente) n'est plus touché.
/// * Seul un horaire fraîchement téléchargé, plus récent que celui qui a écrit l'examen,
///   peut changer ou supprimer un examen d'après son contenu ; les changements de lien
///   (déplacer, ignorer) s'appliquent toujours.
/// * Les examens passés ne sont jamais touchés.

String examId(String code, String date) => 'ecam-$code-$date';

String examFingerprint(PlanItem p) => '${p.courseId}|${p.date}|${p.time ?? ''}|${p.title}';

class ExamImportPlan {
  final List<PlanItem> create;
  final List<PlanItem> update;
  final List<String> delete;
  const ExamImportPlan({this.create = const [], this.update = const [], this.delete = const []});
  bool get isEmpty => create.isEmpty && update.isEmpty && delete.isEmpty;
}

String _two(int n) => n.toString().padLeft(2, '0');

ExamImportPlan planExamImport(AppData d, Timetable t, {required DateTime now, required bool fresh}) {
  final today = dateKey(now);
  final courseIds = {for (final c in d.courses) c.id};
  final linkByCode = {for (final l in d.timetableLinks) l.id: l};

  /// Cours lié au code, ou null (non lié, ignoré, ou cours disparu).
  String? courseOf(String code) {
    final l = linkByCode[code];
    if (l == null || l.ignored || d.tombstones.containsKey(code)) return null;
    final c = l.courseId;
    return c != null && courseIds.contains(c) ? c : null;
  }

  // Examens voulus d'après l'horaire (par id ; le plus tôt l'emporte pour un même code et jour).
  final desired = <String, PlanItem>{};
  for (final e in t.events) {
    final x = e.exam;
    if (x == null) continue;
    final course = courseOf(x.code);
    if (course == null) continue;
    final local = e.start.toLocal();
    final date = dateKey(local);
    if (date.compareTo(today) < 0) continue;
    final id = examId(x.code, date);
    if (desired.containsKey(id)) continue;
    final name = t.nameOf(x.code);
    final p = PlanItem(
      id: id,
      kind: PlanKind.exam,
      title: x.kind == null ? name : '$name (${x.kind})',
      courseId: course,
      date: date,
      time: '${_two(local.hour)}:${_two(local.minute)}',
      importKey: '${x.code}|$date',
      feedFetchedAt: t.fetchedAt,
    );
    p.importedFingerprint = examFingerprint(p);
    desired[id] = p;
  }

  final create = <PlanItem>[];
  final update = <PlanItem>[];
  final delete = <String>[];
  final existing = {for (final p in d.plans) p.id: p};

  for (final p in d.plans) {
    final key = p.importKey;
    if (key == null || p.date.compareTo(today) < 0) continue;
    if (examFingerprint(p) != p.importedFingerprint) continue; // modifié à la main
    final code = key.split('|').first;
    final course = courseOf(code);
    if (course == null) {
      delete.add(p.id); // code ignoré, délié, ou cours disparu
      continue;
    }
    final newer = fresh && compareIso(t.fetchedAt, p.feedFetchedAt ?? epochIso) > 0;
    final want = desired[p.id];
    if (newer && want == null) {
      if (t.events.isNotEmpty) delete.add(p.id);
      continue;
    }
    final target = newer
        ? want!
        : PlanItem(
            id: p.id,
            kind: PlanKind.exam,
            title: p.title,
            courseId: course, // changement de lien : l'examen suit le cours
            date: p.date,
            time: p.time,
            importKey: key,
            feedFetchedAt: p.feedFetchedAt,
          );
    target.importedFingerprint = examFingerprint(target);
    // Seulement si un champ change : un horaire identique ne réécrit rien (pas de synchro inutile).
    if (target.importedFingerprint != p.importedFingerprint) update.add(target);
  }

  for (final p in desired.values) {
    if (existing.containsKey(p.id) || d.tombstones.containsKey(p.id)) continue;
    create.add(p);
  }
  return ExamImportPlan(create: create, update: update, delete: delete);
}
