import 'dart:io';

import 'package:etude_timer/platform/alerts.dart';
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

ProcessResult _ok(String out) => ProcessResult(0, 0, out, '');
ProcessResult _fail() => ProcessResult(0, 1, '', 'Unknown option --print-id');

void main() {
  const hint = '--hint=string:desktop-entry:be.etudetimer.etude_timer';

  test("notify envoie l'indice desktop-entry et --print-id", () async {
    final run = _FakeRunner()..results.add(_ok('7\n'));
    await AlertService(run: run.call, linux: true).notify('Titre', 'Corps');
    expect(run.calls, hasLength(1));
    final c = run.calls.single;
    expect(c.first, 'notify-send');
    expect(c, containsAll(['--app-name=Étude Timer', hint, '--urgency=critical', '--print-id']));
    expect(c.sublist(c.length - 2), ['Titre', 'Corps']);
    expect(c.any((a) => a.startsWith('--replace-id')), isFalse);
  });

  test('la notification suivante remplace la précédente', () async {
    final run = _FakeRunner()..results.addAll([_ok('42\n'), _ok('42\n')]);
    final a = AlertService(run: run.call, linux: true);
    await a.notify('A', 'a');
    await a.notify('B', 'b');
    expect(run.calls[1], contains('--replace-id=42'));
  });

  test('repli sans -p/-r si notify-send les refuse', () async {
    final run = _FakeRunner()..results.addAll([_fail(), _ok('')]);
    await AlertService(run: run.call, linux: true).notify('Titre', 'Corps');
    expect(run.calls, hasLength(2));
    final c = run.calls[1];
    expect(c, contains(hint));
    expect(c, isNot(contains('--print-id')));
    expect(c.any((a) => a.startsWith('--replace-id')), isFalse);
    expect(c.sublist(c.length - 2), ['Titre', 'Corps']);
  });

  test('sortie non numérique : pas de --replace-id ensuite', () async {
    final run = _FakeRunner()..results.addAll([_ok(''), _ok('')]);
    final a = AlertService(run: run.call, linux: true);
    await a.notify('A', 'a');
    await a.notify('B', 'b');
    expect(run.calls[1].any((x) => x.startsWith('--replace-id')), isFalse);
  });

  test("notify-send absent : pas d'exception", () async {
    final run = _FakeRunner()..results.add(const ProcessException('notify-send', []));
    await AlertService(run: run.call, linux: true).notify('A', 'a');
    expect(run.calls, hasLength(1));
  });

  test('hors Linux : aucun appel', () async {
    final run = _FakeRunner();
    await AlertService(run: run.call, linux: false).notify('A', 'a');
    expect(run.calls, isEmpty);
  });
}
