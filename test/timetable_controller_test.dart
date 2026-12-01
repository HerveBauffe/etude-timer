import 'dart:io';

import 'package:etude_timer/core/timetable.dart';
import 'package:etude_timer/core/timetable_source.dart';
import 'package:etude_timer/ui/controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  final ics = File('test/fixtures/ecam_sample.ics').readAsStringSync();
  const emptyIcs = 'BEGIN:VCALENDAR\nVERSION:2.0\nEND:VCALENDAR\n';
  late FakeClock clock;
  late Device dev;
  late AppController c;
  late Future<String> Function(String) download;

  setUp(() {
    clock = FakeClock(DateTime(2026, 11, 3, 9));
    dev = Device.create(clock);
    dev.config.ecamIcsUrl = 'https://example.test/ics?token=SECRET';
    download = (_) async => ics;
    c = buildTestController(dev, downloadIcs: (u) => download(u));
  });
  tearDown(() => c.dispose());

  test('actualiser : cache écrit, examens des codes liés créés', () async {
    final ue = dev.store.addUE('U');
    dev.store.setTimetableLink('ST1C', courseId: dev.store.addCourse('Stabilité', ue.id).id);
    await c.refreshTimetable();
    expect(c.timetableError, isNull);
    expect(c.timetable, isNotNull);
    expect(loadTimetableCache(dev.paths), isNotNull);
    expect(dev.store.data.plans.where((p) => p.importKey != null).single.title, 'Stabilite (écrit)');
    expect(c.undecidedCodes, c.timetable!.codes.length - 1);
  });

  test('échec : erreur affichée, cache et examens conservés', () async {
    final ue = dev.store.addUE('U');
    dev.store.setTimetableLink('ST1C', courseId: dev.store.addCourse('Stabilité', ue.id).id);
    await c.refreshTimetable();
    download = (_) async => throw const TimetableException('Téléchargement impossible');
    await c.refreshTimetable();
    expect(c.timetableError, 'Téléchargement impossible');
    expect(c.timetable, isNotNull);
    expect(dev.store.data.plans.where((p) => p.importKey != null), hasLength(1));
  });

  test('horaire vide après un horaire plein : refusé, rien supprimé', () async {
    final ue = dev.store.addUE('U');
    dev.store.setTimetableLink('ST1C', courseId: dev.store.addCourse('Stabilité', ue.id).id);
    await c.refreshTimetable();
    download = (_) async => emptyIcs;
    await c.refreshTimetable();
    expect(c.timetableError, contains('vide'));
    expect(c.timetable!.events, isNotEmpty);
    expect(dev.store.data.plans.where((p) => p.importKey != null), hasLength(1));
  });

  test('lier un code crée ses examens sans téléchargement', () async {
    await c.refreshTimetable();
    download = (_) async => throw StateError('pas de téléchargement attendu');
    final ue = dev.store.addUE('U');
    c.linkCode('ST1C', courseId: dev.store.addCourse('Stabilité', ue.id).id);
    expect(dev.store.data.plans.where((p) => p.importKey != null), hasLength(1));
    expect(c.timetableError, isNull);
  });

  test('sans lien ECAM : rien', () async {
    dev.config.ecamIcsUrl = '';
    await c.refreshTimetable();
    expect(c.timetable, isNull);
    expect(c.timetableError, isNull);
  });
}
