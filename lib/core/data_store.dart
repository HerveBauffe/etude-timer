import 'dart:convert';
import 'dart:io';

import 'day_split.dart';
import 'exam_import.dart';
import 'merge.dart';
import 'models.dart';
import 'paths.dart';
import 'util.dart';

/// Stockage JSON local + opérations de modification.
///
/// Chaque modification : met à jour `updatedAt` de l'entité, inscrit une « pierre tombale »
/// pour les suppressions (pour que la synchronisation propage aussi les suppressions),
/// écrit le fichier de manière atomique et prévient les écouteurs.
class DataStore {
  final AppPaths paths;
  final DateTime Function() now;

  late String dataDir;
  late AppData data;
  final List<void Function()> _listeners = [];

  /// Dernière erreur d'écriture de `data.json` (null si la dernière écriture a réussi).
  String? writeError;

  /// Texte exact de `data.json` lu ou écrit en dernier par cette instance. S'il a changé sur
  /// le disque (dossier synchronisé par Syncthing, Nextcloud…), on fusionne avant d'écrire.
  String? _lastDiskText;

  DataStore(this.paths, {DateTime Function()? now}) : now = now ?? DateTime.now {
    dataDir = paths.resolveDataDir();
    data = AppData.empty();
  }

  String get filePath => paths.dataFileIn(dataDir);

