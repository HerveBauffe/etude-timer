import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/motivation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

Session sess(String id, String course, String date, int minutes,
        {SessionKind kind = SessionKind.work, String? start, String? end}) =>
    Session(
      id: id,
      courseId: course,
      mode: 'pomodoro',
      kind: kind,
      start: start ?? '${date}T10:00:00.000Z',
      end: end ?? '${date}T11:00:00.000Z',
      seconds: minutes * 60,
      date: date,
    );

void main() {
  final now = FakeClock(DateTime(2026, 12, 1, 14)).call(); // mardi

  group('recentCourseIds', () {
    test('ordre du dernier end, cours masqués ignorés', () {
      final d = AppData(sessions: [
        sess('1', 'c1', '2026-11-30', 25, end: '2026-11-30T09:00:00.000Z'),
        sess('2', 'c2', '2026-11-30', 25, end: '2026-11-30T11:00:00.000Z'),
        sess('3', 'c3', '2026-11-30', 25, end: '2026-11-30T10:00:00.000Z', kind: SessionKind.note),
        sess('4', 'c4', '2026-11-30', 25, end: '2026-12-01T10:00:00.000Z'),
        sess('5', 'c1', '2026-11-29', 25, end: '2026-11-29T09:00:00.000Z'),
      ]);
      expect(recentCourseIds(d, {'c1', 'c2', 'c3'}), equals(['c2', 'c3', 'c1']));
      expect(recentCourseIds(d, {'c1', 'c2', 'c3'}, limit: 2), equals(['c2', 'c3']));
    });

    test('pauses ignorées, données vides', () {
      final d = AppData(sessions: [sess('1', 'c1', '2026-11-30', 5, kind: SessionKind.brk)]);
      expect(recentCourseIds(d, {'c1'}), isEmpty);
      expect(recentCourseIds(AppData(), {'c1'}), isEmpty);
    });
  });

  group('weeklyPebbles', () {
    final work = [
      sess('a', 'A', '2026-11-30', 50),
      sess('b', 'B', '2026-12-01', 30),
      sess('c', 'C', '2026-11-29', 120), // dimanche dernier
    ];

    test('galets par cours, objectif et rythme', () {
      final p = weeklyPebbles(work, now, goalMinutes: 600, blockMinutes: 25);
      expect(p.courseIds, equals(['A', 'A', 'B']));
      expect(p.goal, equals(24));
      expect(p.weekSeconds, equals(4800));
      expect(p.blocksToStayOnPace, equals(4));
    });

    test('une pause ne compte pas, même si on filtre mal', () {
      final p = weeklyPebbles(
          [...work, sess('d', 'B', '2026-12-01', 60, kind: SessionKind.brk)], now,
          goalMinutes: 600, blockMinutes: 25);
      expect(p.weekSeconds, equals(4800));
      expect(p.courseIds, equals(['A', 'A', 'B']));
    });

    test('séance démarrée dimanche, finie lundi : semaine précédente', () {
      final p = weeklyPebbles(
          [sess('e', 'C', '2026-11-29', 60, end: '2026-11-30T00:30:00.000Z')], now,
          goalMinutes: 600, blockMinutes: 25);
      expect(p.weekSeconds, equals(0));
      expect(p.courseIds, isEmpty);
    });

    test('aucune séance', () {
      final p = weeklyPebbles(const [], now, goalMinutes: 600, blockMinutes: 25);
      expect(p.courseIds, isEmpty);
      expect(p.weekSeconds, equals(0));
      expect(p.blocksToStayOnPace, equals(7));
    });
  });
}
