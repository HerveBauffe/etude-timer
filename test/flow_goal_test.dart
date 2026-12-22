import 'package:etude_timer/core/flow.dart';
import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/session.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late FakeClock clock;
  late FlowEngine flow;
  late int reached;

  FlowEngine newFlow() => FlowEngine(
        settings: Settings.new,
        onWorkLogged: (_) {},
        onBreakEnded: (_) {},
        onGoalReached: (_) => reached++,
        now: clock.call,
      );
  SessionPlan plan() => planSession(
      SessionSnapshot(mode: 'flow', courseLabel: 'Analyse', savedAt: clock.t, flow: flow.toJson()), clock.t);
  int ms(DateTime t) => t.millisecondsSinceEpoch;
  DateTime at(int h, int m) => DateTime(2026, 10, 23, h, m);

  setUp(() {
    clock = FakeClock(at(14, 58));
    reached = 0;
    flow = newFlow();
  });

  group('objectif Flow', () {
    test('durée : prévient une seule fois, le temps continue de compter', () {
      flow.setGoal(const FlowGoal.duration(30 * 60));
      flow.start('c1');
      clock.advance(minutes: 29, seconds: 59);
      flow.tick();
      expect(reached, 0);
      expect(flow.goalRemainingSeconds, 1);
      clock.advance(seconds: 1);
      flow.tick();
      flow.tick();
      expect(reached, 1);
      clock.advance(minutes: 5);
      flow.tick();
      expect(reached, 1);
      expect(flow.elapsedSeconds, 35 * 60);
      expect(flow.goalRemainingSeconds, -5 * 60);
    });

    test('une pause repousse une durée, pas une heure de fin', () {
      flow.setGoal(const FlowGoal.duration(30 * 60));
      flow.start('c1');
      clock.advance(minutes: 10);
      flow.togglePause();
      clock.advance(minutes: 40);
      flow.tick();
      expect(reached, 0);
      expect(flow.goalRemainingSeconds, 20 * 60);

      flow = newFlow()..setGoal(FlowGoal.until(clock.t.add(const Duration(minutes: 20))));
      flow.start('c1');
      clock.advance(minutes: 5);
      flow.togglePause();
      clock.advance(minutes: 15);
      flow.tick();
      expect(reached, 1);
      expect(flow.elapsedSeconds, 5 * 60);
    });

    test('un objectif vaut pour une séance', () {
      flow.setGoal(const FlowGoal.duration(1800));
      flow.start('c1');
      clock.advance(minutes: 1);
      flow.stop();
      expect(flow.goal, isNull);
    });

    test('choisi en cours de séance ; déjà dépassé, il n\'alerte pas', () {
      flow.start('c1');
      clock.advance(minutes: 40);
      flow.setGoal(const FlowGoal.duration(30 * 60));
      flow.tick();
      expect(reached, 0);
      flow.setGoal(const FlowGoal.duration(45 * 60));
      clock.advance(minutes: 5);
      flow.tick();
      expect(reached, 1);
    });

    test('heure de fin passée avant de démarrer : oubliée', () {
      flow.setGoal(FlowGoal.until(at(15, 30)));
      clock.t = at(15, 31);
      flow.start('c1');
      expect(flow.goal, isNull);
      flow.tick();
      expect(reached, 0);
    });

    test('prochaine heure : aujourd\'hui, après minuit, ou déjà passée', () {
      expect(FlowGoal.nextTime(at(14, 58), 15, 30), at(15, 30));
      expect(FlowGoal.nextTime(at(23, 40), 0, 30), DateTime(2026, 10, 24, 0, 30));
      expect(FlowGoal.nextTime(at(14, 58), 14, 0), isNull);
      expect(FlowGoal.nextTime(at(14, 58), 14, 58), isNull);
    });

    test('sauvegarde et reprise ; atteint pendant l\'absence : pas de seconde alerte', () {
      for (final make in [
        () => const FlowGoal.duration(30 * 60),
        () => FlowGoal.until(clock.t.add(const Duration(minutes: 30))),
      ]) {
        final goal = make();
        reached = 0;
        flow = newFlow()..setGoal(goal);
        flow.start('c1');
        clock.advance(minutes: 10);
        var revived = newFlow()..restore(flow.toJson());
        expect(revived.goal, goal);
        expect(revived.goalRemainingSeconds, 20 * 60);
        clock.advance(minutes: 25);
        revived = newFlow()..restore(flow.toJson());
        revived.tick();
        expect(reached, 0);
      }
      // Séance enregistrée par une version sans objectif.
      expect((newFlow()..restore(flow.toJson()..remove('goal'))).goal, isNull);
    });
  });

  group('notification et alarme', () {
    test('sans objectif : ni alarme ni barre', () {
      flow.start('c1');
      expect(plan().alarmAtMs, isNull);
      expect(plan().bar, isNull);
      expect(plan().countDown, isFalse);
    });

    test('jusqu\'à 15:30 : compte à rebours, alarme et barre', () {
      flow.setGoal(FlowGoal.until(at(15, 30)));
      flow.start('c1');
      final p = plan();
      expect(p.countDown, isTrue);
      expect(p.chronoMs, ms(at(15, 30)));
      expect(p.alarmAtMs, ms(at(15, 30)));
      expect(p.alarmTitle, 'Objectif atteint');
      expect(p.body, "Jusqu'à 15:30");
      expect((p.bar!.startMs, p.bar!.endMs), (ms(at(14, 58)), ms(at(15, 30))));
      // En pause, l'alarme reste : l'heure ne change pas.
      clock.advance(minutes: 5);
      flow.togglePause();
      expect(plan().alarmAtMs, ms(at(15, 30)));
      expect(plan().paused, isTrue);
    });

    test('durée : l\'alarme recule avec la pause, puis chrono en dépassement', () {
      flow.setGoal(const FlowGoal.duration(30 * 60));
      flow.start('c1');
      expect(plan().alarmAtMs, ms(at(15, 28)));
      clock.advance(minutes: 15);
      flow.togglePause();
      expect(plan().alarmAtMs, isNull);
      expect(plan().bar!.frozen, 0.5);
      clock.advance(minutes: 10);
      flow.togglePause();
      expect(plan().alarmAtMs, ms(at(15, 38)));
      clock.advance(minutes: 20);
      final p = plan();
      expect(p.alarmAtMs, isNull);
      expect(p.countDown, isFalse);
      expect(p.chronoMs, ms(at(15, 38)));
      expect(p.active, isTrue);
    });
  });
}
