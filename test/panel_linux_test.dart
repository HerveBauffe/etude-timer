import 'dart:convert';
import 'dart:io';

import 'package:etude_timer/core/session.dart';
import 'package:etude_timer/platform/panel_linux.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('panel'));
  tearDown(() => tmp.deleteSync(recursive: true));

  const work = SessionPlan(active: true, bar: PanelBar(kind: 'work', startMs: 1000, endMs: 2000));

  test('écrit la barre avec le PID', () async {
    final b = PanelFileBackend(dir: tmp.path, pid: 42);
    await b.apply(work);
    expect(jsonDecode(File(b.path).readAsStringSync()),
        {'pid': 42, 'kind': 'work', 'startMs': 1000, 'endMs': 2000, 'frozen': null});
  });

  test('crée le dossier s\'il manque', () async {
    final b = PanelFileBackend(dir: '${tmp.path}/etude-timer', pid: 42);
    await b.apply(work);
    expect(File(b.path).existsSync(), isTrue);
  });

  test('pas de barre : supprime le fichier', () async {
    final b = PanelFileBackend(dir: tmp.path, pid: 42);
    await b.apply(SessionPlan.inactive); // aucun fichier : pas d'exception
    await b.apply(work);
    await b.apply(SessionPlan.inactive);
    expect(File(b.path).existsSync(), isFalse);
  });

  test('écriture atomique : pas de fichier temporaire laissé', () async {
    final b = PanelFileBackend(dir: tmp.path, pid: 42);
    await b.apply(work);
    expect(tmp.listSync().map((e) => e.uri.pathSegments.last), ['panel.json']);
  });

  test('dossier impossible à créer : aucune exception', () async {
    final f = File('${tmp.path}/fichier')..writeAsStringSync('x');
    final b = PanelFileBackend(dir: '${f.path}/x', pid: 42);
    await b.apply(work);
    await b.apply(SessionPlan.inactive);
  });

  test('defaultDir', () {
    expect(PanelFileBackend.defaultDir({'XDG_RUNTIME_DIR': '/run/user/1000'}), '/run/user/1000/etude-timer');
    expect(PanelFileBackend.defaultDir({}), isNull);
    expect(PanelFileBackend.defaultDir({'XDG_RUNTIME_DIR': ''}), isNull);
  });
}
