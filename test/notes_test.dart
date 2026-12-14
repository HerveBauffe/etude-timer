import 'dart:convert';

import 'package:etude_timer/core/data_store.dart';
import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Jeu de départ : trois repères sur le cours A (seul le plus récent est ouvert), des séances
/// sur A et B.
Map<String, Object?> baseJson() => {
      'version': 4,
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
          'id': 'f1',
          'courseId': 'A',
          'mode': 'flow',
          'kind': 'work',
          'start': '2026-10-02T08:00:00.000Z',
          'end': '2026-10-02T09:00:00.000Z',
          'seconds': 3600,
          'date': '2026-10-02',
          'updatedAt': '2026-10-02T09:00:00.000Z',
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
          'updatedAt': '2026-10-02T08:25:00.000Z',
        },
      ],
      'notes': [
        for (final (id, text, at, done) in [
          ('note-n1', 'page 4', '2026-10-01T08:00:00.000Z', true),
          ('note-f1', 'exercice 3', '2026-10-02T09:00:00.000Z', true),
          ('note-n2', 'page 20', '2026-10-03T08:00:00.000Z', false),
        ])
          {'id': id, 'courseId': 'A', 'text': text, 'done': done, 'createdAt': at, 'updatedAt': at},
      ],
    };

AppData base() => AppData.fromJson(jsonDecode(jsonEncode(baseJson())) as Map<String, Object?>);

void main() {
  final now = DateTime(2026, 10, 20);

  test('aller-retour JSON : version 4, repères conservés', () {
    final j = jsonDecode(jsonEncode(base().toJson())) as Map<String, Object?>;
    expect(j['version'], equals(4));
    expect(j['notes'], hasLength(3));
    expect(canonicalJson(AppData.fromJson(j)), equals(canonicalJson(base())));
  });

  group('fusion des repères', () {
    test('un repère coché localement reste coché face à une autre copie (les deux ordres)', () {
      final local = base();
      final n2 = local.notes.firstWhere((n) => n.id == 'note-n2');
      n2.done = true;
      n2.updatedAt = '2026-10-15T00:00:00.000Z';
      final remote = base();
      final ab = mergeData(local, remote, now: now);
      final ba = mergeData(remote, local, now: now);
      expect(canonicalJson(ab), equals(canonicalJson(ba)));
      expect(ab.notes, hasLength(3));
      expect(ab.notes.firstWhere((n) => n.id == 'note-n2').done, isTrue);
      expect(ab.sessions.map((s) => s.id).toSet(), equals({'f1', 'w2'}));
    });

    test('un repère supprimé localement n\'est pas ressuscité par une autre copie', () {
      final local = base();
      local.notes.removeWhere((n) => n.id == 'note-n2');
      local.tombstones['note-n2'] = '2026-10-15T00:00:00.000Z';
      final remote = base();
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
      final local = base();
      local.courses.removeWhere((c) => c.id == 'B');
      local.tombstones['B'] = '2026-10-10T00:00:00.000Z';
      final remote = base();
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
