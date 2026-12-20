import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/motivation.dart';
import 'package:etude_timer/core/util.dart';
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
        sess('4', 'c4', '2026-11-30', 25, end: '2026-12-01T10:00:00.000Z'),
        sess('5', 'c1', '2026-11-29', 25, end: '2026-11-29T09:00:00.000Z'),
      ], notes: [
        // Un repère modifié compte comme activité du cours (ici coché, donc pas ouvert).
        Note(id: 'n3', courseId: 'c3', text: 'page 4', done: true, updatedAt: '2026-11-30T10:00:00.000Z'),
      ]);
      expect(recentCourseIds(d, {'c1', 'c2', 'c3'}), equals(['c2', 'c3', 'c1']));
      expect(recentCourseIds(d, {'c1', 'c2', 'c3'}, limit: 2), equals(['c2', 'c3']));
    });

    test('égalité sur end : id de cours croissant', () {
      final d = AppData(sessions: [
        sess('1', 'c2', '2026-11-30', 25, end: '2026-11-30T09:00:00.000Z'),
        sess('2', 'c1', '2026-11-30', 25, end: '2026-11-30T09:00:00.000Z'),
      ]);
      expect(recentCourseIds(d, {'c1', 'c2'}), equals(['c1', 'c2']));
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

  group('todayPebbles', () {
    test('pebbleCap : 130 % de la part quotidienne, au moins 1', () {
      expect(pebbleCap(48), 9);
      expect(pebbleCap(24), 5);
      expect(pebbleCap(3), 1);
      expect(pebbleCap(0), 1);
    });

    test('galets gagnés aujourd\'hui, en retard, plafonnés', () {
      final p = todayPebbles([
        sess('a', 'A', '2026-11-30', 50),
        sess('b', 'A', '2026-12-01', 30),
        sess('c', 'B', '2026-12-01', 25),
      ], now, goalMinutes: 1200, blockMinutes: 25);
      expect(p.courseIds, ['A', 'B']);
      expect(p.toPace, 10);
      expect(p.dashed, 7);
      expect(p.oneMore, isFalse);
      expect(p.weekDone, 4);
      expect(p.weekGoal, 48);
    });

    test('dans le rythme : un de plus', () {
      final p = todayPebbles([sess('a', 'A', '2026-12-01', 75)], now, goalMinutes: 60, blockMinutes: 25);
      expect(p.courseIds, ['A', 'A', 'A']);
      expect(p.toPace, 0);
      expect(p.dashed, 0);
      expect(p.oneMore, isTrue);
    });

    test('plafond atteint mais en retard', () {
      final p = todayPebbles([sess('a', 'A', '2026-12-01', 250)], now, goalMinutes: 1200, blockMinutes: 25);
      expect(p.courseIds.length, 10);
      expect(p.toPace, 4);
      expect(p.dashed, 0);
      expect(p.oneMore, isTrue);
    });

    test('lundi : seulement les séances du jour', () {
      final monday = DateTime(2026, 11, 30, 14);
      final p = todayPebbles([
        sess('a', 'A', '2026-11-29', 60),
        sess('b', 'A', '2026-11-30', 50),
      ], monday, goalMinutes: 600, blockMinutes: 25);
      expect(p.courseIds.length, 2);
    });

    test('une pause ne donne pas de galet', () {
      final p = todayPebbles([sess('a', 'A', '2026-12-01', 60, kind: SessionKind.brk)], now,
          goalMinutes: 600, blockMinutes: 25);
      expect(p.courseIds, isEmpty);
    });
  });

  group('studyStreak', () {
    // now = mardi 2026-12-01 ; les 6 jours précédents : 2026-11-25 .. 2026-11-30
    List<Session> run(String from, int days, {int minutes = 60}) {
      final start = DateTime.parse(from);
      return [
        for (var i = 0; i < days; i++)
          sess('r$from$i', 'c1', dateKey(DateTime(start.year, start.month, start.day + i)), minutes),
      ];
    }

    test('6 jours finis hier, aujourd\'hui sous le minimum', () {
      final s = studyStreak([...run('2026-11-25', 6), sess('t', 'c1', '2026-12-01', 30)], now,
          minMinutes: 60);
      expect(s.current, equals(6));
      expect(s.todayMet, isFalse);
      expect(s.last7, equals([true, true, true, true, true, true, false]));
    });

    test('aujourd\'hui atteint prolonge la série', () {
      final s = studyStreak([...run('2026-11-25', 6), sess('t', 'c1', '2026-12-01', 70)], now,
          minMinutes: 60);
      expect(s.current, equals(7));
      expect(s.todayMet, isTrue);
      expect(s.last7, equals(List.filled(7, true)));
    });

    test('un trou coupe la série', () {
      final s = studyStreak([...run('2026-11-25', 3), ...run('2026-11-29', 2)], now,
          minMinutes: 60);
      expect(s.current, equals(2)); // 29 et 30 ; aujourd'hui pas encore atteint
      expect(s.best, equals(3));
    });

    test('best : plus longue série de l\'historique', () {
      final s = studyStreak([...run('2026-10-01', 12), sess('t', 'c1', '2026-11-30', 60)], now,
          minMinutes: 60);
      expect(s.best, equals(12));
      expect(s.current, equals(1));
    });

    test('deux séances du même jour s\'additionnent', () {
      final s = studyStreak(
          [sess('a', 'c1', '2026-12-01', 35), sess('b', 'c2', '2026-12-01', 35)], now,
          minMinutes: 60);
      expect(s.todayMet, isTrue);
      expect(s.current, equals(1));
    });

    test('aucune séance', () {
      final s = studyStreak(const [], now, minMinutes: 60);
      expect(s, equals(Streak(0, 0, List.filled(7, false), false)));
    });
  });
  group('examProgress', () {
    PlanItem plan(String id, PlanKind kind, String course, String date, {int? minutes}) =>
        PlanItem(
            id: id, kind: kind, title: id, courseId: course, date: date, estimatedMinutes: minutes);

    test('examen dans 12 jours : révisions ≤ date, travail depuis la première révision', () {
      final d = AppData(plans: [
        plan('e', PlanKind.exam, 'c1', '2026-12-13'),
        plan('r1', PlanKind.revision, 'c1', '2026-11-28', minutes: 120),
        plan('r2', PlanKind.revision, 'c1', '2026-12-10', minutes: 360),
        plan('r3', PlanKind.revision, 'c1', '2026-12-14', minutes: 999), // après l'examen
        plan('r4', PlanKind.revision, 'c1', '2026-12-05'), // sans estimation : 0
        plan('r5', PlanKind.revision, 'c2', '2026-11-20', minutes: 50), // autre cours
      ], sessions: [
        sess('a', 'c1', '2026-11-27', 100), // avant la fenêtre
        sess('b', 'c1', '2026-11-28', 180), // borne incluse
        sess('c', 'c1', '2026-12-01', 90), // aujourd'hui, borne incluse
        sess('p', 'c1', '2026-11-30', 30, kind: SessionKind.brk),
        sess('o', 'c2', '2026-11-30', 60),
        sess('f', 'c1', '2026-12-02', 60), // après aujourd'hui
      ]);
      final p = examProgress(d, now, {'c1', 'c2'})!;
      expect(p.exam.id, equals('e'));
      expect(p.days, equals(12));
      expect(p.plannedMinutes, equals(480));
      expect(p.studiedSeconds, equals(16200));
    });

    test('sans révision : plannedMinutes 0 et fenêtre de 28 jours', () {
      final d = AppData(plans: [
        plan('e', PlanKind.exam, 'c1', '2026-12-13'),
      ], sessions: [
        sess('a', 'c1', '2026-11-14', 60), // avant 2026-11-15
        sess('b', 'c1', '2026-11-15', 60),
        sess('c', 'c1', '2026-12-01', 30),
      ]);
      final p = examProgress(d, now, {'c1'})!;
      expect(p.plannedMinutes, equals(0));
      expect(p.studiedSeconds, equals(90 * 60));
    });

    test('examen d\'un cours masqué ou aucun examen : null', () {
      final d = AppData(plans: [plan('e', PlanKind.exam, 'c1', '2026-12-13')]);
      expect(examProgress(d, now, {'c2'}), isNull);
      expect(examProgress(AppData(), now, {'c1'}), isNull);
    });

    test('égalité de valeur', () {
      final e = plan('e', PlanKind.exam, 'c1', '2026-12-13');
      expect(ExamProgress(exam: e, days: 12, studiedSeconds: 60, plannedMinutes: 30), equals(ExamProgress(exam: e, days: 12, studiedSeconds: 60, plannedMinutes: 30)));
      expect(ExamProgress(exam: e, days: 12, studiedSeconds: 60, plannedMinutes: 30).hashCode, equals(ExamProgress(exam: e, days: 12, studiedSeconds: 60, plannedMinutes: 30).hashCode));
      expect(ExamProgress(exam: e, days: 12, studiedSeconds: 60, plannedMinutes: 30), isNot(equals(ExamProgress(exam: e, days: 11, studiedSeconds: 60, plannedMinutes: 30))));
    });
  });

  group('garde-fous', () {
    test('weeklyPebbles : blockMinutes < 1 vaut 1', () {
      final w = weeklyPebbles([sess('a', 'c1', '2026-12-01', 2)], now,
          goalMinutes: 10, blockMinutes: 0);
      expect(w.goal, equals(10));
      expect(w.courseIds, equals(['c1', 'c1']));
    });

    test('studyStreak : minMinutes < 1 vaut 1', () {
      final s = studyStreak(const [], now, minMinutes: 0);
      expect(s.todayMet, isFalse);
      expect(s.current, equals(0));
    });
  });
}
