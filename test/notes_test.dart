import 'dart:convert';

import 'package:etude_timer/core/data_store.dart';
import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Données au format 3 : deux notes libres et une séance Flow avec note, pour le cours A.
Map<String, Object?> v3Json() => {
      'version': 3,
      'updatedAt': '2026-10-10T00:00:00.000Z',
      'ues': [
        {'id': 'u1', 'name': 'UE', 'updatedAt': '2026-09-01T00:00:00.000Z'},
      ],
      'courses': [
        {'id': 'A', 'name': 'Cours A', 'ueId': 'u1', 'updatedAt': '2026-09-01T00:00:00.000Z'},
        {'id': 'B', 'name': 'Cours B', 'ueId': 'u1', 'updatedAt': '2026-09-01T00:00:00.000Z'},
      ],
      'sessions': [
        {
          'id': 'n1',
          'courseId': 'A',
          'kind': 'note',
          'start': '2026-10-01T08:00:00.000Z',
          'end': '2026-10-01T08:00:00.000Z',
          'seconds': 0,
          'date': '2026-10-01',
          'note': '  page 4  ',
          'updatedAt': '2026-10-01T08:00:00.000Z',
        },
        {
          'id': 'f1',
          'courseId': 'A',
          'mode': 'flow',
          'kind': 'work',
          'start': '2026-10-02T08:00:00.000Z',
          'end': '2026-10-02T09:00:00.000Z',
          'seconds': 3600,
          'date': '2026-10-02',
          'note': 'exercice 3\nlire le chapitre 2',
          'updatedAt': '2026-10-02T09:00:00.000Z',
        },
        {
          'id': 'n2',
          'courseId': 'A',
          'kind': 'note',
          'start': '2026-10-03T08:00:00.000Z',
          'end': '2026-10-03T08:00:00.000Z',
          'seconds': 0,
          'date': '2026-10-03',
          'note': 'page 20',
          'updatedAt': '2026-10-03T08:00:00.000Z',
        },
        {
          'id': 'w2',
          'courseId': 'B',
          'mode': 'pomodoro',
          'kind': 'work',
          'start': '2026-10-02T08:00:00.000Z',
          'end': '2026-10-02T08:25:00.000Z',
          'seconds': 1500,
          'date': '2026-10-02',
          'note': '',
          'updatedAt': '2026-10-02T08:25:00.000Z',
        },
      ],
    };

AppData v3() => AppData.fromJson(jsonDecode(jsonEncode(v3Json())) as Map<String, Object?>);

