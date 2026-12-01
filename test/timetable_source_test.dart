import 'dart:convert';
import 'dart:io';

import 'package:etude_timer/core/device_config.dart';
import 'package:etude_timer/core/timetable.dart';
import 'package:etude_timer/core/timetable_source.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

const _ics = 'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nEND:VCALENDAR\r\n';

/// Serveur local : répond selon le chemin demandé.
Future<HttpServer> _server() async {
  final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  s.listen((req) {
    final r = req.response;
    switch (req.uri.path) {
      case '/ok':
        r.write(_ics);
      case '/bom':
        r.add([0xEF, 0xBB, 0xBF, ...utf8.encode(_ics)]);
      case '/forbidden':
        r.statusCode = 403;
      case '/html':
        r.write('<html>Connexion requise</html>');
    }
    r.close();
  });
  return s;
}

void main() {
  late HttpServer server;
  setUp(() async => server = await _server());
  tearDown(() => server.close(force: true));

  String url(String path) => 'http://127.0.0.1:${server.port}$path?token=SECRET';

  Future<TimetableException> failure(String u) async {
    try {
      await downloadIcs(u);
    } on TimetableException catch (e) {
      return e;
    }
    fail('aucune erreur pour $u');
  }

  void noLeak(TimetableException e) {
    expect(e.toString(), isNot(contains('SECRET')));
    expect(e.toString(), isNot(contains('127.0.0.1')));
    expect(e.toString(), isNot(contains('example.test')));
  }

  test('téléchargement : texte ICS', () async {
    expect(await downloadIcs(url('/ok')), _ics);
  });

  test('BOM UTF-8 accepté et retiré', () async {
    expect(await downloadIcs(url('/bom')), _ics);
  });

  test('HTTP 403 : message sans le lien', () async {
    final e = await failure(url('/forbidden'));
    expect(e.message, contains('HTTP 403'));
    noLeak(e);
  });

  test('page HTML refusée', () async {
    final e = await failure(url('/html'));
    expect(e.message, "La réponse n'est pas un calendrier ICS");
    noLeak(e);
  });

  test('http:// refusé hors machine locale', () async {
    final e = await failure('http://example.test/x?token=SECRET');
    expect(e.message, 'Lien ECAM invalide (https requis)');
    noLeak(e);
  });

  test('serveur injoignable : message sans le lien', () async {
    final e = await failure('https://127.0.0.1:1/x?token=SECRET');
    expect(e.message, 'Téléchargement impossible');
    noLeak(e);
  });

  test('cache : aller-retour, fichier absent ou illisible → null', () {
    final d = Device.create(FakeClock());
    expect(loadTimetableCache(d.paths), isNull);
    final t = Timetable(fetchedAt: '2026-11-03T08:00:00.000Z', names: const {'TH2C': 'Thermo'}, events: [
      TimetableEvent(start: DateTime.utc(2026, 11, 3, 7, 30), end: DateTime.utc(2026, 11, 3, 9), title: 'Thermo – théorie', code: 'TH2C'),
    ]);
    saveTimetableCache(d.paths, t);
    expect(loadTimetableCache(d.paths)!.toJson(), t.toJson());
    File(d.paths.timetableFile).writeAsStringSync('{pas du json');
    expect(loadTimetableCache(d.paths), isNull);
  });

  test('device.json garde le lien ECAM', () {
    final d = Device.create(FakeClock());
    d.config.ecamIcsUrl = 'https://example.test/ics?token=SECRET';
    d.config.save();
    expect((DeviceConfig(d.paths)..load()).ecamIcsUrl, 'https://example.test/ics?token=SECRET');
  });
}
