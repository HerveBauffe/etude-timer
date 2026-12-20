import 'dart:io';

import 'package:etude_timer/platform/alerts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Faux lanceur : enregistre les appels et renvoie les résultats scriptés dans l'ordre.
class _FakeRunner {
  final calls = <List<String>>[];
  final results = <Object>[]; // ProcessResult ou exception à lever

  Future<ProcessResult> call(String exe, List<String> args) async {
    calls.add([exe, ...args]);
    final r = results.isEmpty ? ProcessResult(0, 0, '', '') : results.removeAt(0);
    if (r is ProcessResult) return r;
    throw r;
  }
}

void main() {
  test("notification native : envoyée par l'appli, pas de notify-send", () async {
    final run = _FakeRunner();
    final shown = <String>[];
    final a = AlertService(run: run.call, linux: true, native: (t, b) async => shown.add('$t|$b'));
    await a.notify('Titre', 'Corps');
    expect(shown, ['Titre|Corps']);
    expect(run.calls, isEmpty);
  });

  test('canal natif absent : repli sur notify-send critique', () async {
    final run = _FakeRunner();
    final a = AlertService(run: run.call, linux: true, native: (t, b) async => throw MissingPluginException());
    await a.notify('Titre', 'Corps');
    expect(run.calls, hasLength(1));
    final c = run.calls.single;
    expect(c.first, 'notify-send');
    expect(c, containsAll(['--app-name=Étude Timer', '--urgency=critical']));
    // l'indice desktop-entry masque la notification sous GNOME 51 quand l'expéditeur n'est pas l'appli
    expect(c.any((x) => x.startsWith('--hint')), isFalse);
    expect(c.sublist(c.length - 2), ['Titre', 'Corps']);
  });

  test("notify-send absent : pas d'exception", () async {
    final run = _FakeRunner()..results.add(const ProcessException('notify-send', []));
    final a = AlertService(run: run.call, linux: true, native: (t, b) async => throw MissingPluginException());
    await a.notify('A', 'a');
    expect(run.calls, hasLength(1));
  });

  test('hors Linux : aucun appel', () async {
    final run = _FakeRunner();
    var native = 0;
    await AlertService(run: run.call, linux: false, native: (t, b) async => native++).notify('A', 'a');
    expect(run.calls, isEmpty);
    expect(native, 0);
  });
}
