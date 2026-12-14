import 'util.dart';

/// Modèles de données (format `data.json` version 4). La lecture reste tolérante :
/// un champ absent ou mal typé prend sa valeur par défaut.

abstract class Entity {
  String get id;
  String updatedAt;
  Entity(this.updatedAt);
  Map<String, Object?> toJson();
}

String _str(Object? v, [String d = '']) => v is String ? v : d;
String? _strN(Object? v) => v is String && v.isNotEmpty ? v : null;
int _int(Object? v, int d) => v is num ? v.round() : d;
bool _bool(Object? v, bool d) => v is bool ? v : d;

/// Date de dernière modification d'une entité.
String _stamp(Map<String, Object?> j) => _strN(j['updatedAt']) ?? epochIso;

class Folder extends Entity {
  @override
  final String id;
  String name;
  String? parentId;
  String type;
  String createdAt;

  Folder({
    required this.id,
    required this.name,
    this.parentId,
    this.type = 'custom',
    String? createdAt,
    String? updatedAt,
  })  : createdAt = createdAt ?? isoUtc(DateTime.now()),
        super(updatedAt ?? createdAt ?? isoUtc(DateTime.now()));

  factory Folder.fromJson(Map<String, Object?> j) => Folder(
        id: _str(j['id']),
        name: _str(j['name'], 'Sans nom'),
        parentId: _strN(j['parentId']),
        type: _str(j['type'], 'custom'),
        createdAt: _str(j['createdAt'], epochIso),
        updatedAt: _stamp(j),
      );

  @override
  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'parentId': parentId,
        'type': type,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };
}

class UE extends Entity {
  @override
  final String id;
  String name;
  String? folderId;
  bool archived;
  String? archivedAt;
  String createdAt;

  UE({
    required this.id,
    required this.name,
    this.folderId,
    this.archived = false,
    this.archivedAt,
    String? createdAt,
    String? updatedAt,
  })  : createdAt = createdAt ?? isoUtc(DateTime.now()),
        super(updatedAt ?? createdAt ?? isoUtc(DateTime.now()));

  factory UE.fromJson(Map<String, Object?> j) => UE(
        id: _str(j['id']),
        name: _str(j['name'], 'Sans nom'),
        folderId: _strN(j['folderId']),
        archived: _bool(j['archived'], false),
        archivedAt: _strN(j['archivedAt']),
        createdAt: _str(j['createdAt'], epochIso),
        updatedAt: _stamp(j),
      );

  @override
  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'folderId': folderId,
        'archived': archived,
        'archivedAt': archivedAt,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };
}

class Course extends Entity {
  @override
  final String id;
  String name;
  String ueId;

  /// Quadrimestre du cours : 1 ou 2.
  int quadri;
  String createdAt;

  Course({
    required this.id,
    required this.name,
    required this.ueId,
    this.quadri = 1,
    String? createdAt,
    String? updatedAt,
  })  : createdAt = createdAt ?? isoUtc(DateTime.now()),
        super(updatedAt ?? createdAt ?? isoUtc(DateTime.now()));

  factory Course.fromJson(Map<String, Object?> j) => Course(
        id: _str(j['id']),
        name: _str(j['name'], 'Sans nom'),
        ueId: _str(j['ueId']),
        quadri: _int(j['quadri'], 1).clamp(1, 2),
        createdAt: _str(j['createdAt'], epochIso),
        updatedAt: _stamp(j),
      );

  @override
  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'ueId': ueId,
        'quadri': quadri,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };
}

enum SessionKind { work, brk }

SessionKind _kindFrom(String s) => s == 'break' ? SessionKind.brk : SessionKind.work;

String _kindTo(SessionKind k) => switch (k) {
      SessionKind.work => 'work',
      SessionKind.brk => 'break',
    };

/// Une séance : bloc de travail.
/// Les pauses ne sont jamais enregistrées, mais l'ancien format pouvait en contenir :
/// elles sont conservées à la lecture et ignorées par les statistiques.
/// Les notes (format 3 : `kind: note` ou champ `note`) sont devenues des [Note] : voir [AppData.fromJson].
class Session extends Entity {
  @override
  final String id;
  String courseId;
  String? mode; // 'pomodoro' | 'flow' | null
  SessionKind kind;
  String start;
  String end;
  int seconds;
  bool completed;
  String date; // AAAA-MM-JJ (date locale)

