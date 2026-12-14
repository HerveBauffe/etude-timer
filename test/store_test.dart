import 'dart:convert';
import 'dart:io';

import 'package:etude_timer/core/data_store.dart';
import 'package:etude_timer/core/device_config.dart';
import 'package:etude_timer/core/merge.dart';
import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/paths.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late FakeClock clock;
  late Device dev;
  late DataStore store;

  setUp(() {
    clock = FakeClock();
    dev = Device.create(clock);
    store = dev.store;
  });

  group('arborescence', () {
    test('dossier > dossier > UE > cours, renommer', () {
      final year = store.addFolder('2026-2027');
      final q1 = store.addFolder('Quadri 1', parentId: year.id);
      final ue = store.addUE('Physique', folderId: q1.id);
      final c = store.addCourse('Mécanique', ue.id);
      store.updateCourse(c.id, name: 'Mécanique du point');
      store.renameUE(ue.id, 'Physique générale');
      store.renameFolder(q1.id, 'Q1');
      expect(store.data.courses.single.name, equals('Mécanique du point'));
      expect(store.data.ues.single.name, equals('Physique générale'));
      expect(store.data.folders.last.name, equals('Q1'));
    });

    test('supprimer un dossier : sous-dossiers supprimés, UE remontées à la racine', () {
      final a = store.addFolder('A');
      final b = store.addFolder('B', parentId: a.id);
      final ue = store.addUE('UE', folderId: b.id);
      store.deleteFolder(a.id);
      expect(store.data.folders, isEmpty);
      expect(store.data.ues.single.folderId, isNull);
      expect(store.data.ues.single.id, equals(ue.id));
      expect(store.data.tombstones.containsKey(a.id), isTrue);
      expect(store.data.tombstones.containsKey(b.id), isTrue);
    });

    test('supprimer une UE : ses cours et leurs séances disparaissent', () {
      final ue = store.addUE('UE');
      final c = store.addCourse('Cours', ue.id);
      store.addManualTime(courseId: c.id, seconds: 600, date: '2026-10-01');
      final other = store.addUE('Autre');
      final oc = store.addCourse('Autre cours', other.id);
      store.addManualTime(courseId: oc.id, seconds: 60, date: '2026-10-01');
      store.deleteUE(ue.id);
      expect(store.data.ues, hasLength(1));
      expect(store.data.courses, hasLength(1));
      expect(store.data.sessions, hasLength(1));
    });

    test('archiver / désarchiver une UE conserve l\'historique', () {
      final ue = store.addUE('UE');
      final c = store.addCourse('Cours', ue.id);
      store.addManualTime(courseId: c.id, seconds: 600, date: '2026-10-01');
      store.archiveUE(ue.id, true);
      expect(store.data.ues.single.archived, isTrue);
      expect(store.data.ues.single.archivedAt, isNotNull);
      expect(store.data.sessions, hasLength(1));
      store.archiveUE(ue.id, false);
      expect(store.data.ues.single.archived, isFalse);
      expect(store.data.ues.single.archivedAt, isNull);
    });
  });

  group('séances', () {
    late Course course;
    setUp(() {
      final ue = store.addUE('UE');
      course = store.addCourse('Cours', ue.id);
    });

    test('la date d\'une séance est la date LOCALE de début', () {
      final start = DateTime(2026, 10, 23, 23, 30);
      final s = store.addSession(courseId: course.id, mode: 'pomodoro', start: start, end: start.add(const Duration(minutes: 25)));
      expect(s.date, equals('2026-10-23'));
      expect(s.seconds, equals(1500));
    });

    test('un bloc Pomodoro qui franchit minuit est découpé en deux séances', () {
      final start = DateTime(2026, 12, 14, 23);
      final last = store.addSession(courseId: course.id, mode: 'pomodoro', start: start, end: DateTime(2026, 12, 15, 0, 10), seconds: 4200);
      final ss = store.data.sessions;
      expect(ss.map((s) => s.date), ['2026-12-14', '2026-12-15']);
      expect(ss.map((s) => s.seconds), [3600, 600]);
      expect(last.id, ss.last.id);
    });

    test('le temps manuel long n\'est jamais découpé', () {
      store.addManualTime(courseId: course.id, seconds: 15 * 3600, date: '2026-12-14');
      expect(store.data.sessions.length, 1);
      expect(store.data.sessions.single.seconds, 15 * 3600);
    });

    test('temps manuel, correction de durée et de date', () {
      final s = store.addManualTime(courseId: course.id, seconds: 1800, date: '2026-10-10');
      expect(s.date, equals('2026-10-10'));
      expect(s.mode, isNull);
      store.updateSessionTime(s.id, seconds: 3600, date: '2026-10-11');
      final u = store.data.sessions.single;
      expect(u.seconds, equals(3600));
      expect(u.date, equals('2026-10-11'));
      expect(DateTime.parse(u.end).difference(DateTime.parse(u.start)).inSeconds, equals(3600));
    });

    test('corriger la durée sans changer la date garde l\'heure de début', () {
      final start = DateTime(2026, 10, 20, 9, 0);
      final s = store.addSession(courseId: course.id, mode: 'pomodoro', start: start, end: start.add(const Duration(minutes: 25)));
      store.updateSessionTime(s.id, seconds: 45 * 60, date: '2026-10-20');
      var u = store.data.sessions.single;
      expect(DateTime.parse(u.start).toLocal(), equals(start));
      expect(DateTime.parse(u.end).toLocal(), equals(DateTime(2026, 10, 20, 9, 45)));
      expect(u.date, equals('2026-10-20'));
      expect(u.seconds, equals(45 * 60));
      // Date différente : ré-ancrage à midi sur la nouvelle date.
      store.updateSessionTime(s.id, seconds: 45 * 60, date: '2026-10-21');
      u = store.data.sessions.single;
      expect(DateTime.parse(u.start).toLocal(), equals(DateTime(2026, 10, 21, 12)));
      expect(DateTime.parse(u.end).toLocal(), equals(DateTime(2026, 10, 21, 12, 45)));
      expect(u.date, equals('2026-10-21'));
    });

    test('repère : aucune séance créée, le plus récent est le dernier des repères ouverts', () {
      store.addNote(course.id, '  page 12  ');
      expect(store.data.sessions, isEmpty);
      expect(store.openNotesFor(course.id).last.text, equals('page 12'));
      clock.advance(hours: 1);
      store.addNote(course.id, 'page 20');
      expect(store.openNotesFor(course.id).last.text, equals('page 20'));
    });

    test('supprimer une séance', () {
      final s = store.addManualTime(courseId: course.id, seconds: 60, date: '2026-10-10');
      store.deleteSession(s.id);
      expect(store.data.sessions, isEmpty);
      expect(store.data.tombstones.containsKey(s.id), isTrue);
    });
  });

  group('blocus', () {
    test('plusieurs blocus indépendants, dates inversées corrigées', () {
      final b = store.addBlocus('Janvier', '2027-01-20', '2027-01-05');
      expect(b.startDate, equals('2027-01-05'));
      expect(b.endDate, equals('2027-01-20'));
      store.addBlocus('Juin', '2027-06-01', '2027-06-20');
      expect(store.data.blocus, hasLength(2));
      store.updateBlocus(b.id, name: 'Blocus de janvier', endDate: '2027-01-01');
      final u = store.data.blocus.first;
      expect(u.name, equals('Blocus de janvier'));
      expect(u.startDate, equals('2027-01-01'));
      expect(u.endDate, equals('2027-01-05'));
    });

    test('supprimer un blocus ne touche pas aux séances', () {
      final ue = store.addUE('UE');
      final c = store.addCourse('C', ue.id);
      store.addManualTime(courseId: c.id, seconds: 600, date: '2027-01-10');
      final b = store.addBlocus('Janvier', '2027-01-05', '2027-01-20');
      store.deleteBlocus(b.id);
      expect(store.data.blocus, isEmpty);
      expect(store.data.sessions, hasLength(1));
    });
  });

  group('objectifs', () {
    test('valeurs par défaut et bornes', () {
      final d = Settings.fromJson({});
      expect(d.weeklyGoalMinutes, equals(600));
      expect(d.streakMinMinutes, equals(60));
      final lo = Settings.fromJson({'goals': {'weeklyMinutes': 1, 'streakMinMinutes': 0}});
      expect(lo.weeklyGoalMinutes, equals(60));
      expect(lo.streakMinMinutes, equals(5));
      final hi = Settings.fromJson({'goals': {'weeklyMinutes': 99999, 'streakMinMinutes': 9999}});
      expect(hi.weeklyGoalMinutes, equals(6000));
      expect(hi.streakMinMinutes, equals(600));
    });

    test('aller-retour JSON, palette inchangée', () {
      final s = Settings(weeklyGoalMinutes: 900, streakMinMinutes: 30, palette: 'teal');
      final r = Settings.fromJson(s.toJson());
      expect(r.weeklyGoalMinutes, equals(900));
      expect(r.streakMinMinutes, equals(30));
      expect(r.palette, equals('teal'));
      expect((s.toJson()['goals'] as Map)['weeklyMinutes'], equals(900));
    });

    test('fusion : le réglage le plus récent gagne', () {
      final a = AppData(settings: Settings(), settingsUpdatedAt: '2026-12-01T10:00:00.000Z');
      final b = AppData(settings: Settings(weeklyGoalMinutes: 900), settingsUpdatedAt: '2026-12-01T12:00:00.000Z');
      expect(mergeData(a, b).settings.weeklyGoalMinutes, equals(900));
      expect(mergeData(b, a).settings.weeklyGoalMinutes, equals(900));
    });

    // Une ancienne version (2.3.x) réécrit data.json sans la clé `goals`, avec le même
    // `settingsUpdatedAt` : à égalité, les objectifs personnalisés doivent survivre.
    const ts = '2026-12-01T10:00:00.000Z';
    String settingsOf(AppData d) => jsonEncode(d.settings.toJson());

    test('fusion à égalité : les objectifs personnalisés gagnent sur les valeurs par défaut', () {
      final custom = AppData(
          settings: Settings(weeklyGoalMinutes: 300, streakMinMinutes: 30), settingsUpdatedAt: ts);
      final old = AppData(settings: Settings(), settingsUpdatedAt: ts);
      // « 300 » trie sous « 600 » : l'ancienne règle JSON seule aurait gardé les valeurs par défaut.
      final ab = mergeData(custom, old);
      final ba = mergeData(old, custom);
      expect(ab.settings.weeklyGoalMinutes, equals(300));
      expect(ab.settings.streakMinMinutes, equals(30));
      expect(settingsOf(ab), equals(settingsOf(ba)));
    });

    test('fusion à égalité : un seul objectif changé suffit', () {
      final custom = AppData(settings: Settings(streakMinMinutes: 45), settingsUpdatedAt: ts);
      // Le JSON par défaut trierait plus haut (thème « light » > « dark ») : la règle des objectifs prime.
      final old = AppData(settings: Settings(themeMode: 'light'), settingsUpdatedAt: ts);
      expect(mergeData(custom, old).settings.streakMinMinutes, equals(45));
      expect(mergeData(old, custom).settings.streakMinMinutes, equals(45));
    });

    test('fusion à égalité : deux objectifs personnalisés → règle JSON, symétrique', () {
      final a = AppData(settings: Settings(weeklyGoalMinutes: 900), settingsUpdatedAt: ts);
      final b = AppData(settings: Settings(weeklyGoalMinutes: 1200), settingsUpdatedAt: ts);
      final ab = mergeData(a, b);
      expect(settingsOf(ab), equals(settingsOf(mergeData(b, a))));
      final expected = settingsOf(a).compareTo(settingsOf(b)) >= 0 ? 900 : 1200;
      expect(ab.settings.weeklyGoalMinutes, equals(expected));
    });

    test('fusion : un horodatage plus récent gagne même avec les objectifs par défaut', () {
      final custom = AppData(settings: Settings(weeklyGoalMinutes: 900), settingsUpdatedAt: ts);
      final newer = AppData(settings: Settings(), settingsUpdatedAt: '2026-12-01T11:00:00.000Z');
      expect(mergeData(custom, newer).settings.weeklyGoalMinutes, equals(600));
      expect(mergeData(newer, custom).settings.weeklyGoalMinutes, equals(600));
    });
  });

  group('persistance', () {
    test('recharge exactement ce qui a été écrit', () {
      final ue = store.addUE('UE');
      final c = store.addCourse('Cours', ue.id);
      store.addManualTime(courseId: c.id, seconds: 90, date: '2026-10-10');
      store.addNote(c.id, 'ok');
      store.addBlocus('B', '2026-10-01', '2026-10-31');
      store.updateSettings((s) {
        s.workMin = 40;
        s.palette = 'teal';
      });
      final again = DataStore(dev.paths, now: clock.call)..load();
      expect(jsonEncode(again.data.toJson()), equals(jsonEncode(store.data.toJson())));
      expect(again.data.settings.workMin, equals(40));
    });

    test('fichier corrompu : copie .corrupt conservée, repart à vide', () {
      File(store.filePath).writeAsStringSync('{ pas du json');
      final again = DataStore(dev.paths, now: clock.call)..load();
      expect(again.data.courses, isEmpty);
      final kept = dev.dir.listSync().whereType<File>().where((f) => f.path.contains('.corrupt-'));
      expect(kept, hasLength(1));
      expect(kept.single.readAsStringSync(), equals('{ pas du json'));
    });

    test('écriture impossible : erreur signalée, données gardées en mémoire, puis rétablie', () {
      final ue = store.addUE('UE');
      expect(store.writeError, isNull);
      final dir = File(store.filePath).parent.path;
      Process.runSync('chmod', ['555', dir]);
      addTearDown(() => Process.runSync('chmod', ['755', dir]));
      final c1 = store.addCourse('Cours 1', ue.id);
      expect(store.writeError, isNotNull);
      expect(store.courseById(c1.id), isNotNull);
      Process.runSync('chmod', ['755', dir]);
      final c2 = store.addCourse('Cours 2', ue.id);
      expect(store.writeError, isNull);
      final again = DataStore(dev.paths, now: clock.call)..load();
      expect(again.courseById(c1.id), isNotNull);
      expect(again.courseById(c2.id), isNotNull);
    },
        skip: Platform.isWindows ||
            (Process.runSync('id', ['-u']).stdout as String).trim() == '0');

    test('le thème enregistré est repris tel quel, même sans numéro de version', () {
      File(store.filePath).writeAsStringSync(jsonEncode({'settings': {'theme': 'light'}}));
      final s = DataStore(dev.paths, now: clock.call)..load();
      expect(s.data.settings.themeMode, equals('light'));
    });

    test('device.json (mot de passe en clair) est en 600, fichier temporaire compris', () {
      final cfg = DeviceConfig(dev.paths);
      cfg.webdav = WebdavConfig(enabled: true, url: 'https://a/dav', password: 'secret');
      cfg.save();
      expect(FileStat.statSync(dev.paths.deviceFile).mode & 0x1FF, equals(0x180));
      expect(File('${dev.paths.deviceFile}.tmp').existsSync(), isFalse);
      // Une deuxième sauvegarde (fichier déjà présent) garde les mêmes droits.
      cfg.save();
      expect(FileStat.statSync(dev.paths.deviceFile).mode & 0x1FF, equals(0x180));
    }, skip: Platform.isWindows ? 'pas de permissions POSIX sous Windows' : false);

    test('dossier synchronisé : les ajouts des deux machines sont conservés', () {
      // Même data.json vu par deux machines via Syncthing/Nextcloud.
      final ue = store.addUE('UE commune');
      final cB = store.addCourse('Cours B', ue.id);
      final a = DataStore(AppPaths.at(dev.dir.path), now: clock.call)..load();
      final b = DataStore(AppPaths.at(dev.dir.path), now: clock.call)..load();
      clock.advance(minutes: 1);
      final cA = a.addCourse('Cours A', ue.id);
      final sA = a.addManualTime(courseId: cA.id, seconds: 600, date: '2026-10-20');
      clock.advance(minutes: 1);
      // B garde ses anciennes données en mémoire ; sa séance (plus récente) doit gagner aussi.
      final sB = b.addManualTime(courseId: cB.id, seconds: 900, date: '2026-10-21');
      expect(b.data.courses.map((c) => c.id), containsAll([cA.id, cB.id]));
      final again = DataStore(AppPaths.at(dev.dir.path), now: clock.call)..load();
      expect(again.data.courses.map((c) => c.id), containsAll([cA.id, cB.id]));
      expect(again.data.sessions.map((s) => s.id), containsAll([sA.id, sB.id]));
      expect(again.data.sessions, hasLength(2));
    });

    test('dossier synchronisé : une suppression de A n\'est pas ressuscitée par B', () {
      final ue = store.addUE('UE');
      final c = store.addCourse('Cours', ue.id);
      final s = store.addManualTime(courseId: c.id, seconds: 60, date: '2026-10-20');
      final a = DataStore(AppPaths.at(dev.dir.path), now: clock.call)..load();
      final b = DataStore(AppPaths.at(dev.dir.path), now: clock.call)..load();
      clock.advance(minutes: 1);
      a.deleteSession(s.id);
      clock.advance(minutes: 1);
      b.addUE('Autre UE');
      expect(b.data.sessions, isEmpty);
      final again = DataStore(AppPaths.at(dev.dir.path), now: clock.call)..load();
      expect(again.data.sessions, isEmpty);
      expect(again.data.tombstones, contains(s.id));
      expect(again.data.ues, hasLength(2));
    });

    test('dossier synchronisé : fichier illisible copié en .corrupt puis écrasé', () {
      final ue = store.addUE('UE');
      File(store.filePath).writeAsStringSync('{ pas du json');
      store.addCourse('Cours', ue.id);
      final corrupt = dev.dir.listSync().where((e) => e.path.contains('.corrupt-'));
      expect(corrupt, hasLength(1));
      final again = DataStore(AppPaths.at(dev.dir.path), now: clock.call)..load();
      expect(again.data.courses, hasLength(1));
    });
  });

  group('emplacement des données', () {
    test('dossier personnalisé : copie, pointeur, retour au défaut', () {
      final ue = store.addUE('UE');
      store.addCourse('Cours', ue.id);
      final custom = tempDir('custom');
      store.setDataDir(custom.path);
      expect(store.dataDir, equals(custom.path));
      expect(File('${custom.path}/data.json').existsSync(), isTrue);
      expect(store.data.courses, hasLength(1));
      // l'original n'est pas supprimé
      expect(File('${dev.dir.path}/data.json').existsSync(), isTrue);
      // un redémarrage retrouve le dossier personnalisé
      expect(dev.paths.resolveDataDir(), equals(custom.path));
      expect(dev.paths.missingDataDir, isNull);
      expect(dev.paths.isCustom(custom.path), isTrue);
      store.resetDataDir();
      expect(store.dataDir, equals(dev.dir.path));
      expect(File(dev.paths.locationFile).existsSync(), isFalse);
    });

    test('pointeur vers un dossier disparu : retour au défaut', () {
      final gone = tempDir('gone');
      dev.paths.writeLocation(gone.path);
      gone.deleteSync(recursive: true);
      expect(dev.paths.resolveDataDir(), equals(dev.dir.path));
      // signalé à l'utilisateur, et le pointeur est conservé pour le prochain démarrage
      expect(dev.paths.missingDataDir, equals(gone.path));
      expect(File(dev.paths.locationFile).existsSync(), isTrue);
      // le disque revient : le pointeur resservira et l'alerte disparaît
      Directory(gone.path).createSync(recursive: true);
      expect(dev.paths.resolveDataDir(), equals(gone.path));
      expect(dev.paths.missingDataDir, isNull);
    });
  });

  group('chemins par défaut', () {
    test('Windows : %APPDATA%\\etude-timer', () {
      final p = AppPaths.detect(env: {'APPDATA': r'C:\Users\me\AppData\Roaming'}, executablePath: r'C:\Apps\etude\etude_timer.exe', isWindows: true, isLinux: false);
      expect(p.bootstrapDir, equals(r'C:\Users\me\AppData\Roaming\etude-timer'));
      expect(p.isPortable, isFalse);
    });
    test('Linux : XDG_CONFIG_HOME puis ~/.config', () {
      final a = AppPaths.detect(env: {'XDG_CONFIG_HOME': '/xdg', 'HOME': '/home/me'}, executablePath: '/opt/etude/etude_timer', isWindows: false, isLinux: true);
      expect(a.bootstrapDir, equals('/xdg/etude-timer'));
      final b = AppPaths.detect(env: {'HOME': '/home/me'}, executablePath: '/opt/etude/etude_timer', isWindows: false, isLinux: true);
      expect(b.bootstrapDir, equals('/home/me/.config/etude-timer'));
    });
    test('portable : dossier EtudeTimerData à côté de l\'exécutable', () {
      final root = tempDir('portable');
      Directory('${root.path}/EtudeTimerData').createSync();
      final p = AppPaths.detect(env: {'HOME': '/home/me'}, executablePath: '${root.path}/etude_timer', isWindows: false, isLinux: true);
      expect(p.isPortable, isTrue);
      expect(p.bootstrapDir, equals('${root.path}/EtudeTimerData'));
    });
  });

  group('total par jour', () {
    test('setDayTotal remplace les séances du jour par une seule', () {
      final ue = store.addUE('UE');
      final c = store.addCourse('Cours', ue.id);
      final o = store.addCourse('Autre', ue.id);
      final a = store.addManualTime(courseId: c.id, seconds: 1500, date: '2026-10-01');
      final b = store.addManualTime(courseId: c.id, seconds: 4500, date: '2026-10-01');
      final other = store.addManualTime(courseId: c.id, seconds: 600, date: '2026-10-02');
      final foreign = store.addManualTime(courseId: o.id, seconds: 600, date: '2026-10-01');
      store.setDayTotal(c.id, '2026-10-01', 5400);
      final day = store.data.sessions.where((s) => s.courseId == c.id && s.date == '2026-10-01').toList();
      expect(day, hasLength(1));
      expect(day.single.seconds, equals(5400));
      expect(store.data.tombstones.containsKey(a.id), isTrue);
      expect(store.data.tombstones.containsKey(b.id), isTrue);
      expect(store.data.sessions.any((s) => s.id == other.id), isTrue);
      expect(store.data.sessions.any((s) => s.id == foreign.id), isTrue);
    });

    test('setDayTotal sans changement du total n\'écrit rien', () {
      final ue = store.addUE('UE');
      final c = store.addCourse('Cours', ue.id);
      final a = store.addManualTime(courseId: c.id, seconds: 1500, date: '2026-10-01');
      final b = store.addManualTime(courseId: c.id, seconds: 900, date: '2026-10-01');
      final stamp = store.data.updatedAt;
      var notified = 0;
      store.addListener(() => notified++);
      store.setDayTotal(c.id, '2026-10-01', 2400);
      expect(store.data.sessions.map((s) => s.id), containsAll([a.id, b.id]));
      expect(store.data.tombstones, isEmpty);
      expect(store.data.updatedAt, equals(stamp));
      expect(notified, 0);
      // Jour vide remis à 0 : rien non plus.
      store.setDayTotal(c.id, '2026-10-05', 0);
      expect(store.data.updatedAt, equals(stamp));
      expect(notified, 0);
    });

    test('setDayTotal à 0 supprime le jour sans séance vide', () {
      final ue = store.addUE('UE');
      final c = store.addCourse('Cours', ue.id);
      store.addManualTime(courseId: c.id, seconds: 1500, date: '2026-10-01');
      store.addManualTime(courseId: c.id, seconds: 600, date: '2026-10-02');
      store.setDayTotal(c.id, '2026-10-01', 0);
      expect(store.data.sessions.where((s) => s.date == '2026-10-01'), isEmpty);
      expect(store.data.sessions.where((s) => s.seconds == 0), isEmpty);
      expect(store.data.sessions, hasLength(1));
    });

    test('deleteDay supprime les séances du jour', () {
      final ue = store.addUE('UE');
      final c = store.addCourse('Cours', ue.id);
      store.addManualTime(courseId: c.id, seconds: 1500, date: '2026-10-01');
      store.deleteDay(c.id, '2026-10-01');
      expect(store.data.sessions, isEmpty);
    });
  });
}
