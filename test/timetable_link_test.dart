import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  test('PlanItem : champs d\'import en JSON', () {
    final p = PlanItem(
      id: 'ecam-TH2C-2026-12-01', kind: PlanKind.exam, title: 'Thermo (écrit)', courseId: 'c1', date: '2026-12-01',
      time: '13:30', importKey: 'TH2C|2026-12-01', importedFingerprint: 'c1|2026-12-01|13:30|Thermo (écrit)',
      feedFetchedAt: '2026-11-03T08:00:00.000Z',
    );
    final back = PlanItem.fromJson(p.toJson());
    expect(back.importKey, 'TH2C|2026-12-01');
    expect(back.importedFingerprint, 'c1|2026-12-01|13:30|Thermo (écrit)');
    expect(back.feedFetchedAt, '2026-11-03T08:00:00.000Z');
    expect(PlanItem.fromJson({'id': 'x', 'kind': 'exam', 'courseId': 'c', 'date': '2026-12-01'}).importKey, isNull);
  });

  test('TimetableLink : JSON et AppData', () {
    final d = AppData(timetableLinks: [TimetableLink(id: 'TH2C', courseId: 'c1', updatedAt: '2026-11-03T08:00:00.000Z')]);
    final back = AppData.fromJson(d.toJson());
    expect(back.timetableLinks.single.id, 'TH2C');
    expect(back.timetableLinks.single.courseId, 'c1');
    expect(back.timetableLinks.single.ignored, isFalse);
    expect(AppData.fromJson({}).timetableLinks, isEmpty);
  });

  test('fusion symétrique, le lien le plus récent gagne', () {
    final a = AppData(timetableLinks: [TimetableLink(id: 'TH2C', courseId: 'c1', updatedAt: '2026-11-03T08:00:00.000Z')]);
    final b = AppData(timetableLinks: [
      TimetableLink(id: 'TH2C', ignored: true, updatedAt: '2026-11-03T09:00:00.000Z'),
      TimetableLink(id: 'ZZ9C', courseId: 'c2', updatedAt: '2026-11-03T07:00:00.000Z'),
    ]);
    final now = DateTime.utc(2026, 11, 3, 10);
    final ab = mergeData(a, b, now: now);
    expect(canonicalJson(ab), canonicalJson(mergeData(b, a, now: now)));
    final th = ab.timetableLinks.firstWhere((l) => l.id == 'TH2C');
    expect(th.ignored, isTrue);
    expect(ab.timetableLinks, hasLength(2));
  });

  test('setTimetableLink crée puis met à jour le lien', () {
    final clock = FakeClock();
    final d = Device.create(clock);
    d.store.setTimetableLink('TH2C', courseId: 'c1');
    expect(d.store.data.timetableLinks.single.courseId, 'c1');
    clock.advance(minutes: 1);
    d.store.setTimetableLink('TH2C', ignored: true);
    final l = d.store.data.timetableLinks.single;
    expect(l.ignored, isTrue);
    expect(l.courseId, isNull);
    expect(DateTime.parse(l.updatedAt).toLocal(), clock.t);
  });
}
