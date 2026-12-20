import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/planning.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  group('rollingWeeks', () {
    test('dimanche 20/12/2026 : du 7 déc. au 10 janv.', () {
      final w = rollingWeeks(DateTime(2026, 12, 20));
      expect(w, hasLength(5));
      expect(w.first.first, DateTime(2026, 12, 7));
      expect(w.last.last, DateTime(2027, 1, 10));
      for (final row in w) {
        expect(row, hasLength(7));
        expect(row.first.weekday, DateTime.monday);
      }
    });

    test('lundi 14/12/2026 : commence aussi le 7 déc.', () {
      expect(rollingWeeks(DateTime(2026, 12, 14)).first.first, DateTime(2026, 12, 7));
    });
  });

  group('movePlan', () {
    test('déplace une révision et garde done', () {
      final clock = FakeClock();
      final store = Device.create(clock).store;
      final ue = store.addUE('UE');
      final course = store.addCourse('Cours', ue.id);
      final p = store.addPlan(kind: PlanKind.revision, title: 'Rév', courseId: course.id, date: '2026-12-20');
      store.setPlanDone(p.id, true);
      final before = store.data.plans.single.updatedAt;
      clock.advance(minutes: 1);
      store.movePlan(p.id, '2026-12-22');
      final after = store.data.plans.single;
      expect(after.date, '2026-12-22');
      expect(after.done, isTrue);
      expect(after.updatedAt, isNot(before));
    });

    test('ignore un examen', () {
      final store = Device.create(FakeClock()).store;
      final ue = store.addUE('UE');
      final course = store.addCourse('Cours', ue.id);
      final p = store.addPlan(kind: PlanKind.exam, title: 'Exam', courseId: course.id, date: '2026-12-20');
      store.movePlan(p.id, '2026-12-22');
      expect(store.data.plans.single.date, '2026-12-20');
    });
  });
}
