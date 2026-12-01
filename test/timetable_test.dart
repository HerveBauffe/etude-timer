import 'dart:io';

import 'package:etude_timer/core/timetable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Heure de Bruxelles d'un instant, au format « AAAA-MM-JJ HH:mm » (indépendant du fuseau de la machine).
String brussels(DateTime utc) {
  final t = tz.TZDateTime.from(utc, tz.getLocation('Europe/Brussels'));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}

void main() {
  tzdata.initializeTimeZones();
  final ics = File('test/fixtures/ecam_sample.ics').readAsStringSync();
  final now = DateTime(2026, 11, 3, 9);
  late Timetable t;
  setUp(() => t = parseTimetable(ics, now: now, fetchedAt: '2026-11-03T08:00:00.000Z'));

  List<String> startsOf(String title) => [for (final e in t.events) if (e.title == title) brussels(e.start)];

  test('fenêtre : examens de 2025 absents, examen ST1C du 1er décembre présent', () {
    expect(t.events.where((e) => e.start.year == 2025), isEmpty);
    final st = t.events.where((e) => e.exam?.code == 'ST1C').toList();
    expect(st, hasLength(1));
    expect(brussels(st.single.start), '2026-12-01 13:30');
  });

  test('récurrence hebdomadaire', () {
    expect(startsOf('Signals and systems'), ['2026-11-04 08:30', '2026-11-11 08:30', '2026-11-18 08:30']);
  });

  test('annulés et journées entières ignorés', () {
    expect(t.events.where((e) => e.title == 'Cours annulé' || e.title == 'Congé'), isEmpty);
  });

  test('titres génériques : noms tirés de tout le fichier', () {
    expect(t.events.map((e) => e.title), containsAll(['Thermo – théorie', 'ZZ9C – exercices']));
    expect(t.nameOf('TH2C'), 'Thermo');
    expect(t.nameOf('ZZ9C'), 'ZZ9C');
  });

  test('occurrence déplacée (RECURRENCE-ID) et date exclue (EXDATE)', () {
    expect(startsOf('Physique générale'), ['2026-11-05 08:30', '2026-11-19 14:00']);
  });

  test('détection des examens', () {
    expect(t.events.firstWhere((e) => e.exam?.code == 'ST1C').exam!.kind, 'écrit');
    expect(t.events.firstWhere((e) => e.exam?.code == 'OM1C').exam!.kind, 'oral');
    expect(t.events.firstWhere((e) => e.title == 'Signals and systems').exam, isNull);
  });

  test('codes de cours', () {
    expect(t.codes, containsAll(['XX3T', 'TH2C', 'ZZ9C', 'ST1C', 'OM1C', 'PH1C']));
    expect(t.events.where((e) => e.title == 'Projet atelier').every((e) => e.code == null), isTrue);
  });

  test('aller-retour JSON', () {
    final back = Timetable.fromJson(t.toJson());
    expect(back.toJson(), t.toJson());
    expect(back.events.first.start.isUtc, isTrue);
  });

  test('fichier illisible refusé', () {
    expect(() => parseTimetable('<html>login</html>', now: now, fetchedAt: 'x'), throwsA(isA<TimetableException>()));
  });

  test('événements triés', () {
    for (var i = 1; i < t.events.length; i++) {
      expect(t.events[i - 1].start.isAfter(t.events[i].start), isFalse);
    }
  });
}