  Session({
    required this.id,
    required this.courseId,
    this.mode,
    this.kind = SessionKind.work,
    required this.start,
    required this.end,
    required this.seconds,
    this.completed = true,
    required this.date,
    String? updatedAt,
  }) : super(updatedAt ?? end);

  factory Session.fromJson(Map<String, Object?> j) {
    final start = _str(j['start'], epochIso);
    final end = _str(j['end'], start);
    var date = _str(j['date']);
    if (date.isEmpty) date = start.length >= 10 ? start.substring(0, 10) : '1970-01-01';
    return Session(
      id: _str(j['id']),
      courseId: _str(j['courseId']),
      mode: _strN(j['mode']),
      kind: _kindFrom(_str(j['kind'], 'work')),
      start: start,
      end: end,
      seconds: _int(j['seconds'], 0).clamp(0, 1 << 31),
      completed: _bool(j['completed'], true),
      date: date,
      updatedAt: _strN(j['updatedAt']) ?? _strN(j['end']) ?? start,
    );
  }

  @override
  Map<String, Object?> toJson() => {
        'id': id,
        'courseId': courseId,
        'mode': mode,
        'kind': _kindTo(kind),
        'start': start,
        'end': end,
        'seconds': seconds,
        'completed': completed,
        'date': date,
        'updatedAt': updatedAt,
      };
}

/// Texte d'un repère : une seule ligne, sans espaces superflus (les retours à la ligne deviennent ` / `).
String noteLine(String text) =>
    text.split(RegExp(r'\r?\n|\r')).map((l) => l.trim()).where((l) => l.isNotEmpty).join(' / ');

/// Repère de reprise d'un cours (« page 12 », « exercice 4 ») : ouvert jusqu'à ce qu'il soit coché.
class Note extends Entity {
  @override
  final String id;
  String courseId;
  String text;
  bool done;
  String createdAt;

  Note({
    required this.id,
    required this.courseId,
    required this.text,
    this.done = false,
    String? createdAt,
    String? updatedAt,
  })  : createdAt = createdAt ?? isoUtc(DateTime.now()),
        super(updatedAt ?? createdAt ?? isoUtc(DateTime.now()));

  factory Note.fromJson(Map<String, Object?> j) => Note(
        id: _str(j['id']),
        courseId: _str(j['courseId']),
        text: _str(j['text']),
        done: _bool(j['done'], false),
        createdAt: _str(j['createdAt'], epochIso),
        updatedAt: _stamp(j),
      );

  @override
  Map<String, Object?> toJson() => {
        'id': id,
        'courseId': courseId,
        'text': text,
        'done': done,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };
}

class Blocus extends Entity {
  @override
  final String id;
  String name;
  String startDate; // AAAA-MM-JJ
  String endDate;
  String createdAt;

  Blocus({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    String? createdAt,
    String? updatedAt,
  })  : createdAt = createdAt ?? isoUtc(DateTime.now()),
        super(updatedAt ?? createdAt ?? isoUtc(DateTime.now()));

  factory Blocus.fromJson(Map<String, Object?> j) => Blocus(
        id: _str(j['id']),
        name: _str(j['name'], 'Blocus'),
        startDate: _str(j['startDate']),
        endDate: _str(j['endDate']),
        createdAt: _str(j['createdAt'], epochIso),
        updatedAt: _stamp(j),
      );

  @override
  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'startDate': startDate,
        'endDate': endDate,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };
}

enum PlanKind { revision, exam }

/// Élément du planning : une révision (titre, cours, durée estimée facultative)
/// ou un examen (titre, cours, heure). Toujours lié à un cours ; le quadrimestre est celui du cours.
class PlanItem extends Entity {
  @override
  final String id;
  PlanKind kind;
  String title;
  String courseId;
  String date; // AAAA-MM-JJ
  String? time; // HH:mm — examens
  int? estimatedMinutes; // révisions, facultatif
  bool done;
  String createdAt;

  /// Examen importé de l'horaire ECAM : clé `CODE|AAAA-MM-JJ` (null pour un élément saisi à la main).
  String? importKey;

  /// Valeurs écrites par le dernier import (voir `examFingerprint`) : si elles ne correspondent plus,
  /// l'utilisateur a modifié l'examen et l'import n'y touche plus.
  String? importedFingerprint;

  /// Date du téléchargement de l'horaire qui a écrit l'élément en dernier.
  String? feedFetchedAt;

  PlanItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.courseId,
    required this.date,
    this.time,
    this.estimatedMinutes,
    this.done = false,
    this.importKey,
    this.importedFingerprint,
    this.feedFetchedAt,
    String? createdAt,
    String? updatedAt,
  })  : createdAt = createdAt ?? isoUtc(DateTime.now()),
        super(updatedAt ?? createdAt ?? isoUtc(DateTime.now()));

  bool get isExam => kind == PlanKind.exam;

  factory PlanItem.fromJson(Map<String, Object?> j) {
    final est = j['estimatedMinutes'];
    return PlanItem(
      id: _str(j['id']),
      kind: _str(j['kind']) == 'exam' ? PlanKind.exam : PlanKind.revision,
      title: _str(j['title'], 'Sans titre'),
      courseId: _str(j['courseId']),
      date: _str(j['date']),
      time: _strN(j['time']),
      estimatedMinutes: est is num && est > 0 ? est.round() : null,
      done: _bool(j['done'], false),
      importKey: _strN(j['importKey']),
      importedFingerprint: _strN(j['importedFingerprint']),
      feedFetchedAt: _strN(j['feedFetchedAt']),
      createdAt: _str(j['createdAt'], epochIso),
      updatedAt: _stamp(j),
    );
  }

  @override
  Map<String, Object?> toJson() => {
        'id': id,
        'kind': isExam ? 'exam' : 'revision',
        'title': title,
        'courseId': courseId,
        'date': date,
        'time': time,
        'estimatedMinutes': estimatedMinutes,
        'done': done,
        if (importKey != null) 'importKey': importKey,
        if (importedFingerprint != null) 'importedFingerprint': importedFingerprint,
        if (feedFetchedAt != null) 'feedFetchedAt': feedFetchedAt,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };
}

/// Lien d'un code de cours de l'horaire ECAM (`TH2C`) vers un cours de l'appli, ou code ignoré.
/// L'id est le code lui-même : toutes les machines convergent vers la même entité.
class TimetableLink extends Entity {
  @override
  final String id;
  String? courseId;
  bool ignored;

  TimetableLink({required this.id, this.courseId, this.ignored = false, String? updatedAt})
      : super(updatedAt ?? isoUtc(DateTime.now()));

  factory TimetableLink.fromJson(Map<String, Object?> j) => TimetableLink(
        id: _str(j['id']),
        courseId: _strN(j['courseId']),
        ignored: _bool(j['ignored'], false),
        updatedAt: _stamp(j),
      );

  @override
  Map<String, Object?> toJson() => {'id': id, 'courseId': courseId, 'ignored': ignored, 'updatedAt': updatedAt};
}

/// Réglages synchronisés (les identifiants WebDAV, eux, restent locaux : voir device_config).
class Settings {
  int workMin;
  int shortBreakMin;
  int longBreakMin;
  int blocksBeforeLongBreak;
  int flowBreakPercent;

  /// 'dark' (défaut) | 'light' | 'system'
  String themeMode;

  /// 'mono' (noir et blanc, défaut) | 'teal' | 'indigo' | 'rose' | 'amber'
  String palette;

  /// Objectif hebdomadaire de travail, en minutes (60..6000).
  int weeklyGoalMinutes;

  /// Minutes minimum d'une journée pour compter dans la série (5..600).
  int streakMinMinutes;

  Settings({
    this.workMin = 25,
    this.shortBreakMin = 5,
    this.longBreakMin = 15,
    this.blocksBeforeLongBreak = 4,
    this.flowBreakPercent = 20,
    this.themeMode = 'dark',
    this.palette = 'mono',
    this.weeklyGoalMinutes = 600,
    this.streakMinMinutes = 60,
  });

  factory Settings.fromJson(Map<String, Object?> j) {
    final p = (j['pomodoro'] as Map?)?.cast<String, Object?>() ?? const {};
    final f = (j['flow'] as Map?)?.cast<String, Object?>() ?? const {};
    final g = (j['goals'] as Map?)?.cast<String, Object?>() ?? const {};
    final mode = _str(j['theme'], 'dark');
    return Settings(
      workMin: _int(p['workMin'], 25).clamp(1, 240),
      shortBreakMin: _int(p['shortBreakMin'], 5).clamp(1, 120),
      longBreakMin: _int(p['longBreakMin'], 15).clamp(1, 240),
      blocksBeforeLongBreak: _int(p['blocksBeforeLongBreak'], 4).clamp(1, 20),
      flowBreakPercent: _int(f['breakPercent'], 20).clamp(1, 100),
      themeMode: const ['dark', 'light', 'system'].contains(mode) ? mode : 'dark',
      palette: _str(j['palette'], 'mono'),
      weeklyGoalMinutes: _int(g['weeklyMinutes'], 600).clamp(60, 6000),
      streakMinMinutes: _int(g['streakMinMinutes'], 60).clamp(5, 600),
    );
  }