void main() {
  final now = DateTime(2026, 10, 20);

  group('migration des notes (format 3 → 4)', () {
    test('notes libres et note de séance → repères ; seul le plus récent reste ouvert', () {
      final d = v3();
      expect(d.notes.map((n) => n.id).toSet(), equals({'note-n1', 'note-f1', 'note-n2'}));
      Note byId(String id) => d.notes.firstWhere((n) => n.id == id);
      expect(byId('note-n1').text, equals('page 4'));
      expect(byId('note-f1').text, equals('exercice 3 / lire le chapitre 2'));
      expect(byId('note-n2').done, isFalse);
      expect(byId('note-n1').done, isTrue);
      expect(byId('note-f1').done, isTrue);
      expect(byId('note-n2').createdAt, equals('2026-10-03T08:00:00.000Z'));
      expect(byId('note-f1').updatedAt, equals('2026-10-02T09:00:00.000Z'));
      expect(d.notes.every((n) => n.courseId == 'A'), isTrue);
      // Les notes libres disparaissent des séances ; la séance Flow garde son temps.
      expect(d.sessions.map((s) => s.id).toSet(), equals({'f1', 'w2'}));
      expect(d.sessions.firstWhere((s) => s.id == 'f1').seconds, equals(3600));
      expect(d.tombstones, isEmpty);
    });

    test('aller-retour JSON : version 4, notes, plus de clé note sur les séances', () {
      final j = jsonDecode(jsonEncode(v3().toJson())) as Map<String, Object?>;
      expect(j['version'], equals(4));
      expect(j['notes'], hasLength(3));
      for (final s in j['sessions'] as List) {
        expect((s as Map).containsKey('note'), isFalse);
      }
      final again = AppData.fromJson(j);
      expect(canonicalJson(again), equals(canonicalJson(v3())));
    });

    test('idempotente : relire les mêmes données donne les mêmes repères', () {
      expect(canonicalJson(v3()), equals(canonicalJson(v3())));
      expect(AppData.currentVersion, equals(4));
    });

    test('un id migré déjà présent dans notes n\'est pas écrasé', () {
      final j = v3Json();
      j['notes'] = [
        {
          'id': 'note-n2',
          'courseId': 'A',
          'text': 'page 20 relue',
          'done': true,
          'createdAt': '2026-10-03T08:00:00.000Z',
          'updatedAt': '2026-10-05T00:00:00.000Z',
        },
      ];
      final d = AppData.fromJson(j);
      final n2 = d.notes.firstWhere((n) => n.id == 'note-n2');
      expect(n2.text, equals('page 20 relue'));
      expect(n2.done, isTrue);
      expect(d.notes, hasLength(3));
    });
  });

  group('fusion des repères', () {
    test('un repère coché localement reste coché face à des données v3 (les deux ordres)', () {
      final local = v3();
      final n2 = local.notes.firstWhere((n) => n.id == 'note-n2');
      n2.done = true;
      n2.updatedAt = '2026-10-15T00:00:00.000Z';
      final remote = v3();
      final ab = mergeData(local, remote, now: now);
      final ba = mergeData(remote, local, now: now);
      expect(canonicalJson(ab), equals(canonicalJson(ba)));
      expect(ab.notes, hasLength(3));
      expect(ab.notes.firstWhere((n) => n.id == 'note-n2').done, isTrue);
      expect(ab.sessions.map((s) => s.id).toSet(), equals({'f1', 'w2'}));
    });

    test('un repère supprimé localement n\'est pas ressuscité par des données v3', () {
      final local = v3();
      local.notes.removeWhere((n) => n.id == 'note-n2');
      local.tombstones['note-n2'] = '2026-10-15T00:00:00.000Z';
      final remote = v3();
      final ab = mergeData(local, remote, now: now);
      expect(canonicalJson(ab), equals(canonicalJson(mergeData(remote, local, now: now))));
      expect(ab.notes.map((n) => n.id), isNot(contains('note-n2')));
      expect(ab.tombstones, contains('note-n2'));
    });

    test('normalize() retire les repères dont le cours a disparu', () {
      final d = AppData(notes: [
        Note(id: 'x', courseId: 'absent', text: 'orphelin', updatedAt: '2026-10-01T00:00:00.000Z'),
      ]);
      expect(d.normalize(), isTrue);
      expect(d.notes, isEmpty);
    });

    test('un repère modifié après la suppression de son cours ressuscite le cours', () {
      final local = v3();
      local.courses.removeWhere((c) => c.id == 'B');
      local.tombstones['B'] = '2026-10-10T00:00:00.000Z';
      final remote = v3();
      remote.notes.add(Note(
          id: 'nb', courseId: 'B', text: 'chapitre 5',
          createdAt: '2026-10-12T00:00:00.000Z', updatedAt: '2026-10-12T00:00:00.000Z'));
      final ab = mergeData(local, remote, now: now);
      expect(canonicalJson(ab), equals(canonicalJson(mergeData(remote, local, now: now))));
      expect(ab.courses.map((c) => c.id), contains('B'));
      expect(ab.notes.map((n) => n.id), contains('nb'));
      expect(ab.tombstones, isNot(contains('B')));
    });
  });

  group('DataStore : repères', () {
    late FakeClock clock;
    late DataStore store;
    late Course course;

    setUp(() {
      clock = FakeClock();
      store = Device.create(clock).store;
      final ue = store.addUE('UE');
      course = store.addCourse('Cours', ue.id);
    });

    test('addNote : texte sur une ligne, ouvert, horodaté', () {
      final n = store.addNote(course.id, '  page 12\n  exercice 4 ');
      expect(n.text, equals('page 12 / exercice 4'));
      expect(n.done, isFalse);
      expect(n.createdAt, equals(n.updatedAt));
      expect(store.data.notes.single.id, equals(n.id));
    });

    test('updateNoteText modifie ; vide → supprimé avec pierre tombale', () {
      final n = store.addNote(course.id, 'page 12');
      clock.advance(minutes: 1);
      store.updateNoteText(n.id, 'page 13');
      expect(store.data.notes.single.text, equals('page 13'));
      expect(compareIso(store.data.notes.single.updatedAt, n.createdAt), greaterThan(0));
      store.updateNoteText(n.id, '   ');
      expect(store.data.notes, isEmpty);
      expect(store.data.tombstones, contains(n.id));
    });

    test('openNotesFor : repères ouverts du cours, du plus ancien au plus récent', () {
      final ue = store.data.ues.single;
      final other = store.addCourse('Autre', ue.id);
      final a = store.addNote(course.id, 'premier');
      clock.advance(minutes: 1);
      final b = store.addNote(course.id, 'deuxième');
      clock.advance(minutes: 1);
      final c = store.addNote(course.id, 'troisième');
      store.addNote(other.id, 'ailleurs');
      store.setNoteDone(b.id, true);
      expect(store.openNotesFor(course.id).map((n) => n.id).toList(), equals([a.id, c.id]));
      store.setNoteDone(b.id, false);
      expect(store.openNotesFor(course.id).map((n) => n.id).toList(), equals([a.id, b.id, c.id]));
      store.deleteNote(a.id);
      expect(store.openNotesFor(course.id).map((n) => n.id).toList(), equals([b.id, c.id]));
      expect(store.data.tombstones, contains(a.id));
    });

    test('supprimer le cours retire ses repères', () {
      store.addNote(course.id, 'page 12');
      store.deleteCourse(course.id);
      expect(store.data.notes, isEmpty);
    });
  });
}

int compareIso(String a, String b) => DateTime.parse(a).compareTo(DateTime.parse(b));
