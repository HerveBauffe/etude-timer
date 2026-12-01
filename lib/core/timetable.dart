import 'package:rrule/rrule.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'ecam_transform.dart';
import 'models.dart';
import 'util.dart';

/// Horaire ECAM : lecture du fichier ICS (format RFC 5545), dépliage des récurrences, et cache local
/// (`timetable.json`, propre à la machine). Les cours ne sont jamais synchronisés ; seuls les liens
/// code → cours et les examens importés le sont (voir `exam_import.dart`).

/// Problème de téléchargement ou de lecture. Le message ne contient jamais le lien (il porte un jeton).
class TimetableException implements Exception {
  final String message;
  const TimetableException(this.message);
  @override
  String toString() => message;
}

typedef ExamInfo = ({String code, String name, String? kind});

class TimetableEvent {
  /// Instants en UTC.
  final DateTime start;
  final DateTime end;
  final String title;
  final String? code;
  final ExamInfo? exam;

  const TimetableEvent({required this.start, required this.end, required this.title, this.code, this.exam});

  Map<String, Object?> toJson() => {
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'title': title,
        'code': code,
        if (exam case final x?) 'exam': {'code': x.code, 'name': x.name, 'kind': x.kind},
      };

  factory TimetableEvent.fromJson(Map<String, Object?> j) {
    final x = j['exam'];
    ExamInfo? exam;
    if (x is Map && x['code'] is String && x['name'] is String) {
      exam = (code: x['code'] as String, name: x['name'] as String, kind: x['kind'] is String ? x['kind'] as String : null);
    }
    return TimetableEvent(
      start: DateTime.parse(j['start'] as String).toUtc(),
      end: DateTime.parse(j['end'] as String).toUtc(),
      title: j['title'] is String ? j['title'] as String : fallbackTitle,
      code: j['code'] is String ? j['code'] as String : null,
      exam: exam,
    );
  }
}

class Timetable {
  /// Date du téléchargement (ISO UTC).
  final String fetchedAt;

  /// Triés par début, fin, titre.
  final List<TimetableEvent> events;

  /// Code → nom de cours (d'après les examens de tout le fichier).
  final Map<String, String> names;

  const Timetable({required this.fetchedAt, required this.events, required this.names});

  Set<String> get codes => {for (final e in events) if (e.code case final c?) c};

  String nameOf(String code) => names[code] ?? code;

  Map<String, Object?> toJson() => {
        'fetchedAt': fetchedAt,
        'names': names,
        'events': [for (final e in events) e.toJson()],
      };

  factory Timetable.fromJson(Map<String, Object?> j) {
    final names = <String, String>{};
    if (j['names'] case final Map<Object?, Object?> m) {
      m.forEach((k, v) {
        if (k is String && v is String) names[k] = v;
      });
    }
    return Timetable(
      fetchedAt: j['fetchedAt'] as String,
      names: names,
      events: [
        if (j['events'] case final List<Object?> l)
          for (final e in l)
            if (e is Map) TimetableEvent.fromJson(e.cast<String, Object?>()),
      ],
    );
  }
}

/// Quadrimestre proposé pour un code : 1 si la plupart de ses cours tombent de septembre à janvier, sinon 2.
int suggestedQuadri(Timetable t, String code) {
  var q1 = 0, q2 = 0;
  for (final e in t.events) {
    if (e.code != code) continue;
    final m = e.start.toLocal().month;
    if (m >= 9 || m == 1) {
      q1++;
    } else {
      q2++;
    }
  }
  return q2 > q1 ? 2 : 1;
}

// ───────────── Cours du jour ─────────────

/// Ligne de la section « Aujourd'hui » du sélecteur de cours.
class TodayRow {
  final String label;

  /// Cours lié (null : code non lié, cours disparu, ou événement sans code).
  final String? courseId;
  final String? code;

  /// Le dernier cours de la journée pour cette ligne est terminé.
  final bool ended;

  const TodayRow({required this.label, this.courseId, this.code, required this.ended});
}

/// Cours d'aujourd'hui : un par cours lié (libellé = nom du cours), sinon un par titre ; codes
/// ignorés retirés. Ordre : lignes terminées d'abord, puis les autres, chacune par premier début.
List<TodayRow> todayRows(Timetable? t, AppData d, DateTime now) {
  if (t == null) return const [];
  final today = dateKey(now);
  final links = {for (final l in d.timetableLinks) l.id: l};
  final courses = {for (final c in d.courses) c.id: c};
  final groups = <String, ({String label, String? courseId, String? code, DateTime first, DateTime last})>{};
  for (final e in t.events) {
    if (dateKey(e.start.toLocal()) != today) continue;
    final link = e.code == null ? null : links[e.code];
    if (link != null && link.ignored) continue;
    final course = link?.courseId == null ? null : courses[link!.courseId];
    final key = course != null ? 'c:${course.id}' : 't:${e.title}';
    final g = groups[key];
    groups[key] = (
      label: course?.name ?? e.title,
      courseId: course?.id,
      code: g?.code ?? e.code,
      first: g == null || e.start.isBefore(g.first) ? e.start : g.first,
      last: g == null || e.end.isAfter(g.last) ? e.end : g.last,
    );
  }
  final nowUtc = now.toUtc();
  final list = groups.values.toList()
    ..sort((a, b) {
      final ea = !a.last.isAfter(nowUtc), eb = !b.last.isAfter(nowUtc);
      if (ea != eb) return ea ? -1 : 1;
      return a.first.compareTo(b.first);
    });
  return [
    for (final g in list)
      TodayRow(label: g.label, courseId: g.courseId, code: g.code, ended: !g.last.isAfter(nowUtc)),
  ];
}

