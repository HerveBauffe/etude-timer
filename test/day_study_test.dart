import 'package:etude_timer/core/day_study.dart';
import 'package:etude_timer/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

PlanItem rev(String id, String title, String course, {int? est, bool done = false}) => PlanItem(
      id: id,
      kind: PlanKind.revision,
      title: title,
      courseId: course,
      date: '2026-12-19',
      estimatedMinutes: est,
      done: done,
    );

PlanItem exam(String id, String course) =>
    PlanItem(id: id, kind: PlanKind.exam, title: 'Examen', courseId: course, date: '2026-12-19', time: '09:00');

Session work(String id, String course, String date, int minutes, {SessionKind kind = SessionKind.work}) => Session(
      id: id,
      courseId: course,
      kind: kind,
      start: '${date}T10:00:00.000Z',
      end: '${date}T11:00:00.000Z',
      seconds: minutes * 60,
      date: date,
    );


void main() {
  int fillOf(DayStudy d, String id) => d.fills.firstWhere((f) => f.plan.id == id).seconds;

  group('dayStudy', () {
    test('deux révisions du même cours remplies dans l\'ordre', () {
      final d = dayStudy([rev('1', 'R1', 'A', est: 60), rev('2', 'R2', 'A', est: 120)], {'A': 150 * 60});
      expect(fillOf(d, '1'), 60 * 60);
      expect(fillOf(d, '2'), 90 * 60);
    });

    test('la cochée passe après la non cochée', () {
      final d = dayStudy([rev('1', 'A', 'A', est: 60, done: true), rev('2', 'B', 'A', est: 60)], {'A': 90 * 60});
      expect(fillOf(d, '2'), 60 * 60);
      expect(fillOf(d, '1'), 30 * 60);
    });

    test('le surplus va à la dernière non cochée servie', () {
      final d = dayStudy([rev('1', 'R', 'A', est: 60)], {'A': 100 * 60});
      expect(fillOf(d, '1'), 100 * 60);
    });

    test('sans estimation : prend le reste après les estimées', () {
      final d = dayStudy([rev('1', 'A', 'A', est: 60), rev('2', 'B', 'A')], {'A': 100 * 60});
      expect(fillOf(d, '1'), 60 * 60);
      expect(fillOf(d, '2'), 40 * 60);
      expect(d.fills.fold<int>(0, (a, f) => a + f.seconds), 6000);
    });

    test('seulement sans estimation : tout à la première non cochée', () {
      final d = dayStudy([rev('1', 'A', 'A'), rev('2', 'B', 'A')], {'A': 50 * 60});
      expect(fillOf(d, '1'), 50 * 60);
      expect(fillOf(d, '2'), 0);
    });

    test('cours non prévus, tri décroissant', () {
      final d = dayStudy([rev('1', 'R', 'A', est: 60)], {'A': 30 * 60, 'B': 20 * 60, 'C': 40 * 60});
      expect([for (final u in d.unplanned) u.courseId], ['C', 'B']);
      expect([for (final u in d.unplanned) u.seconds], [40 * 60, 20 * 60]);
      expect(d.totalSeconds, 90 * 60);
    });

    test('examen ignoré', () {
      final d = dayStudy([exam('e', 'A')], {'A': 30 * 60});
      expect(d.fills, isEmpty);
      expect([for (final u in d.unplanned) u.courseId], ['A']);
    });

    test('aucune séance : parts à zéro', () {
      final d = dayStudy([rev('1', 'R', 'A', est: 60)], const {});
      expect(fillOf(d, '1'), 0);
      expect(d.totalSeconds, 0);
      expect(d.unplanned, isEmpty);
    });
  });

  test('secondsByDateAndCourse : additionne, ignore les pauses', () {
    final m = secondsByDateAndCourse([
      work('1', 'A', '2026-12-19', 20),
      work('2', 'A', '2026-12-19', 30),
      work('3', 'A', '2026-12-19', 10, kind: SessionKind.brk),
      work('4', 'B', '2026-12-18', 15),
    ]);
    expect(m['2026-12-19'], {'A': 50 * 60});
    expect(m['2026-12-18'], {'B': 15 * 60});
  });

  group('révision affichée et temps reçu (relecture finale)', () {
    test('cochée estimée + non cochée sans estimation : le temps va à la non cochée', () {
      final plans = [rev('1', 'Aaa', 'A', est: 120, done: true), rev('2', 'Bbb', 'A')];
      final d = dayStudy(plans, {'A': 60 * 60});
      final r = todayRevision(plans, d)!;
      expect(r.plan.id, '2');
      expect(fillOf(d, '2'), 60 * 60);
      expect(fillOf(d, '1'), 0);
    });

    test('non cochée sans estimation puis non cochée estimée : la carte montre celle qui a reçu le temps', () {
      final plans = [rev('1', 'Chap 1', 'A'), rev('2', 'Chap 2', 'A', est: 120)];
      final d = dayStudy(plans, {'A': 60 * 60});
      final r = todayRevision(plans, d)!;
      expect(fillOf(d, r.plan.id), 60 * 60);
    });

    test('sans temps : première non cochée', () {
      final plans = [rev('1', 'Chap 1', 'A'), rev('2', 'Chap 2', 'A', est: 120)];
      expect(todayRevision(plans, dayStudy(plans, const {}))!.plan.id, '1');
    });
  });

  group('todayRevision', () {
    test('première non cochée, autres comptées', () {
      final r = todayRevision([rev('1', 'A', 'A', done: true), rev('2', 'B', 'A'), rev('3', 'C', 'B')]);
      expect(r!.plan.id, '2');
      expect(r.others, 2);
    });

    test('toutes cochées : la dernière', () {
      final r = todayRevision([rev('1', 'A', 'A', done: true), rev('2', 'B', 'A', done: true)]);
      expect(r!.plan.id, '2');
      expect(r.others, 1);
    });

    test('examen seul : null', () {
      expect(todayRevision([exam('e', 'A')]), isNull);
    });
  });
}