  Map<String, Object?> toJson() => {
        'pomodoro': {
          'workMin': workMin,
          'shortBreakMin': shortBreakMin,
          'longBreakMin': longBreakMin,
          'blocksBeforeLongBreak': blocksBeforeLongBreak,
        },
        'flow': {'breakPercent': flowBreakPercent},
        'theme': themeMode,
        'palette': palette,
        'goals': {'weeklyMinutes': weeklyGoalMinutes, 'streakMinMinutes': streakMinMinutes},
      };

  Settings copy() => Settings.fromJson(toJson());
}

/// Le document complet, tel qu'écrit dans `data.json` et échangé par WebDAV.
class AppData {
  static const int currentVersion = 4;

  int version;
  String updatedAt;
  final List<Folder> folders;
  final List<UE> ues;
  final List<Course> courses;
  final List<Session> sessions;
  final List<Blocus> blocus;
  final List<PlanItem> plans;

  /// Repères de reprise (synchronisés).
  final List<Note> notes;

  /// Liens code ECAM → cours (synchronisés).
  final List<TimetableLink> timetableLinks;

  /// id → date de suppression : permet de propager les suppressions entre machines.
  final Map<String, String> tombstones;
  Settings settings;
  String settingsUpdatedAt;

  AppData({
    this.version = currentVersion,
    String? updatedAt,
    List<Folder>? folders,
    List<UE>? ues,
    List<Course>? courses,
    List<Session>? sessions,
    List<Blocus>? blocus,
    List<PlanItem>? plans,
    List<Note>? notes,
    List<TimetableLink>? timetableLinks,
    Map<String, String>? tombstones,
    Settings? settings,
    String? settingsUpdatedAt,
  })  : updatedAt = updatedAt ?? isoUtc(DateTime.now()),
        folders = folders ?? [],
        ues = ues ?? [],
        courses = courses ?? [],
        sessions = sessions ?? [],
        blocus = blocus ?? [],
        plans = plans ?? [],
        notes = notes ?? [],
        timetableLinks = timetableLinks ?? [],
        tombstones = tombstones ?? {},
        settings = settings ?? Settings(),
        settingsUpdatedAt = settingsUpdatedAt ?? epochIso;

  factory AppData.empty() => AppData();

  static List<T> _list<T>(Object? v, T Function(Map<String, Object?>) f) {
    if (v is! List) return [];
    final out = <T>[];
    for (final e in v) {
      if (e is Map) {
        final item = f(e.cast<String, Object?>());
        out.add(item);
      }
    }
    return out;
  }

  factory AppData.fromJson(Map<String, Object?> j) {
    final rawSettings = (j['settings'] as Map?)?.cast<String, Object?>() ?? const {};
    final tomb = <String, String>{};
    final t = j['tombstones'];
    if (t is Map) {
      t.forEach((k, v) {
        if (k is String && v is String) tomb[k] = v;
      });
    }
    final (sessions, notes) = _migrateNotes(j['sessions'], j['notes']);
    return AppData(
      version: _int(j['version'], currentVersion),
      updatedAt: _strN(j['updatedAt']) ?? epochIso,
      folders: _list(j['folders'], Folder.fromJson).where((e) => e.id.isNotEmpty).toList(),
      ues: _list(j['ues'], UE.fromJson).where((e) => e.id.isNotEmpty).toList(),
      courses: _list(j['courses'], Course.fromJson).where((e) => e.id.isNotEmpty).toList(),
      sessions: sessions,
      blocus: _list(j['blocus'], Blocus.fromJson).where((e) => e.id.isNotEmpty).toList(),
      plans: _list(j['plans'], PlanItem.fromJson).where((e) => e.id.isNotEmpty).toList(),
      notes: notes,
      timetableLinks: _list(j['timetableLinks'], TimetableLink.fromJson).where((e) => e.id.isNotEmpty).toList(),
      tombstones: tomb,
      settings: Settings.fromJson(rawSettings),
      settingsUpdatedAt: _strN(j['settingsUpdatedAt']) ?? _strN(j['updatedAt']) ?? epochIso,
    );
  }