  void addListener(void Function() l) => _listeners.add(l);
  void removeListener(void Function() l) => _listeners.remove(l);
  void _notify() {
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  String _stamp() => isoUtc(now());

  // ───────────── Chargement / écriture ─────────────

  /// Charge `data.json`. Un fichier illisible est copié en `.corrupt-<horodatage>`
  /// (jamais perdu), puis on repart d'un jeu vide.
  void load() {
    final f = File(filePath);
    _lastDiskText = null;
    try {
      if (f.existsSync()) {
        final text = f.readAsStringSync();
        _lastDiskText = text; // même illisible : pas de fusion ni de 2e copie dans _writeToDisk
        final j = jsonDecode(text);
        if (j is! Map) throw const FormatException('racine JSON invalide');
        data = AppData.fromJson(j.cast<String, Object?>());
        if (data.normalize()) _writeToDisk();
      } else {
        data = AppData.empty();
        _writeToDisk();
      }
    } catch (_) {
      try {
        if (f.existsSync()) f.copySync('${f.path}.corrupt-${now().millisecondsSinceEpoch}');
      } catch (_) {}
      data = AppData.empty();
      _writeToDisk();
    }
  }

  /// Si `data.json` a été remplacé depuis notre dernière lecture/écriture (outil de
  /// synchronisation de dossier), fusionne sa version avec la nôtre pour ne rien perdre.
  /// Un fichier illisible n'empêche pas d'enregistrer, mais il est d'abord copié en `.corrupt-<horodatage>`.
  void _mergeFromDisk() {
    try {
      final f = File(filePath);
      if (!f.existsSync()) return;
      final text = f.readAsStringSync();
      if (text == _lastDiskText) return;
      AppData disk;
      try {
        final j = jsonDecode(text);
        if (j is! Map) throw const FormatException('racine JSON invalide');
        disk = AppData.fromJson(j.cast<String, Object?>());
      } catch (_) {
        try {
          f.copySync('${f.path}.corrupt-${now().millisecondsSinceEpoch}');
        } catch (_) {}
        return;
      }
      data = mergeData(data, disk, now: now());
    } catch (_) {
      // Lecture impossible : on écrit quand même.
    }
  }

  void _writeToDisk() {
    _mergeFromDisk();
    try {
      final f = File(filePath);
      f.parent.createSync(recursive: true);
      final tmp = File('$filePath.tmp');
      final text = const JsonEncoder.withIndent('  ').convert(data.toJson());
      tmp.writeAsStringSync(text);
      tmp.renameSync(filePath);
      _lastDiskText = text;
      writeError = null;
    } catch (e) {
      // Écriture impossible (disque plein, droits, clé retirée) : les données restent en mémoire,
      // l'erreur est mémorisée pour être signalée à l'utilisateur.
      writeError = 'Impossible d\'enregistrer $filePath : $e';
    }
  }

  void _touch() {
    data.updatedAt = _stamp();
    _writeToDisk();
    _notify();
  }

  /// Modifie l'entité `id` de `list` (rien si elle n'existe pas) : applique `change`, qui reçoit
  /// l'horodatage `t` de la modification, puis met `updatedAt` à `t` et enregistre.
  void _edit<T extends Entity>(List<T> list, String id, void Function(T e, String t) change) {
    for (final e in list) {
      if (e.id != id) continue;
      final t = _stamp();
      change(e, t);
      e.updatedAt = t;
      _touch();
      return;
    }
  }

  /// Remplace tout le jeu de données (résultat d'une fusion de synchronisation).
  void replaceAll(AppData merged) {
    data = merged;
    data.normalize();
    _writeToDisk();
    _notify();
  }

  // ───────────── Emplacement des données ─────────────

  /// Change le dossier de données : copie `data.json` (sans supprimer l'ancien) puis mémorise le choix.
  void setDataDir(String newDir) {
    Directory(newDir).createSync(recursive: true);
    final target = File(paths.dataFileIn(newDir));
    if (!target.existsSync() && File(filePath).existsSync()) {
      File(filePath).copySync(target.path);
    }
    paths.writeLocation(newDir);
    dataDir = newDir;
    load();
    _notify();
  }

  void resetDataDir() {
    paths.clearLocation();
    dataDir = paths.bootstrapDir;
    load();
    _notify();
  }

  // ───────────── Suppressions ─────────────

  void _tomb(String id) => data.tombstones[id] = _stamp();

  // ───────────── Dossiers ─────────────

  Folder addFolder(String name, {String? parentId, String type = 'custom'}) {
    final t = _stamp();
    final f = Folder(id: newId(), name: name.trim(), parentId: parentId, type: type, createdAt: t, updatedAt: t);
    data.folders.add(f);
    _touch();
    return f;
  }

  void renameFolder(String id, String name) => _edit(data.folders, id, (f, _) => f.name = name.trim());

  /// Supprime le dossier et ses sous-dossiers ; les UE contenues remontent à la racine.
  void deleteFolder(String id) {
    final doomed = <String>{id};
    var grew = true;
    while (grew) {
      grew = false;
      for (final f in data.folders) {
        if (f.parentId != null && doomed.contains(f.parentId) && doomed.add(f.id)) grew = true;
      }
    }
    final t = _stamp();
    for (final u in data.ues) {
      if (u.folderId != null && doomed.contains(u.folderId)) {
        u.folderId = null;
        u.updatedAt = t;
      }
    }
    data.folders.removeWhere((f) => doomed.contains(f.id));
    for (final d in doomed) {
      data.tombstones[d] = t;
    }
    _touch();
  }

  // ───────────── UE ─────────────

  UE addUE(String name, {String? folderId}) {
    final t = _stamp();
    final u = UE(id: newId(), name: name.trim(), folderId: folderId, createdAt: t, updatedAt: t);
    data.ues.add(u);
    _touch();
    return u;
  }

  void renameUE(String id, String name) => _edit(data.ues, id, (u, _) => u.name = name.trim());

  void moveUE(String id, String? folderId) => _edit(data.ues, id, (u, _) => u.folderId = folderId);

  void archiveUE(String id, bool archived) => _edit(data.ues, id, (u, t) {
    u.archived = archived;
    u.archivedAt = archived ? t : null;
  });

  /// Supprime l'UE, ses cours et (via orphelins) leurs séances.
  void deleteUE(String id) {
    final courseIds = data.courses.where((c) => c.ueId == id).map((c) => c.id).toSet();
    data.sessions.removeWhere((s) => courseIds.contains(s.courseId));
    data.plans.removeWhere((p) => courseIds.contains(p.courseId));
    data.notes.removeWhere((n) => courseIds.contains(n.courseId));
    data.courses.removeWhere((c) => c.ueId == id);
    data.ues.removeWhere((u) => u.id == id);
    _tomb(id);
    for (final c in courseIds) {
      _tomb(c);
    }
    _touch();
  }

  // ───────────── Cours ─────────────

  /// `quadri` : 1 ou 2 — le cours (et son examen) ne porte que sur un quadrimestre.
  Course addCourse(String name, String ueId, {int quadri = 1}) {
    final t = _stamp();
    final c = Course(
      id: newId(),
      name: name.trim(),
      ueId: ueId,
      quadri: quadri == 2 ? 2 : 1,
      createdAt: t,
      updatedAt: t,
    );
    data.courses.add(c);
    _touch();
    return c;
  }

  /// Modifie le nom et/ou le quadrimestre d'un cours.
  void updateCourse(String id, {String? name, int? quadri}) => _edit(data.courses, id, (c, _) {
    if (name != null && name.trim().isNotEmpty) c.name = name.trim();
    if (quadri != null) c.quadri = quadri == 2 ? 2 : 1;
  });

  /// Change de UE (ex. réorganisation) ; le quadrimestre du cours est conservé.
  void moveCourse(String id, String ueId) {
    if (ueById(ueId) == null) return;
    _edit(data.courses, id, (c, _) => c.ueId = ueId);
  }

  void deleteCourse(String id) {
    data.sessions.removeWhere((s) => s.courseId == id);
    data.plans.removeWhere((p) => p.courseId == id);
    data.notes.removeWhere((n) => n.courseId == id);
    data.courses.removeWhere((c) => c.id == id);
    _tomb(id);
    _touch();
  }

  // ───────────── Séances ─────────────

  /// Enregistre un bloc de travail.
  /// Renvoie la dernière séance créée (un bloc peut être découpé à minuit).
  Session addSession({
    required String courseId,
    String? mode,
    SessionKind kind = SessionKind.work,
    required DateTime start,
    required DateTime end,
    int? seconds,
    bool completed = true,
  }) {
    final secs = (seconds ?? end.difference(start).inSeconds).clamp(0, 1 << 31);
    // Un bloc de travail minuté qui franchit minuit compte sur chaque jour.
    // Le temps manuel (mode == null) n'est jamais découpé.
    final pieces = kind == SessionKind.work && mode != null
        ? splitAtMidnight(start, end, secs)
        : [DayPiece(start, end, secs)];
    late Session last;
    for (final p in pieces) {
      last = Session(
        id: newId(),
        courseId: courseId,
        mode: mode,
        kind: kind,
        start: isoUtc(p.start),
        end: isoUtc(p.end),
        seconds: p.seconds,
        completed: completed,
        date: dateKey(p.start),
        updatedAt: _stamp(),
      );
      data.sessions.add(last);
    }
    _touch();
    return last;
  }

  /// Temps ajouté à la main (oubli de lancer le minuteur) : durée + date (AAAA-MM-JJ).
  Session addManualTime({
    required String courseId,
    required int seconds,
    required String date,
  }) {
    final d = parseDateKey(date) ?? now();
    final start = DateTime(d.year, d.month, d.day, 12);
    return addSession(
      courseId: courseId,
      mode: null,
      kind: SessionKind.work,
      start: start,
      end: start.add(Duration(seconds: seconds)),
      seconds: seconds,
    );
  }

  void deleteSession(String id) {
    data.sessions.removeWhere((s) => s.id == id);
    _tomb(id);
    _touch();
  }

  /// Fixe le total de travail d'un cours pour un jour : les séances de ce jour
  /// sont supprimées (tombstones) puis remplacées par une seule séance manuelle.
  /// À 0 s, le jour disparaît sans laisser de séance vide. Un seul `_touch()`.
  /// Total inchangé : rien n'est écrit (ni tombstone, ni séance manuelle).
  void setDayTotal(String courseId, String date, int seconds) {
    final old = data.sessions.where((s) => s.courseId == courseId && s.kind == SessionKind.work && s.date == date).toList();
    if (old.fold<int>(0, (sum, s) => sum + s.seconds) == (seconds > 0 ? seconds : 0)) return;
    for (final s in old) {
      data.sessions.remove(s);
      _tomb(s.id);
    }
    if (seconds > 0) {
      addManualTime(courseId: courseId, seconds: seconds, date: date); // touche
    } else {
      _touch();
    }
  }

  void deleteDay(String courseId, String date) => setDayTotal(courseId, date, 0);

  /// Corrige la durée et/ou la date d'une séance existante.
  void updateSessionTime(String id, {int? seconds, String? date}) => _edit(data.sessions, id, (s, _) {
    if (seconds != null && seconds >= 0) s.seconds = seconds;
    // On ne ré-ancre à midi que si la date change réellement : corriger
    // seulement la durée garde l'heure de début d'origine.
    final d = date == null ? null : parseDateKey(date);
    final oldStart = DateTime.tryParse(s.start)?.toLocal();
    DateTime anchor;
    if (d != null && (date != s.date || oldStart == null)) {
      s.date = date!;
      anchor = DateTime(d.year, d.month, d.day, 12);
    } else {
      anchor = oldStart ?? now();
    }
    s.start = isoUtc(anchor);
    s.end = isoUtc(anchor.add(Duration(seconds: s.seconds)));
  });

  // ───────────── Blocus ─────────────

  Blocus addBlocus(String name, String startDate, String endDate) {
    final t = _stamp();
    final inv = startDate.compareTo(endDate) > 0;
    final b = Blocus(
      id: newId(),
      name: name.trim().isEmpty ? 'Blocus' : name.trim(),
      startDate: inv ? endDate : startDate,
      endDate: inv ? startDate : endDate,
      createdAt: t,
      updatedAt: t,
    );
    data.blocus.add(b);
    _touch();
    return b;
  }

  void updateBlocus(String id, {String? name, String? startDate, String? endDate}) => _edit(data.blocus, id, (b, _) {
    if (name != null && name.trim().isNotEmpty) b.name = name.trim();
    final s = startDate ?? b.startDate;
    final e = endDate ?? b.endDate;
    b.startDate = s.compareTo(e) <= 0 ? s : e;
    b.endDate = s.compareTo(e) <= 0 ? e : s;
  });

  /// Supprime la période ; les séances enregistrées ne sont jamais touchées.
  void deleteBlocus(String id) {
    data.blocus.removeWhere((b) => b.id == id);
    _tomb(id);
    _touch();
  }

  // ───────────── Planning ─────────────

  /// Ajoute une révision ou un examen. `date` = AAAA-MM-JJ ; `time` = HH:mm (examens).
  PlanItem addPlan({
    required PlanKind kind,
    required String title,
    required String courseId,
    required String date,
    String? time,
    int? estimatedMinutes,
  }) {
    final t = _stamp();
    final p = PlanItem(
      id: newId(),
      kind: kind,
      title: title.trim().isEmpty ? (kind == PlanKind.exam ? 'Examen' : 'Révision') : title.trim(),
      courseId: courseId,
      date: date,
      time: kind == PlanKind.exam ? time : null,
      estimatedMinutes: kind == PlanKind.revision && (estimatedMinutes ?? 0) > 0 ? estimatedMinutes : null,
      createdAt: t,
      updatedAt: t,
    );
    data.plans.add(p);
    _touch();
    return p;
  }

  /// Remplace le contenu d'un élément du planning (les champs inutiles pour son type sont effacés).
  void updatePlan(
    String id, {
    required PlanKind kind,
    required String title,
    required String courseId,
    required String date,
    String? time,
    int? estimatedMinutes,
    bool done = false,
  }) => _edit(data.plans, id, (p, _) {
    p.kind = kind;
    p.title = title.trim().isEmpty ? (kind == PlanKind.exam ? 'Examen' : 'Révision') : title.trim();
    p.courseId = courseId;
    p.date = date;
    p.time = kind == PlanKind.exam ? time : null;
    p.estimatedMinutes = kind == PlanKind.revision && (estimatedMinutes ?? 0) > 0 ? estimatedMinutes : null;
    p.done = kind == PlanKind.revision ? done : false;
  });

  void setPlanDone(String id, bool done) {
    for (final p in data.plans) {
      if (p.id == id && p.kind == PlanKind.revision) {
        p.done = done;
        p.updatedAt = _stamp();
        _touch();
        return;
      }
    }
  }

  void deletePlan(String id) {
    data.plans.removeWhere((p) => p.id == id);
    _tomb(id);
    _touch();
  }

  // ───────────── Horaire ECAM ─────────────

  /// Lie le code ECAM `code` à un cours (`courseId`), ou l'ignore (`ignored`), ou le délie (ni l'un ni l'autre).
  void setTimetableLink(String code, {String? courseId, bool ignored = false}) {
    final t = _stamp();
    data.tombstones.remove(code);
    final link = data.timetableLinks.where((l) => l.id == code).firstOrNull;
    if (link == null) {
      data.timetableLinks.add(TimetableLink(id: code, courseId: ignored ? null : courseId, ignored: ignored, updatedAt: t));
    } else {
      link
        ..courseId = ignored ? null : courseId
        ..ignored = ignored
        ..updatedAt = t;
    }
    _touch();
  }

  /// Applique un import d'examens (voir `planExamImport`) en une seule écriture.
  void applyExamImport(ExamImportPlan plan) {
    if (plan.isEmpty) return;
    final t = _stamp();
    // Création : horodatage le plus ancien possible, identique sur toutes les machines. Une suppression
    // (pierre tombale) faite ailleurs l'emporte donc toujours, même si cette machine n'est pas encore
    // synchronisée ; et une création ne « ressuscite » jamais un cours supprimé.
    for (final p in plan.create) {
      p
        ..createdAt = epochIso
        ..updatedAt = epochIso;
      data.plans.add(p);
    }
    for (final u in plan.update) {
      for (final p in data.plans) {
        if (p.id != u.id) continue;
        p
          ..title = u.title
          ..courseId = u.courseId
          ..date = u.date
          ..time = u.time
          ..importKey = u.importKey
          ..importedFingerprint = u.importedFingerprint
          ..feedFetchedAt = u.feedFetchedAt
          ..updatedAt = t;
      }
    }
    for (final id in plan.delete) {
      data.plans.removeWhere((p) => p.id == id);
      data.tombstones[id] = t;
    }
    _touch();
  }

  // ───────────── Repères ─────────────

  /// Ajoute un repère ouvert au cours (texte ramené à une ligne, voir [noteLine]).
  Note addNote(String courseId, String text) {
    final t = _stamp();
    final n = Note(id: newId(), courseId: courseId, text: noteLine(text), createdAt: t, updatedAt: t);
    data.notes.add(n);
    _touch();
    return n;
  }

  /// Modifie le texte d'un repère ; un texte vide le supprime.
  void updateNoteText(String id, String text) {
    final line = noteLine(text);
    if (line.isEmpty) {
      deleteNote(id);
      return;
    }
    _edit(data.notes, id, (n, _) => n.text = line);
  }

  /// Coche (fait) ou rouvre un repère.
  void setNoteDone(String id, bool done) => _edit(data.notes, id, (n, _) => n.done = done);

  void deleteNote(String id) {
    data.notes.removeWhere((n) => n.id == id);
    _tomb(id);
    _touch();
  }

  // ───────────── Réglages ─────────────

  void updateSettings(void Function(Settings s) change) {
    change(data.settings);
    data.settingsUpdatedAt = _stamp();
    _touch();
  }

  // ───────────── Requêtes utiles ─────────────

  Course? courseById(String? id) {
    if (id == null) return null;
    for (final c in data.courses) {
      if (c.id == id) return c;
    }
    return null;
  }

  UE? ueById(String? id) {
    if (id == null) return null;
    for (final u in data.ues) {
      if (u.id == id) return u;
    }
    return null;
  }

  /// Séances de travail d'un cours, de la plus récente à la plus ancienne.
  List<Session> sessionsForCourse(String courseId) {
    final l = data.sessions.where((s) => s.courseId == courseId && s.kind == SessionKind.work).toList();
    l.sort((a, b) => compareIso(b.end, a.end));
    return l;
  }

  /// Repères ouverts d'un cours, du plus ancien au plus récent.
  List<Note> openNotesFor(String courseId) {
    final l = data.notes.where((n) => n.courseId == courseId && !n.done).toList();
    l.sort((a, b) {
      final c = compareIso(a.createdAt, b.createdAt);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
    return l;
  }
}
