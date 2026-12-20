import 'package:etude_timer/core/day_study.dart';
import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/motivation.dart';
import 'package:etude_timer/core/planning.dart';
import 'package:etude_timer/core/quadri.dart';
import 'package:etude_timer/core/stats.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  group('DayIndex', () {
    late Device d;
    late Course a, b, hidden;
    setUp(() {
      d = Device.create(FakeClock(DateTime(2026, 12, 20, 14)));
      final ue = d.store.addUE('UE');
      a = d.store.addCourse('A', ue.id);
      b = d.store.addCourse('B', ue.id);
      hidden = d.store.addCourse('Q2', ue.id, quadri: 2);
      d.store.addSession(courseId: a.id, start: DateTime(2026, 12, 19, 8), end: DateTime(2026, 12, 19, 9));
      d.store.addSession(courseId: b.id, start: DateTime(2026, 12, 19, 10), end: DateTime(2026, 12, 19, 10, 30));
      d.store.addSession(courseId: a.id, start: DateTime(2026, 12, 20, 8), end: DateTime(2026, 12, 20, 8, 25));
      d.store.addSession(courseId: hidden.id, start: DateTime(2026, 12, 20, 9), end: DateTime(2026, 12, 20, 10));
      d.store.addPlan(kind: PlanKind.revision, title: 'Zèbre', courseId: a.id, date: '2026-12-20');
      d.store.addPlan(kind: PlanKind.revision, title: 'Abeille', courseId: b.id, date: '2026-12-20');
      d.store.addPlan(kind: PlanKind.exam, title: 'Examen', courseId: a.id, date: '2026-12-20', time: '09:00');
      d.store.addPlan(kind: PlanKind.revision, title: 'Caché', courseId: hidden.id, date: '2026-12-20');
    });

    DayIndex build(QuadriFilter f) => DayIndex.build(d.store.data, visible: {
          for (final c in d.store.data.courses)
            if (f.matches(c.quadri)) c.id,
        });

    test('temps par jour et par cours des cours visibles, comme secondsByDateAndCourse', () {
      final i = build(QuadriFilter.q1);
      final expected = secondsByDateAndCourse(workSessions(d.store.data, courseIds: i.visible));
      expect(i.studiedOn('2026-12-19'), expected['2026-12-19']);
      expect(i.studiedOn('2026-12-20'), {a.id: 25 * 60});
      expect(i.studiedOn('2026-12-01'), isEmpty);
    });

    test('plans du jour : mêmes éléments et même ordre que plansOn', () {
      final i = build(QuadriFilter.q1);
      final expected = plansOn(d.store.data, '2026-12-20', courseIds: i.visible);
      expect([for (final p in i.plansOn('2026-12-20')) p.id], [for (final p in expected) p.id]);
      expect(i.plansOn('2026-12-20').map((p) => p.title), ['Examen', 'Abeille', 'Zèbre']);
      expect(i.plansOn('2026-12-21'), isEmpty);
    });

    test('Q1+Q2 : le cours du Q2 compte aussi', () {
      final i = build(QuadriFilter.both);
      expect(i.studiedOn('2026-12-20')[hidden.id], 3600);
      expect(i.plansOn('2026-12-20').map((p) => p.title), contains('Caché'));
    });

    test('séances de travail depuis une date (pour les galets de la semaine)', () {
      final i = build(QuadriFilter.q1);
      expect(i.workSince('2026-12-20').map((s) => s.courseId), [a.id]);
      expect(i.workSince('2026-12-19'), hasLength(3));
    });

    test('série calculée depuis l\'index = studyStreak sur les séances', () {
      final i = build(QuadriFilter.q1);
      final now = DateTime(2026, 12, 20, 14);
      expect(i.streak(now, minMinutes: 20), studyStreak(i.work, now, minMinutes: 20));
      expect(i.streak(now, minMinutes: 60), studyStreak(i.work, now, minMinutes: 60));
    });

    test('série mise en cache par jour : le lendemain, même index, la série du lendemain', () {
      final i = build(QuadriFilter.q1);
      final today = DateTime(2026, 12, 20, 14);
      final tomorrow = DateTime(2026, 12, 21, 9);
      expect(i.streak(today, minMinutes: 20).current, 2);
      expect(i.streak(tomorrow, minMinutes: 20), studyStreak(i.work, tomorrow, minMinutes: 20));
      expect(i.streak(tomorrow, minMinutes: 20).todayMet, isFalse);
    });
  });

  group('AppController.dayIndex', () {
    test('réutilisé tant que rien ne change ; refait après une modification ou un changement de filtre', () {
      final d = Device.create(FakeClock(DateTime(2026, 12, 20, 14)));
      final c = buildTestController(d);
      addTearDown(c.dispose);
      final ue = d.store.addUE('UE');
      final a = d.store.addCourse('A', ue.id);
      final first = c.dayIndex;
      expect(identical(c.dayIndex, first), isTrue);
      expect(identical(c.visibleIds, c.visibleIds), isTrue);

      d.store.addSession(courseId: a.id, start: DateTime(2026, 12, 20, 8), end: DateTime(2026, 12, 20, 9));
      final second = c.dayIndex;
      expect(identical(second, first), isFalse);
      expect(second.studiedOn('2026-12-20'), {a.id: 3600});

      c.setQuadri(QuadriFilter.both);
      expect(identical(c.dayIndex, second), isFalse);
    });

    test('rechargé depuis le disque (nouveau jeu de données) : index refait', () {
      final d = Device.create(FakeClock(DateTime(2026, 12, 20, 14)));
      final c = buildTestController(d);
      addTearDown(c.dispose);
      final before = c.dayIndex;
      d.store.load();
      expect(identical(c.dayIndex, before), isFalse);
    });
  });
}