/// Fuseau des heures « flottantes » et des TZID inconnus.
const String defaultTimeZone = 'Europe/Brussels';

/// Lit l'ICS et ne garde que la fenêtre [aujourd'hui − 7 j, aujourd'hui + 180 j[.
/// Toute erreur de lecture devient une [TimetableException].
Timetable parseTimetable(String ics, {required DateTime now, required String fetchedAt}) {
  tzdata.initializeTimeZones(); // idempotent ; nécessaire dans chaque isolate
  final from = DateTime(now.year, now.month, now.day - 7).toUtc();
  final to = DateTime(now.year, now.month, now.day + 180).toUtc();
  try {
    final text = ics.startsWith('﻿') ? ics.substring(1) : ics;
    if (!text.trimLeft().startsWith('BEGIN:VCALENDAR')) {
      throw const TimetableException('Fichier ICS illisible');
    }
    final raw = _vevents(_unfold(text));
    final names = courseNamesOf(raw.map((e) => e.text('SUMMARY')));
    return Timetable(fetchedAt: fetchedAt, names: names, events: _expand(raw, names, from, to));
  } on TimetableException {
    rethrow;
  } catch (_) {
    throw const TimetableException('Fichier ICS illisible');
  }
}

// ───────────── Lecture des lignes ─────────────

class _Prop {
  final String name;
  final Map<String, String> params;
  final String value;
  _Prop(this.name, this.params, this.value);
}

class _RawEvent {
  final List<_Prop> props = [];
  _Prop? first(String name) {
    for (final p in props) {
      if (p.name == name) return p;
    }
    return null;
  }

  String text(String name) => _unescape(first(name)?.value ?? '');
}

/// Lignes « dépliées » : une ligne commençant par une espace ou une tabulation continue la précédente.
List<String> _unfold(String text) {
  final out = <String>[];
  for (final line in text.split(RegExp(r'\r\n|\n|\r'))) {
    if ((line.startsWith(' ') || line.startsWith('\t')) && out.isNotEmpty) {
      out[out.length - 1] += line.substring(1);
    } else if (line.isNotEmpty) {
      out.add(line);
    }
  }
  return out;
}

_Prop _parseLine(String line) {
  var inQuotes = false;
  var colon = -1;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (ch == '"') inQuotes = !inQuotes;
    if (ch == ':' && !inQuotes) {
      colon = i;
      break;
    }
  }
  if (colon < 0) return _Prop(line.toUpperCase(), const {}, '');
  final head = line.substring(0, colon).split(';');
  final params = <String, String>{};
  for (final p in head.skip(1)) {
    final eq = p.indexOf('=');
    if (eq > 0) params[p.substring(0, eq).toUpperCase()] = p.substring(eq + 1).replaceAll('"', '');
  }
  return _Prop(head.first.toUpperCase(), params, line.substring(colon + 1));
}

/// Texte RFC 5545 : `\n` → retour à la ligne, `\,` `\;` `\\` → caractère. Un échappement inconnu
/// (`\ ` dans les examens ECAM) est laissé tel quel, comme le fait ecam-sync.
String _unescape(String v) {
  final b = StringBuffer();
  for (var i = 0; i < v.length; i++) {
    final ch = v[i];
    if (ch == r'\' && i + 1 < v.length) {
      final n = v[i + 1];
      switch (n) {
        case 'n' || 'N':
          b.write('\n');
        case ',' || ';' || r'\':
          b.write(n);
        default:
          b.write(ch);
          continue;
      }
      i++;
    } else {
      b.write(ch);
    }
  }
  return b.toString();
}

/// Événements VEVENT (les sous-composants comme VALARM sont ignorés).
List<_RawEvent> _vevents(List<String> lines) {
  final out = <_RawEvent>[];
  _RawEvent? cur;
  var depth = 0; // profondeur dans l'événement courant
  for (final line in lines) {
    final p = _parseLine(line);
    if (p.name == 'BEGIN') {
      if (cur == null && p.value.toUpperCase() == 'VEVENT') {
        cur = _RawEvent();
        depth = 0;
      } else if (cur != null) {
        depth++;
      }
    } else if (p.name == 'END') {
      if (cur != null) {
        if (depth == 0) {
          out.add(cur);
          cur = null;
        } else {
          depth--;
        }
      }
    } else if (cur != null && depth == 0) {
      cur.props.add(p);
    }
  }
  return out;
}

