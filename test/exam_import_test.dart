import 'package:etude_timer/core/exam_import.dart';
import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/sync.dart';
import 'package:etude_timer/core/timetable.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Examen écrit (heure locale) ; `kind` null = sans précision.
TimetableEvent exam(String code, DateTime local, {String? kind = 'écrit', String? name}) => TimetableEvent(
      start: local.toUtc(),
      end: local.add(const Duration(hours: 3)).toUtc(),
      title: '$code:${name ?? code}',
      code: code,
      exam: (code: code, name: name ?? code, kind: kind),
    );

TimetableEvent lesson(String code, DateTime local) => TimetableEvent(
    start: local.toUtc(), end: local.add(const Duration(hours: 2)).toUtc(), title: 'théorie', code: code);

Timetable tt(List<TimetableEvent> events, {String fetchedAt = '2026-11-03T08:00:00.000Z'}) =>
    Timetable(fetchedAt: fetchedAt, events: events, names: const {'TH2C': 'Thermo'});

void main() {
  late FakeClock clock;
  late Device dev;
  late String thermo;
  late String other;
  final dec1 = DateTime(2026, 12, 1, 13, 30);

  setUp(() {
    clock = FakeClock(DateTime(2026, 11, 3, 9));
    dev = Device.create(clock);
    final ue = dev.store.addUE('Physique');
    thermo = dev.store.addCourse('Thermodynamique', ue.id).id;
    other = dev.store.addCourse('Mécanique', ue.id).id;
  });

  List<PlanItem> exams() => dev.store.data.plans.where((p) => p.importKey != null).toList();

  void run(Timetable t, {bool fresh = true}) =>
      dev.store.applyExamImport(planExamImport(dev.store.data, t, now: clock.t, fresh: fresh));

  test('crée les examens des codes liés seulement', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    dev.store.setTimetableLink('ZZ9C', ignored: true);
    run(tt([exam('TH2C', dec1, name: 'Thermo'), exam('ZZ9C', dec1), exam('OM1C', dec1), lesson('TH2C', dec1)]));
    final e = exams().single;
    expect(e.id, examId('TH2C', '2026-12-01'));
    expect(e.title, 'Thermo (écrit)');
    expect(e.time, '13:30');
    expect(e.courseId, thermo);
    expect(e.kind, PlanKind.exam);
    expect(e.importedFingerprint, examFingerprint(e));
  });

  test('examen sans type : titre = nom seul', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    run(tt([exam('TH2C', dec1, name: 'Thermo', kind: null)]));
    expect(exams().single.title, 'Thermo');
  });

  test('lier plus tard crée depuis le cache', () {
    final t = tt([exam('TH2C', dec1)]);
    run(t);
    expect(exams(), isEmpty);
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    run(t, fresh: false);
    expect(exams(), hasLength(1));
  });

  test('un horaire plus récent met l\'heure à jour', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    run(tt([exam('TH2C', dec1)]));
    run(tt([exam('TH2C', DateTime(2026, 12, 1, 8, 30))], fetchedAt: '2026-11-04T08:00:00.000Z'));
    expect(exams().single.time, '08:30');
    expect(exams().single.feedFetchedAt, '2026-11-04T08:00:00.000Z');
  });

  test('un horaire plus ancien ne défait pas un import plus récent', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    run(tt([exam('TH2C', DateTime(2026, 12, 1, 8, 30))], fetchedAt: '2026-11-04T08:00:00.000Z'));
    run(tt([exam('TH2C', dec1)], fetchedAt: '2026-11-03T08:00:00.000Z'));
    expect(exams().single.time, '08:30');
  });

  test('pas de mise à jour depuis le cache seul', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    run(tt([exam('TH2C', dec1)]));
    run(tt([exam('TH2C', DateTime(2026, 12, 1, 8, 30))], fetchedAt: '2026-11-04T08:00:00.000Z'), fresh: false);
    expect(exams().single.time, '13:30');
  });

  test('examen modifié à la main : ni mis à jour ni supprimé', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    run(tt([exam('TH2C', dec1)]));
    final e = exams().single;
    dev.store.updatePlan(e.id, kind: PlanKind.exam, title: e.title, courseId: thermo, date: e.date, time: '15:00');
    run(tt([exam('TH2C', DateTime(2026, 12, 1, 8, 30))], fetchedAt: '2026-11-04T08:00:00.000Z'));
    expect(exams().single.time, '15:00');
    run(tt([lesson('TH2C', dec1)], fetchedAt: '2026-11-05T08:00:00.000Z'));
    expect(exams(), hasLength(1));
  });

  test('absent d\'un horaire frais : supprimé, avec pierre tombale', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    run(tt([exam('TH2C', dec1)]));
    final id = exams().single.id;
    run(tt([lesson('TH2C', dec1)], fetchedAt: '2026-11-04T08:00:00.000Z'));
    expect(exams(), isEmpty);
    expect(dev.store.data.tombstones, contains(id));
  });

  test('absent du cache seul : pas supprimé', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    run(tt([exam('TH2C', dec1)]));
    run(tt([lesson('TH2C', dec1)], fetchedAt: '2026-11-04T08:00:00.000Z'), fresh: false);
    expect(exams(), hasLength(1));
  });

  test('horaire frais vide : rien n\'est supprimé', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    run(tt([exam('TH2C', dec1)]));
    run(tt([], fetchedAt: '2026-11-04T08:00:00.000Z'));
    expect(exams(), hasLength(1));
  });

  test('un examen supprimé reste supprimé', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    final t = tt([exam('TH2C', dec1)]);
    run(t);
    dev.store.deletePlan(exams().single.id);
    clock.advance(minutes: 5);
    run(tt([exam('TH2C', dec1)], fetchedAt: '2026-11-04T08:00:00.000Z'));
    run(t, fresh: false);
    expect(exams(), isEmpty);
  });

  test('changer le lien déplace l\'examen', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    final t = tt([exam('TH2C', dec1)]);
    run(t);
    dev.store.setTimetableLink('TH2C', courseId: other);
    run(t, fresh: false);
    expect(exams().single.courseId, other);
    expect(exams().single.importedFingerprint, examFingerprint(exams().single));
  });

  test('ignorer un code supprime ses examens non modifiés', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    final t = tt([exam('TH2C', dec1)]);
    run(t);
    dev.store.setTimetableLink('TH2C', ignored: true);
    run(t, fresh: false);
    expect(exams(), isEmpty);
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    run(t, fresh: false);
    expect(exams(), isEmpty); // supprimé = supprimé
  });

  test('cours supprimé : le code compte comme non lié', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    dev.store.deleteCourse(thermo);
    run(tt([exam('TH2C', dec1)]));
    expect(exams(), isEmpty);
  });

  test('examens passés intouchés', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    run(tt([exam('TH2C', DateTime(2026, 11, 4, 9))]));
    clock.advance(days: 2);
    run(tt([lesson('TH2C', dec1)], fetchedAt: '2026-11-05T08:00:00.000Z'));
    expect(exams(), hasLength(1));
  });

  test('même code, même jour : le plus tôt gagne', () {
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    run(tt([exam('TH2C', DateTime(2026, 12, 1, 8, 30)), exam('TH2C', dec1)]));
    expect(exams().single.time, '08:30');
  });

  test('deux appareils convergent', () {
    final b = Device.create(clock);
    final t = tt([exam('TH2C', dec1)]);
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    b.store.replaceAll(AppData.fromJson(dev.store.data.toJson()));
    run(t);
    clock.advance(seconds: 3);
    b.store.applyExamImport(planExamImport(b.store.data, t, now: clock.t, fresh: true));
    final now = clock.t;
    final ab = mergeData(dev.store.data, b.store.data, now: now);
    final ba = mergeData(b.store.data, dev.store.data, now: now);
    expect(canonicalJson(ab), canonicalJson(ba));
    expect(ab.plans.where((p) => p.importKey != null), hasLength(1));
  });

  test('un examen supprimé ailleurs n\'est pas ressuscité par un appareil pas encore synchronisé', () {
    final b = Device.create(clock);
    dev.store.setTimetableLink('TH2C', courseId: thermo);
    b.store.replaceAll(AppData.fromJson(dev.store.data.toJson())); // B : le lien, pas encore l'examen
    final t = tt([exam('TH2C', dec1)]);
    run(t);
    clock.advance(minutes: 1);
    dev.store.deletePlan(examId('TH2C', '2026-12-01')); // supprimé sur A
    clock.advance(hours: 1);
    b.store.applyExamImport(planExamImport(b.store.data, t, now: clock.t, fresh: true)); // B l'importe plus tard
    final merged = mergeData(dev.store.data, b.store.data, now: clock.t);
    expect(merged.plans.where((p) => p.importKey != null), isEmpty);
    expect(canonicalJson(merged), canonicalJson(mergeData(b.store.data, dev.store.data, now: clock.t)));
  });
}
