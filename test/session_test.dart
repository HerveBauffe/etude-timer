import 'dart:io';

import 'package:etude_timer/core/flow.dart';
import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/pomodoro.dart';
import 'package:etude_timer/core/session.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

class _Backend implements SessionBackend {
  final List<SessionPlan> plans = [];
  bool failing = false;
  @override
  Future<void> apply(SessionPlan plan) async {
    if (failing) throw StateError('notification indisponible');
    plans.add(plan);
  }
}

void main() {
  _shutdownTests();
  _panelBarTests();
  _breakControllerTests();
  late FakeClock clock;
  late PomodoroEngine pomo;
  late FlowEngine flow;

  PomodoroEngine newPomo() => PomodoroEngine(settings: Settings.new, onWorkLogged: (_) {}, onEvent: (_, __) {}, now: clock.call);
  FlowEngine newFlow() => FlowEngine(settings: Settings.new, onWorkLogged: (_) {}, onBreakEnded: (_) {}, now: clock.call);

  setUp(() {
    clock = FakeClock();
    pomo = newPomo();
    flow = newFlow();
  });

  group('Flow Zone : pause / reprise', () {
    test('le temps en pause n\'est pas compté', () {
      flow.start('c1');
      clock.advance(minutes: 10);
      flow.togglePause();
      expect(flow.paused, isTrue);
      clock.advance(minutes: 30); // pause
      expect(flow.elapsedSeconds, equals(600));
      flow.togglePause();
      clock.advance(minutes: 5);
      expect(flow.elapsedSeconds, equals(900));
    });

    test('arrêter pendant la pause : le bilan reprend le temps travaillé', () {
      flow.start('c1');
      clock.advance(minutes: 20);
      flow.togglePause();
      clock.advance(minutes: 10);
      flow.stop();
      expect(flow.phase, FlowPhase.review);
      expect(flow.reviewSeconds, equals(1200));
      expect(flow.paused, isFalse);
    });

    test('fermeture en pause : enregistre le temps travaillé', () {
      final logged = <WorkLog>[];
      final f = FlowEngine(settings: Settings.new, onWorkLogged: logged.add, onBreakEnded: (_) {}, now: clock.call);
      f.start('c1');
      clock.advance(minutes: 12);
      f.togglePause();
      clock.advance(hours: 2);
      expect(f.flushOnClose(), isTrue);
      expect(logged.single.seconds, equals(720));
    });
  });

  group('moteurs : reprise après arrêt du processus', () {
    test('Pomodoro en cours : le temps « mort » compte (chrono basé sur l\'horloge)', () {
      pomo.startWork('c1');
      clock.advance(minutes: 10);
      final saved = pomo.toJson();
      clock.advance(minutes: 5); // appli tuée pendant 5 min
      final revived = newPomo()..restore(saved);
      expect(revived.phase, PomoPhase.work);
      expect(revived.courseId, 'c1');
      expect(revived.elapsedSeconds, closeTo(900, 1));
      expect(revived.remainingSeconds, closeTo(600, 1));
    });

    test('Pomodoro en pause : rien ne s\'écoule pendant que l\'appli est morte', () {
      pomo.startWork('c1');
      clock.advance(minutes: 7);
      pomo.togglePause();
      final saved = pomo.toJson();
      clock.advance(hours: 3);
      final revived = newPomo()..restore(saved);
      expect(revived.paused, isTrue);
      expect(revived.elapsedSeconds, closeTo(420, 1));
    });

    test('Pomodoro : objectif déjà dépassé à la reprise → pas de nouvelle alerte', () {
      var events = 0;
      pomo.startWork('c1');
      clock.advance(minutes: 40);
      final saved = pomo.toJson();
      final revived = PomodoroEngine(settings: Settings.new, onWorkLogged: (_) {}, onEvent: (_, __) => events++, now: clock.call)
        ..restore(saved);
      revived.tick();
      expect(events, equals(0));
      expect(revived.isOvertime, isTrue);
    });

    test('Flow en cours et Flow en pause', () {
      flow.start('c1');
      clock.advance(minutes: 10);
      flow.togglePause();
      clock.advance(minutes: 20);
      flow.togglePause();
      clock.advance(minutes: 5);
      final saved = flow.toJson();
      clock.advance(minutes: 5);
      final revived = newFlow()..restore(saved);
      expect(revived.phase, FlowPhase.working);
      expect(revived.elapsedSeconds, equals(20 * 60));
    });

    test('JSON incomplet ou inconnu : retour au repos, sans exception', () {
      expect((newPomo()..restore({'phase': 'nimportequoi'})).phase, PomoPhase.idle);
      expect((newPomo()..restore({'phase': 'work', 'paused': false})).phase, PomoPhase.idle);
      expect((newFlow()..restore({'phase': 'working'})).phase, FlowPhase.idle);
      expect((newFlow()..restore({})).phase, FlowPhase.idle);
    });
  });

  group('plan de notification', () {
    SessionSnapshot snapPomo(String label) =>
        SessionSnapshot(mode: 'pomodoro', courseLabel: label, savedAt: clock.t, pomodoro: pomo.toJson());
    SessionSnapshot snapFlow(String label) => SessionSnapshot(mode: 'flow', courseLabel: label, savedAt: clock.t, flow: flow.toJson());

    test('bloc de travail en cours : compte à rebours natif + alarme à l\'objectif', () {
      pomo.startWork('c1');
      clock.advance(minutes: 5);
      final plan = planSession(snapPomo('UE — Cours'), clock.t);
      final target = clock.t.add(const Duration(minutes: 20)).millisecondsSinceEpoch;
      expect(plan.active, isTrue);
      expect(plan.ticking, isTrue);
      expect(plan.countDown, isTrue);
      expect(plan.chronoMs, closeTo(target, 5));
      expect(plan.alarmAtMs, closeTo(target, 5));
      expect(plan.title, contains('UE — Cours'));
      expect(plan.body, contains('Bloc 1'));
      expect(plan.canToggle, isTrue);
      expect(plan.alarmTitle, 'Bloc terminé');
    });

    test('plan stable : une fraction de seconde plus tard, même plan (pas de ré-application)', () {
      pomo.startWork('c1');
      clock.advance(minutes: 5);
      final a = planSession(snapPomo('X'), clock.t).key;
      final b = planSession(snapPomo('X'), clock.t.add(const Duration(milliseconds: 400))).key;
      expect(a, equals(b));
    });

    test('dépassement : le chrono repart à 0 à l\'objectif, plus d\'alarme', () {
      pomo.startWork('c1');
      clock.advance(minutes: 30);
      final plan = planSession(snapPomo('X'), clock.t);
      final target = clock.t.subtract(const Duration(minutes: 5)).millisecondsSinceEpoch;
      expect(plan.ticking, isTrue);
      expect(plan.countDown, isFalse);
      expect(plan.chronoMs, closeTo(target, 5));
      expect(plan.alarmAtMs, isNull);
      expect(plan.body, contains('Objectif atteint'));
    });

    test('en pause : pas de chrono natif, texte fixe avec le temps restant, bouton « reprendre »', () {
      pomo.startWork('c1');
      clock.advance(minutes: 10);
      pomo.togglePause();
      final plan = planSession(snapPomo('X'), clock.t.add(const Duration(hours: 1)));
      expect(plan.paused, isTrue);
      expect(plan.ticking, isFalse);
      expect(plan.alarmAtMs, isNull);
      expect(plan.body, contains('15:00'));
      expect(plan.canToggle, isTrue);
    });

    test('en pause avec dépassement : le temps au-delà de l\'objectif est indiqué', () {
      pomo.startWork('c1');
      clock.advance(minutes: 28);
      pomo.togglePause();
      expect(planSession(snapPomo('X'), clock.t).body, contains('+03:00'));
    });

    test('pause de repos : compte à rebours + alarme « Pause terminée »', () {
      pomo.startWork('c1');
      clock.advance(minutes: 25);
      pomo.skip();
      final plan = planSession(snapPomo('X'), clock.t);
      expect(plan.title, startsWith('Pause'));
      expect(plan.countDown, isTrue);
      expect(plan.alarmTitle, 'Pause terminée');
      expect(plan.alarmAtMs, closeTo(clock.t.add(const Duration(minutes: 5)).millisecondsSinceEpoch, 5));
    });

    test('attente d\'un démarrage manuel (pause finie) : plus de service', () {
      pomo.startWork('c1');
      clock.advance(minutes: 25);
      pomo.skip();
      clock.advance(minutes: 6);
      pomo.tick();
      expect(pomo.phase, PomoPhase.idle);
      expect(planSession(snapPomo('X'), clock.t), same(SessionPlan.inactive));
    });

    test('au repos après « Arrêter » : instantané idle → plan inactif (ni notification, ni alarme)', () {
      pomo.startWork('c1');
      clock.advance(minutes: 10);
      pomo.stop();
      final plan = planSession(snapPomo('X'), clock.t);
      expect(plan, same(SessionPlan.inactive));
      expect(plan.alarmAtMs, isNull);
    });

    test('Flow : chrono natif croissant, décalé par les pauses', () {
      flow.start('c1');
      clock.advance(minutes: 10);
      var plan = planSession(snapFlow('X'), clock.t);
      expect(plan.ticking, isTrue);
      expect(plan.countDown, isFalse);
      expect(plan.chronoMs, closeTo(clock.t.subtract(const Duration(minutes: 10)).millisecondsSinceEpoch, 5));
      flow.togglePause();
      clock.advance(minutes: 30);
      flow.togglePause();
      clock.advance(minutes: 2);
      plan = planSession(snapFlow('X'), clock.t);
      expect(plan.chronoMs, closeTo(clock.t.subtract(const Duration(minutes: 12)).millisecondsSinceEpoch, 5));
      expect(plan.alarmAtMs, isNull);
    });

    test('Flow : bilan = pas de service ; pause méritée = compte à rebours + alarme, sans bouton pause', () {
      flow.start('c1');
      clock.advance(minutes: 30);
      flow.stop();
      expect(planSession(snapFlow('X'), clock.t).active, isFalse);
      flow.confirmReview(withBreak: true);
      final plan = planSession(snapFlow('X'), clock.t);
      expect(plan.active, isTrue);
      expect(plan.countDown, isTrue);
      expect(plan.alarmAtMs, isNotNull);
      expect(plan.canToggle, isFalse);
    });

    test('le libellé du cours vide ne laisse pas de « · » orphelin', () {
      pomo.startWork('c1');
      expect(planSession(snapPomo(''), clock.t).title, equals('Travail'));
    });
  });

  group('bouton Pause/Reprendre sans l\'appli en mémoire', () {
    test('Pomodoro : pause puis reprise sur la séance sauvegardée', () {
      pomo.startWork('c1');
      clock.advance(minutes: 10);
      var snap = SessionSnapshot(mode: 'pomodoro', courseLabel: 'X', savedAt: clock.t, pomodoro: pomo.toJson());

      snap = toggledSnapshot(snap, clock.t)!; // pause à 10 min
      clock.advance(hours: 1);
      snap = toggledSnapshot(snap, clock.t)!; // reprise
      clock.advance(minutes: 5);

      final revived = newPomo()..restore(snap.pomodoro);
      expect(revived.paused, isFalse);
      expect(revived.elapsedSeconds, closeTo(900, 1));
    });

    test('Flow : pause, et rien à basculer pendant la pause méritée', () {
      flow.start('c1');
      clock.advance(minutes: 10);
      var snap = SessionSnapshot(mode: 'flow', courseLabel: 'X', savedAt: clock.t, flow: flow.toJson());
      snap = toggledSnapshot(snap, clock.t)!;
      expect(newFlow().let((f) => f..restore(snap.flow)).paused, isTrue);

      final g = newFlow()..start('c1');
      clock.advance(minutes: 1);
      g.stop();
      g.confirmReview(withBreak: true);
      final breakSnap = SessionSnapshot(mode: 'flow', courseLabel: 'X', savedAt: clock.t, flow: g.toJson());
      expect(toggledSnapshot(breakSnap, clock.t), isNull);
    });
  });

  group('fichier de séance', () {
    late Directory dir;
    late SessionStore store;
    setUp(() {
      dir = tempDir('session');
      store = SessionStore('${dir.path}/session.json');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('aller-retour, effacement, fichier corrompu ignoré', () {
      expect(store.load(), isNull);
      pomo.startWork('c1');
      store.save(SessionSnapshot(mode: 'pomodoro', courseLabel: 'UE — Cours', savedAt: clock.t, pomodoro: pomo.toJson()));
      final back = store.load()!;
      expect(back.mode, 'pomodoro');
      expect(back.courseLabel, 'UE — Cours');
      expect(back.pomodoro['phase'], 'work');
      store.clear();
      expect(store.load(), isNull);
      File('${dir.path}/session.json').writeAsStringSync('{pas du json');
      expect(store.load(), isNull);
      File('${dir.path}/session.json').writeAsStringSync('{"mode":"autre"}');
      expect(store.load(), isNull);
    });
  });

  group('coordination', () {
    late Directory dir;
    late SessionStore store;
    late _Backend backend;
    late SessionCoordinator coord;
    setUp(() {
      dir = tempDir('coord');
      store = SessionStore('${dir.path}/session.json');
      backend = _Backend();
      coord = SessionCoordinator(
        pomodoro: pomo,
        flow: flow,
        store: store,
        backend: backend,
        courseLabel: (id) => id == null ? '' : 'Cours $id',
        now: clock.call,
      );
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('sync : enregistre la séance, applique le plan, ne répète pas un plan identique', () async {
      await coord.sync(); // repos : un « inactif » initial
      expect(backend.plans.single.active, isFalse);
      pomo.startWork('c1');
      await coord.sync();
      expect(store.load()!.courseLabel, 'Cours c1');
      expect(backend.plans.last.active, isTrue);
      final n = backend.plans.length;
      await coord.sync(); // rien n'a changé
      expect(backend.plans.length, equals(n));
      pomo.togglePause();
      await coord.sync();
      expect(backend.plans.last.paused, isTrue);
      await coord.sync(force: true);
      expect(backend.plans.length, equals(n + 2));
    });

    test('« Arrêter » : service arrêté, mais l\'état au repos reste sauvegardé (règle d\'absence)', () async {
      pomo.startWork('c1');
      clock.advance(minutes: 3);
      await coord.sync();
      pomo.stop();
      await coord.sync();
      final snap = store.load()!;
      expect(snap.pomodoro['phase'], 'idle');
      expect(snap.pomodoro['restSince'], isNotNull);
      expect(backend.plans.last.active, isFalse);
      // redémarrage 10 min plus tard : le cycle continue, sans message « séance restaurée »
      clock.advance(minutes: 10);
      final p2 = newPomo();
      final c2 = SessionCoordinator(pomodoro: p2, flow: newFlow(), store: store, backend: backend, courseLabel: (_) => '', now: clock.call);
      expect(c2.restore(), same(RestoreResult.none));
      expect(store.load(), isNotNull); // pas effacé
      expect(p2.phase, PomoPhase.idle);
      expect(p2.blockIndex, 2);
      p2.startWork('c1');
      expect(p2.blockIndex, 2);
    });

    test('Reprendre depuis la notification : la limite réglée est respectée sans les réglages', () {
      for (final (limit, expected) in [(15, 1), (60, 2)]) {
        final p = PomodoroEngine(
            settings: () => Settings()..longBreakMin = limit, onWorkLogged: (_) {}, onEvent: (_, __) {}, now: clock.call);
        p.startWork('c1');
        p.skip();
        p.skip(); // bloc 2
        p.togglePause();
        clock.advance(minutes: 40);
        final snap = SessionSnapshot(mode: 'pomodoro', courseLabel: '', savedAt: clock.t, pomodoro: p.toJson());
        final resumed = toggledSnapshot(snap, clock.t)!;
        expect(resumed.pomodoro['paused'], isFalse);
        expect(resumed.pomodoro['blockIndex'], expected);
      }
    });

    testWidgets('bloc en pause : un rafraîchissement est prévu à la limite d\'absence', (t) async {
      final d = Device.create(FakeClock());
      final c = buildTestController(d);
      final ue = d.store.addUE('UE');
      c.selectCourse(d.store.addCourse('A', ue.id).id);
      c.startPomodoro();
      c.togglePomodoroPause();
      expect(c.restRefreshDelay!.inSeconds, inInclusiveRange(15 * 60, 15 * 60 + 1));
      c.togglePomodoroPause();
      expect(c.restRefreshDelay, isNull);
      c.dispose();
    });

    test('fermeture : séance effacée, mais l\'état au repos du Pomodoro est gardé', () async {
      pomo.startWork('c1');
      clock.advance(minutes: 10);
      await coord.sync();
      coord.saveOnClose(); // bloc encore en cours : jamais repris au démarrage
      expect(store.load(), isNull);
      pomo.stop();
      coord.saveOnClose();
      expect(store.load()!.pomodoro['phase'], 'idle');
      expect(coord.restore().restored, isFalse);
    });

    test('fermeture : le système reçoit un plan inactif (la barre GNOME disparaît tout de suite)', () async {
      pomo.startWork('c1');
      clock.advance(minutes: 10);
      await coord.sync();
      expect(backend.plans.last.bar, isNotNull);
      coord.saveOnClose();
      expect(backend.plans.last.active, isFalse);
      expect(backend.plans.last.bar, isNull);
    });

    test('Flow après un repos Pomodoro : la séance Flow est sauvegardée et notifiée', () async {
      pomo.startWork('c1');
      clock.advance(minutes: 10);
      pomo.stop(); // état au repos (restSince)
      await coord.sync();
      flow.start('c2');
      clock.advance(minutes: 5);
      await coord.sync();
      expect(store.load()!.mode, 'flow');
      expect(backend.plans.last.active, isTrue);
      // fin du Flow : retour à l'état au repos du Pomodoro, sans service
      flow.stop();
      flow.confirmReview(withBreak: false);
      await coord.sync();
      expect(flow.isBusy, isFalse);
      expect(store.load()!.mode, 'pomodoro');
      expect(backend.plans.last.active, isFalse);
    });

    test('restore : instantané v2.4 « breakEnded » → au repos, index gardé', () {
      store.save(SessionSnapshot(
          mode: 'pomodoro',
          courseLabel: '',
          savedAt: clock.t,
          pomodoro: {'phase': 'breakEnded', 'blockIndex': 2, 'totalSeconds': 300, 'paused': false, 'courseId': 'c1'}));
      expect(coord.restore().restored, isFalse);
      expect(pomo.phase, PomoPhase.idle);
      expect(pomo.blockIndex, 2);
      expect(planSession(store.load()!, clock.t), same(SessionPlan.inactive));
      pomo.startWork('c1');
      expect(pomo.blockIndex, 2);
    });

    test('une erreur de la notification ne remonte pas à l\'appli', () async {
      backend.failing = true;
      pomo.startWork('c1');
      await coord.sync(); // ne doit pas lever
      expect(store.load(), isNotNull); // la séance reste sauvegardée
    });

    test('restore : retrouve la séance et continue le temps écoulé', () async {
      pomo.startWork('c1');
      clock.advance(minutes: 10);
      await coord.sync();
      // « l'appli est tuée » : nouveaux moteurs, même fichier, 5 minutes plus tard
      clock.advance(minutes: 5);
      final p2 = newPomo();
      final f2 = newFlow();
      final c2 = SessionCoordinator(pomodoro: p2, flow: f2, store: store, backend: backend, courseLabel: (_) => '', now: clock.call);
      final r = c2.restore();
      expect(r.restored, isTrue);
      expect(r.mode, 'pomodoro');
      expect(r.stale, isFalse);
      expect(p2.courseId, 'c1');
      expect(p2.elapsedSeconds, closeTo(900, 1));
    });

    test('restore : séance Pomodoro très ancienne → plafonnée à l\'objectif et mise en pause', () async {
      pomo.startWork('c1');
      await coord.sync();
      clock.advance(hours: 9);
      final p2 = newPomo();
      final c2 = SessionCoordinator(pomodoro: p2, flow: newFlow(), store: store, backend: backend, courseLabel: (_) => '', now: clock.call);
      final r = c2.restore();
      expect(r.stale, isTrue);
      expect(p2.paused, isTrue);
      expect(p2.elapsedSeconds, closeTo(25 * 60, 1));
    });

    test('restore : chrono Flow oublié → plafonné et mis en pause', () async {
      flow.start('c1');
      await coord.sync();
      clock.advance(hours: 20);
      final f2 = newFlow();
      final c2 = SessionCoordinator(pomodoro: newPomo(), flow: f2, store: store, backend: backend, courseLabel: (_) => '', now: clock.call);
      final r = c2.restore();
      expect(r.mode, 'flow');
      expect(r.stale, isTrue);
      expect(f2.paused, isTrue);
      expect(f2.elapsedSeconds, equals(SessionCoordinator.flowCapSeconds));
    });

    test('bureau (NoopSessionBackend) : la séance Flow survit à un arrêt brutal du processus', () async {
      final noop = SessionCoordinator(
        pomodoro: pomo,
        flow: flow,
        store: store,
        backend: const NoopSessionBackend(),
        courseLabel: (_) => '',
        now: clock.call,
      );
      flow.start('c1');
      clock.advance(minutes: 20);
      await noop.sync();
      // processus tué : nouveaux moteurs, même fichier, 10 minutes plus tard
      clock.advance(minutes: 10);
      final f2 = newFlow();
      final c2 = SessionCoordinator(
        pomodoro: newPomo(),
        flow: f2,
        store: store,
        backend: const NoopSessionBackend(),
        courseLabel: (_) => '',
        now: clock.call,
      );
      final r = c2.restore();
      expect(r.mode, 'flow');
      expect(r.stale, isFalse);
      expect(f2.courseId, 'c1');
      expect(f2.elapsedSeconds, closeTo(30 * 60, 1));
      // fermeture propre (séance enregistrée puis fichier effacé) : rien à reprendre ensuite
      store.clear();
      expect(c2.restore().restored, isFalse);
    });

    test('restore : fichier au repos ou absent → rien', () {
      expect(coord.restore().restored, isFalse);
      store.save(SessionSnapshot(mode: 'pomodoro', courseLabel: '', savedAt: clock.t, pomodoro: {'phase': 'idle'}));
      expect(coord.restore().restored, isFalse);
      expect(pomo.phase, PomoPhase.idle);
    });
  });
}

void _shutdownTests() {
  group('fermeture de l\'appli (contrôleur)', () {
    testWidgets('fermer pendant une pause : index et restSince gardés dans session.json', (t) async {
      final d = Device.create(FakeClock());
      final sessionStore = SessionStore('${d.dir.path}/session.json');
      final c = buildTestController(d, sessionStore: sessionStore);
      final ue = d.store.addUE('UE');
      c.selectCourse(d.store.addCourse('A', ue.id).id);
      c.startPomodoro();
      c.skipPomodoroPhase(); // → pause courte, prochain bloc = 2
      expect(c.pomodoro.isBreak, isTrue);
      await c.shutdown();
      final snap = sessionStore.load()!;
      expect(snap.pomodoro['phase'], 'idle');
      expect(snap.pomodoro['blockIndex'], 2);
      expect(snap.pomodoro['restSince'], isNotNull);
      expect(File(c.closeLog.path).readAsStringSync(), contains('état au repos du Pomodoro gardé'));
      c.dispose();
    });
  });
}

void _breakControllerTests() {
  group('pause Pomodoro (contrôleur)', () {
    testWidgets('changer de cours pendant une pause : moteur, session.json et reprise suivent', (t) async {
      final d = Device.create(FakeClock());
      final sessionStore = SessionStore('${d.dir.path}/session.json');
      final c = buildTestController(d, sessionStore: sessionStore);
      final ue = d.store.addUE('UE');
      final a = d.store.addCourse('A', ue.id);
      final b = d.store.addCourse('B', ue.id);
      c.selectCourse(a.id);
      c.startPomodoro();
      c.skipPomodoroPhase(); // → pause courte
      expect(c.pomodoro.isBreak, isTrue);
      c.selectCourse(b.id);
      expect(c.pomodoro.courseId, b.id);
      final snap = sessionStore.load()!;
      expect(snap.pomodoro['courseId'], b.id);
      expect(snap.courseLabel, contains('B'));
      c.dispose();
      // Appli tuée pendant la pause : la reprise garde le nouveau cours.
      final c2 = buildTestController(d, sessionStore: sessionStore);
      c2.restoreSession();
      expect(c2.pomodoro.isBreak, isTrue);
      expect(c2.selectedCourseId, b.id);
      c2.dispose();
    });

    testWidgets('au repos, un rafraîchissement est prévu à restSince + pause longue', (t) async {
      final d = Device.create(FakeClock());
      final c = buildTestController(d);
      final ue = d.store.addUE('UE');
      c.selectCourse(d.store.addCourse('A', ue.id).id);
      expect(c.restRefreshDelay, isNull);
      c.startPomodoro();
      expect(c.restRefreshDelay, isNull); // bloc en cours
      c.stopPomodoro(); // repos, restSince = maintenant
      final delay = c.restRefreshDelay!;
      expect(delay.inSeconds, inInclusiveRange(c.pomodoro.awayResetSeconds, c.pomodoro.awayResetSeconds + 1));
      expect(c.pomodoro.effectiveBlockIndex, 2);
      c.pomodoro.restSince = DateTime.now().subtract(const Duration(minutes: 31));
      expect(c.restRefreshDelay, isNull); // déjà passé : rien à prévoir
      c.dispose();
    });
  });
}

extension _Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}

void _panelBarTests() {
  group('barre de la barre du haut (GNOME)', () {
    late FakeClock clock;
    late PomodoroEngine pomo;
    late FlowEngine flow;
    setUp(() {
      clock = FakeClock();
      pomo = PomodoroEngine(settings: Settings.new, onWorkLogged: (_) {}, onEvent: (_, __) {}, now: clock.call);
      flow = FlowEngine(settings: Settings.new, onWorkLogged: (_) {}, onBreakEnded: (_) {}, now: clock.call);
    });
    SessionSnapshot snapPomo() => SessionSnapshot(mode: 'pomodoro', courseLabel: 'X', savedAt: clock.t, pomodoro: pomo.toJson());
    SessionSnapshot snapFlow() => SessionSnapshot(mode: 'flow', courseLabel: 'X', savedAt: clock.t, flow: flow.toJson());
    int nowMs() => clock.t.millisecondsSinceEpoch;

    test('bloc de travail : barre « work » du début à l\'objectif', () {
      pomo.startWork('c1');
      clock.advance(minutes: 5);
      final bar = planSession(snapPomo(), clock.t).bar!;
      expect(bar.kind, 'work');
      expect(bar.endMs, closeTo(nowMs() + 20 * 60000, 5));
      expect(bar.endMs! - bar.startMs!, closeTo(25 * 60000, 5));
      expect(bar.frozen, isNull);
    });

    test('au-delà de l\'objectif : mêmes bornes (l\'extension la montre pleine)', () {
      pomo.startWork('c1');
      clock.advance(minutes: 30);
      final bar = planSession(snapPomo(), clock.t).bar!;
      expect(bar.kind, 'work');
      expect(bar.endMs!, lessThan(nowMs()));
    });

    test('en pause : barre figée à la fraction écoulée', () {
      pomo.startWork('c1');
      clock.advance(minutes: 10);
      pomo.togglePause();
      final bar = planSession(snapPomo(), clock.t).bar!;
      expect(bar.kind, 'work');
      expect(bar.frozen, closeTo(0.4, 0.001));
      expect(bar.startMs, isNull);
      expect(bar.endMs, isNull);
    });

    test('pause courte : barre « break »', () {
      pomo.startWork('c1');
      pomo.skip();
      clock.advance(minutes: 1);
      final bar = planSession(snapPomo(), clock.t).bar!;
      expect(bar.kind, 'break');
      expect(bar.endMs! - bar.startMs!, closeTo(pomo.totalSeconds * 1000, 5));
    });

    test('Flow au travail : pas de barre', () {
      flow.start('c1');
      clock.advance(minutes: 10);
      final plan = planSession(snapFlow(), clock.t);
      expect(plan.active, isTrue);
      expect(plan.bar, isNull);
      flow.togglePause();
      expect(planSession(snapFlow(), clock.t).bar, isNull);
    });

    test('pause méritée du Flow : barre « break »', () {
      flow.start('c1');
      clock.advance(minutes: 50);
      flow.stop();
      flow.confirmReview(withBreak: true);
      clock.advance(minutes: 1);
      final bar = planSession(snapFlow(), clock.t).bar!;
      expect(bar.kind, 'break');
      expect(bar.endMs! - bar.startMs!, closeTo(flow.breakTotalSeconds * 1000, 5));
    });

    test('inactif : pas de barre', () {
      expect(SessionPlan.inactive.bar, isNull);
    });

    test('la barre fait partie de la clé', () {
      const a = SessionPlan(active: true, bar: PanelBar(kind: 'work', startMs: 1, endMs: 2));
      const b = SessionPlan(active: true, bar: PanelBar(kind: 'work', frozen: 0.5));
      expect(a.key, isNot(b.key));
    });
  });
}
