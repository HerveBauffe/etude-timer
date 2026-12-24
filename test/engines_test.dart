import 'package:etude_timer/core/flow.dart';
import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/pomodoro.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late FakeClock clock;
  late Settings settings;
  late List<WorkLog> logs;
  late List<PomoEvent> events;
  late PomodoroEngine pomo;

  setUp(() {
    clock = FakeClock();
    settings = Settings(); // 25 / 5 / 15, 4 blocs
    logs = [];
    events = [];
    pomo = PomodoroEngine(
      settings: () => settings,
      now: clock.call,
      onWorkLogged: logs.add,
      onEvent: (e, c) => events.add(e),
    );
  });

  group('Pomodoro', () {
    test('démarre un bloc de 25 min et décompte', () {
      pomo.startWork('c1');
      expect(pomo.phase, PomoPhase.work);
      expect(pomo.remainingSeconds, closeTo(1500, 0.01));
      clock.advance(minutes: 10);
      expect(pomo.remainingSeconds, closeTo(900, 0.01));
      expect(pomo.isOvertime, isFalse);
    });

    test('à 25 min : notifie UNE fois, mais continue (dépassement)', () {
      pomo.startWork('c1');
      clock.advance(minutes: 25, seconds: 1);
      pomo.tick();
      pomo.tick();
      expect(events, equals([PomoEvent.workTargetReached]));
      expect(pomo.phase, PomoPhase.work);
      expect(pomo.isOvertime, isTrue);
      clock.advance(minutes: 5);
      pomo.tick();
      expect(pomo.elapsedSeconds, closeTo(30 * 60 + 1, 0.01));
      expect(logs, isEmpty); // rien d'enregistré tant qu'on n'a pas terminé
    });

    test('pause / reprise : le temps en pause ne compte pas', () {
      pomo.startWork('c1');
      clock.advance(minutes: 10);
      pomo.togglePause();
      expect(pomo.paused, isTrue);
      clock.advance(minutes: 30);
      pomo.tick();
      expect(pomo.elapsedSeconds, closeTo(600, 0.01));
      pomo.togglePause();
      clock.advance(minutes: 5);
      expect(pomo.elapsedSeconds, closeTo(900, 0.01));
    });

    test('pas de notification de dépassement pendant la pause', () {
      pomo.startWork('c1');
      clock.advance(minutes: 24);
      pomo.togglePause();
      clock.advance(minutes: 60);
      pomo.tick();
      expect(events, isEmpty);
    });

    test('« Passer » depuis le travail : enregistre le bloc puis lance la pause courte', () {
      pomo.startWork('c1');
      clock.advance(minutes: 12);
      pomo.skip();
      expect(logs, hasLength(1));
      expect(logs.first.courseId, equals('c1'));
      expect(logs.first.seconds, equals(720));
      expect(logs.first.mode, equals('pomodoro'));
      expect(pomo.phase, PomoPhase.shortBreak);
      expect(pomo.totalSeconds, equals(300));
    });

    test('« Passer » depuis une pause : bloc suivant tout de suite, la pause n\'est jamais enregistrée', () {
      pomo.startWork('c1');
      clock.advance(minutes: 25);
      pomo.skip();
      clock.advance(minutes: 2);
      pomo.skip();
      expect(logs, hasLength(1));
      expect(pomo.phase, PomoPhase.work);
      expect(pomo.blockIndex, equals(2));
    });

    test('pause longue après N blocs, puis le compteur repart à 1', () {
      settings.blocksBeforeLongBreak = 2;
      pomo.startWork('c1');
      clock.advance(minutes: 25);
      pomo.skip(); // pause courte
      pomo.skip(); // bloc 2
      expect(pomo.blockIndex, equals(2));
      clock.advance(minutes: 25);
      pomo.skip(); // → pause longue
      expect(pomo.phase, PomoPhase.longBreak);
      expect(pomo.totalSeconds, equals(900));
      pomo.skip();
      expect(pomo.phase, PomoPhase.work);
      expect(pomo.blockIndex, equals(1));
    });

    test('fin naturelle d\'une pause courte : au repos, rien d\'enregistré, le cycle continue', () {
      pomo.startWork('c1');
      clock.advance(minutes: 25);
      pomo.skip();
      logs.clear();
      clock.advance(minutes: 5, seconds: 1);
      pomo.tick();
      expect(pomo.phase, PomoPhase.idle);
      expect(pomo.blockIndex, equals(2));
      expect(events, equals([PomoEvent.shortBreakEnded]));
      expect(logs, isEmpty);
      pomo.startWork('c1');
      expect(pomo.phase, PomoPhase.work);
      expect(pomo.blockIndex, equals(2));
    });

    test('cycle complet 25/5 ×3 puis 25/15 : après la pause longue, au repos et bloc 1', () {
      pomo.startWork('c1');
      for (var b = 1; b <= 4; b++) {
        expect(pomo.blockIndex, equals(b));
        clock.advance(minutes: 25);
        pomo.skip();
        expect(pomo.phase, b < 4 ? PomoPhase.shortBreak : PomoPhase.longBreak);
        clock.advance(minutes: b < 4 ? 5 : 15);
        pomo.tick();
        expect(pomo.phase, PomoPhase.idle);
        if (b < 4) pomo.startWork('c1');
      }
      expect(pomo.blockIndex, equals(1));
      expect(events.last, PomoEvent.longBreakEnded);
      expect(logs, hasLength(4));
      pomo.startWork('c1');
      expect(pomo.blockIndex, equals(1));
    });

    test('absence comptée depuis la fin du travail : 15 min pile → bloc 2, au-delà → bloc 1', () {
      pomo.startWork('c1');
      clock.advance(minutes: 25);
      final workEnd = clock.t;
      pomo.skip();
      clock.advance(minutes: 5);
      pomo.tick();
      expect(pomo.phase, PomoPhase.idle);
      expect(pomo.restSince, equals(workEnd));
      clock.advance(minutes: 10);
      expect(pomo.effectiveBlockIndex, equals(2));
      clock.advance(seconds: 1);
      expect(pomo.effectiveBlockIndex, equals(1));
      pomo.startWork('c1');
      expect(pomo.blockIndex, equals(1));
    });

    test('la limite suit la durée de la pause longue', () {
      settings.longBreakMin = 30;
      pomo.startWork('c1');
      pomo.stop();
      clock.advance(minutes: 29);
      expect(pomo.effectiveBlockIndex, equals(2));
      clock.advance(minutes: 2);
      expect(pomo.effectiveBlockIndex, equals(1));
    });

    test('bloc 2 en pause 3 h : il redevient le bloc 1 et garde son temps', () {
      pomo.startWork('c1');
      pomo.skip();
      pomo.skip(); // bloc 2
      clock.advance(minutes: 10);
      pomo.togglePause();
      clock.advance(minutes: 14);
      expect(pomo.effectiveBlockIndex, equals(2));
      clock.advance(hours: 3);
      expect(pomo.effectiveBlockIndex, equals(1));
      pomo.togglePause();
      expect(pomo.blockIndex, equals(1));
      expect(pomo.elapsedSeconds, closeTo(600, 1));
      clock.advance(minutes: 15);
      pomo.skip();
      pomo.skip();
      expect(pomo.blockIndex, equals(2));
    });

    test('bloc mis en pause moins de 15 min : le cycle continue', () {
      pomo.startWork('c1');
      pomo.skip();
      pomo.skip(); // bloc 2
      for (var i = 0; i < 3; i++) {
        pomo.togglePause();
        clock.advance(minutes: 10);
        pomo.togglePause();
      }
      expect(pomo.blockIndex, equals(2));
    });

    test('bloc en pause 3 h puis arrêté : le prochain est le bloc 1', () {
      pomo.startWork('c1');
      clock.advance(minutes: 10);
      pomo.togglePause();
      clock.advance(hours: 3);
      pomo.stop();
      pomo.startWork('c1');
      expect(pomo.blockIndex, equals(1));
    });

    test('pause courte mise en pause 3 h, puis passée ou arrêtée : bloc 1', () {
      for (final end in [pomo.skip, pomo.stop]) {
        pomo.startWork('c1');
        clock.advance(minutes: 25);
        pomo.skip();
        pomo.togglePause();
        clock.advance(hours: 3);
        end();
        expect(pomo.effectiveBlockIndex, equals(1));
        if (pomo.isIdle) pomo.startWork('c1');
        expect(pomo.isWork, isTrue);
        expect(pomo.blockIndex, equals(1));
        pomo.stop();
        clock.advance(hours: 1);
      }
    });

    test('pause finie sans tick (appli absente 2 h) : bloc 1 au démarrage', () {
      pomo.startWork('c1');
      clock.advance(minutes: 25);
      pomo.skip();
      clock.advance(hours: 2);
      pomo.tick();
      expect(pomo.phase, PomoPhase.idle);
      pomo.startWork('c1');
      expect(pomo.blockIndex, equals(1));
    });

    test('Arrêter pendant le bloc 2 : enregistre le bloc, au repos, le prochain est le bloc 3', () {
      pomo.startWork('c1');
      clock.advance(minutes: 25);
      pomo.skip();
      pomo.skip(); // bloc 2
      logs.clear();
      clock.advance(minutes: 7);
      pomo.stop();
      expect(logs, hasLength(1));
      expect(logs.single.seconds, equals(420));
      expect(pomo.phase, PomoPhase.idle);
      expect(pomo.restSince, equals(clock.t));
      clock.advance(minutes: 10);
      pomo.startWork('c1');
      expect(pomo.blockIndex, equals(3));
    });

    test('Arrêter pendant le bloc 4 : le prochain est le bloc 1', () {
      pomo.startWork('c1');
      for (var b = 1; b < 4; b++) {
        clock.advance(minutes: 25);
        pomo.skip();
        pomo.skip();
      }
      expect(pomo.blockIndex, equals(4));
      clock.advance(minutes: 10);
      pomo.stop();
      expect(pomo.blockIndex, equals(1));
      pomo.startWork('c1');
      expect(pomo.blockIndex, equals(1));
    });

    test('Arrêter pendant une pause : au repos, rien d\'enregistré, index avancé', () {
      pomo.startWork('c1');
      clock.advance(minutes: 25);
      final workEnd = clock.t;
      pomo.skip();
      logs.clear();
      clock.advance(minutes: 2);
      pomo.stop();
      expect(logs, isEmpty);
      expect(pomo.phase, PomoPhase.idle);
      expect(pomo.blockIndex, equals(2));
      expect(pomo.restSince, equals(workEnd));
    });

    test('Arrêter un bloc de moins d\'une seconde : rien d\'enregistré', () {
      pomo.startWork('c1');
      pomo.stop();
      expect(logs, isEmpty);
      expect(pomo.phase, PomoPhase.idle);
    });

    test('Arrêter en dépassement : enregistre tout le temps (pas plafonné à 25 min)', () {
      pomo.startWork('c1');
      clock.advance(minutes: 40);
      pomo.stop();
      expect(logs.single.seconds, equals(2400));
    });

    test('restSince survit à la sauvegarde / reprise', () {
      pomo.startWork('c1');
      clock.advance(minutes: 3);
      pomo.stop();
      final j = pomo.toJson();
      final other = PomodoroEngine(settings: () => settings, now: clock.call, onWorkLogged: (_) {}, onEvent: (_, __) {})..restore(j);
      expect(other.phase, PomoPhase.idle);
      expect(other.blockIndex, equals(2));
      expect(other.restSince, equals(clock.t));
    });

    test('respecte une durée de bloc personnalisée', () {
      settings.workMin = 50;
      pomo.startWork('c1');
      expect(pomo.totalSeconds, equals(3000));
    });
  });

  group('Flow Zone', () {
    late FlowEngine flow;
    late List<WorkLog> flowLogs;
    late List<String?> breakEnds;

    setUp(() {
      flowLogs = [];
      breakEnds = [];
      flow = FlowEngine(
        settings: () => settings,
        now: clock.call,
        onWorkLogged: flowLogs.add,
        onBreakEnded: breakEnds.add,
      );
    });

    test('chronomètre puis bilan avec pause méritée = 20 % du temps travaillé', () {
      flow.start('c1');
      clock.advance(minutes: 50);
      flow.stop();
      expect(flow.phase, FlowPhase.review);
      expect(flow.reviewSeconds, equals(3000));
      expect(flow.earnedBreakSeconds(3000), equals(600));
    });

    test('enregistrer avec pause : séance enregistrée, puis pause décomptée', () {
      flow.start('c1');
      clock.advance(minutes: 50);
      flow.stop();
      flow.confirmReview(withBreak: true);
      expect(flowLogs.single.seconds, equals(3000));
      expect(flowLogs.single.mode, equals('flow'));
      expect(flow.phase, FlowPhase.breakTime);
      expect(flow.breakRemainingSeconds, closeTo(600, 0.01));
      clock.advance(minutes: 10, seconds: 1);
      flow.tick();
      expect(flow.phase, FlowPhase.idle);
      expect(breakEnds, equals(['c1']));
      expect(flowLogs, hasLength(1)); // la pause n'est jamais enregistrée
    });

    test('enregistrer sans pause : retour au repos', () {
      flow.start('c1');
      clock.advance(minutes: 10);
      flow.stop();
      flow.confirmReview(withBreak: false);
      expect(flow.phase, FlowPhase.idle);
      expect(flowLogs, hasLength(1));
    });

    test('pourcentage réglable, pause d\'au moins 1 s', () {
      settings.flowBreakPercent = 50;
      expect(flow.earnedBreakSeconds(600), equals(300));
      expect(flow.earnedBreakSeconds(0), equals(1));
    });

    test('« Arrêter la pause » revient au repos', () {
      flow.start('c1');
      clock.advance(minutes: 10);
      flow.stop();
      flow.confirmReview(withBreak: true);
      flow.stopBreak();
      expect(flow.phase, FlowPhase.idle);
      expect(breakEnds, isEmpty);
    });

    test('fermeture de l\'appli en plein travail : le temps est enregistré', () {
      flow.start('c1');
      clock.advance(minutes: 20);
      expect(flow.flushOnClose(), isTrue);
      expect(flowLogs.single.seconds, equals(1200));
      expect(flow.phase, FlowPhase.idle);
    });
  });
}