  /// Migration des notes du format 3, appliquée à chaque lecture (donc aussi aux données v3 reçues
  /// par synchronisation) ; idempotente. Une séance `kind: note` devient un [Note] d'id `note-<id séance>`
  /// et disparaît des séances (sans pierre tombale) ; une séance de travail avec une note devient un
  /// [Note] et garde son temps. Par cours, seul le plus récent des repères ainsi créés reste ouvert.
  /// Un id déjà présent dans `notes` n'est jamais écrasé (il a pu être coché ou modifié depuis).
  static (List<Session>, List<Note>) _migrateNotes(Object? rawSessions, Object? rawNotes) {
    final notes = _list(rawNotes, Note.fromJson).where((e) => e.id.isNotEmpty).toList();
    final known = notes.map((n) => n.id).toSet();
    final sessions = <Session>[];
    final migrated = <Note>[];
    if (rawSessions is List) {
      for (final e in rawSessions) {
        if (e is! Map) continue;
        final j = e.cast<String, Object?>();
        final s = Session.fromJson(j);
        if (s.id.isEmpty) continue;
        final isNote = _str(j['kind']) == 'note';
        final text = noteLine(_str(j['note']));
        if (!isNote) sessions.add(s);
        final id = 'note-${s.id}';
        if (text.isEmpty || known.contains(id)) continue;
        known.add(id);
        migrated.add(Note(id: id, courseId: s.courseId, text: text, createdAt: s.end, updatedAt: s.updatedAt));
      }
    }
    // Par cours, le plus récent (puis le plus grand id, pour un résultat déterministe) reste ouvert.
    final newest = <String, Note>{};
    for (final n in migrated) {
      final cur = newest[n.courseId];
      final c = cur == null ? 1 : compareIso(n.createdAt, cur.createdAt);
      if (c > 0 || (c == 0 && n.id.compareTo(cur!.id) > 0)) newest[n.courseId] = n;
    }
    for (final n in migrated) {
      n.done = !identical(newest[n.courseId], n);
    }
    return (sessions, [...notes, ...migrated]);
  }

  /// JSON "canonique" : tri stable par id pour que deux jeux identiques produisent
  /// exactement le même texte (sert à éviter des envois WebDAV inutiles).
  Map<String, Object?> toJson() {
    List<Map<String, Object?>> sorted(Iterable<Entity> it) {
      final l = it.toList()..sort((a, b) => a.id.compareTo(b.id));
      return l.map((e) => e.toJson()).toList();
    }

    final tomb = Map.fromEntries(
      tombstones.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    );
    return {
      'version': currentVersion,
      'updatedAt': updatedAt,
      'folders': sorted(folders),
      'ues': sorted(ues),
      'courses': sorted(courses),
      'sessions': sorted(sessions),
      'blocus': sorted(blocus),
      'plans': sorted(plans),
      'notes': sorted(notes),
      'timetableLinks': sorted(timetableLinks),
      'tombstones': tomb,
      'settings': settings.toJson(),
      'settingsUpdatedAt': settingsUpdatedAt,
    };
  }

  /// Retire toute donnée orpheline (séance sans cours, cours sans UE…).
  /// Les UE dont le dossier a disparu remontent à la racine. Retourne true si modifié.
  bool normalize() {
    var changed = false;
    final folderIds = folders.map((e) => e.id).toSet();
    for (final f in folders) {
      if (f.parentId != null && !folderIds.contains(f.parentId)) {
        f.parentId = null;
        changed = true;
      }
    }
    for (final u in ues) {
      if (u.folderId != null && !folderIds.contains(u.folderId)) {
        u.folderId = null;
        changed = true;
      }
    }
    final ueIds = ues.map((e) => e.id).toSet();
    final before = courses.length;
    courses.removeWhere((c) => !ueIds.contains(c.ueId));
    if (courses.length != before) changed = true;
    final courseIds = courses.map((e) => e.id).toSet();
    final beforeS = sessions.length;
    sessions.removeWhere((s) => !courseIds.contains(s.courseId));
    if (sessions.length != beforeS) changed = true;
    final beforeP = plans.length;
    plans.removeWhere((p) => !courseIds.contains(p.courseId));
    if (plans.length != beforeP) changed = true;
    final beforeN = notes.length;
    notes.removeWhere((n) => !courseIds.contains(n.courseId));
    if (notes.length != beforeN) changed = true;
    return changed;
  }
}