// ───────────── Dates ─────────────

final RegExp _dateTimeRe = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z?)$');

/// Heure « murale » (lue telle quelle, marquée UTC pour `rrule`) + fuseau, ou null si date seule.
({DateTime wall, String? zone, bool utc})? _wallOf(String value) {
  final m = _dateTimeRe.firstMatch(value.trim());
  if (m == null) return null;
  int g(int i) => int.parse(m.group(i)!);
  return (wall: DateTime.utc(g(1), g(2), g(3), g(4), g(5), g(6)), zone: null, utc: m.group(7) == 'Z');
}

tz.Location _location(String? tzid) {
  try {
    return tz.getLocation(tzid ?? defaultTimeZone);
  } catch (_) {
    return tz.getLocation(defaultTimeZone);
  }
}

/// Instant réel (UTC) d'une heure murale dans un fuseau. Renvoie un `DateTime` ordinaire : un
/// `TZDateTime` ferait dépendre `toLocal()` du fuseau local du paquet timezone (jamais initialisé).
DateTime _instant(DateTime wall, tz.Location loc) => DateTime.fromMillisecondsSinceEpoch(
    tz.TZDateTime(loc, wall.year, wall.month, wall.day, wall.hour, wall.minute, wall.second).millisecondsSinceEpoch,
    isUtc: true);

/// Date-heure d'une propriété (DTSTART, DTEND, EXDATE…) : null si date seule (« journée entière »).
({DateTime wall, tz.Location loc})? _dateProp(_Prop? p, String value) {
  if (p == null || p.params['VALUE']?.toUpperCase() == 'DATE') return null;
  final w = _wallOf(value);
  if (w == null) return null;
  if (w.utc) {
    // Heure UTC : convertie en heure murale du fuseau par défaut, pour la récurrence.
    final loc = _location(null);
    final l = tz.TZDateTime.from(w.wall, loc);
    return (wall: DateTime.utc(l.year, l.month, l.day, l.hour, l.minute, l.second), loc: loc);
  }
  return (wall: w.wall, loc: _location(p.params['TZID']));
}

// ───────────── Événements ─────────────

List<TimetableEvent> _expand(List<_RawEvent> raw, Map<String, String> names, DateTime from, DateTime to) {
  // Occurrences modifiées (RECURRENCE-ID) par UID : instants remplacés.
  final overridden = <String, Set<DateTime>>{};
  for (final e in raw) {
    final rid = e.first('RECURRENCE-ID');
    final uid = e.text('UID');
    if (rid == null || uid.isEmpty) continue;
    final d = _dateProp(rid, rid.value);
    if (d != null) overridden.putIfAbsent(uid, () => {}).add(_instant(d.wall, d.loc));
  }

  final out = <TimetableEvent>[];
  for (final e in raw) {
    if (e.text('STATUS').toUpperCase() == 'CANCELLED') continue;
    final s = e.first('DTSTART');
    final start = _dateProp(s, s?.value ?? '');
    if (start == null) continue; // journée entière ou date illisible
    final en = e.first('DTEND');
    final endD = _dateProp(en, en?.value ?? '');
    final duration = endD == null
        ? Duration.zero
        : _instant(endD.wall, endD.loc).difference(_instant(start.wall, start.loc));
    final summary = e.text('SUMMARY');
    final description = e.text('DESCRIPTION');
    final (title, _) = transformTexts(summary, description, names);
    final code = courseCodeOf(summary);
    final exam = examOf(summary, description);

    void add(DateTime begin) {
      if (begin.isBefore(from) || !begin.isBefore(to)) return;
      out.add(TimetableEvent(start: begin, end: begin.add(duration), title: title, code: code, exam: exam));
    }

    final rrule = e.first('RRULE');
    if (rrule == null || e.first('RECURRENCE-ID') != null) {
      add(_instant(start.wall, start.loc));
      continue;
    }
    final excluded = <DateTime>{...?overridden[e.text('UID')]};
    for (final x in e.props.where((p) => p.name == 'EXDATE')) {
      for (final v in x.value.split(',')) {
        final d = _dateProp(x, v);
        if (d != null) excluded.add(_instant(d.wall, d.loc));
      }
    }
    final rule = RecurrenceRule.fromString('RRULE:${rrule.value}');
    // Borne haute en heure murale (+1 jour de marge pour les fuseaux), et garde-fou sur le nombre.
    final before = DateTime.utc(to.year, to.month, to.day + 1);
    if (!start.wall.isBefore(before)) continue;
    for (final wall in rule.getInstances(start: start.wall, before: before).take(5000)) {
      final at = _instant(wall, start.loc);
      if (!excluded.contains(at)) add(at);
    }
  }
  out.sort((a, b) {
    final c = a.start.compareTo(b.start);
    if (c != 0) return c;
    final d = a.end.compareTo(b.end);
    return d != 0 ? d : a.title.compareTo(b.title);
  });
  return out;
}
