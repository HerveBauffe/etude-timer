import 'package:etude_timer/ui/controller.dart';
import 'package:etude_timer/core/flow.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

/// Horloge des moteurs lue sur le temps simulé du test : elle avance exactement comme les
/// minuteurs pendant `pump`, y compris entre deux minuteurs d'un même `pump`.
class _PumpClock extends FakeClock {
  final WidgetTester tester;
  _PumpClock(this.tester);

  @override
  DateTime call() => tester.binding.clock.now();
}

void main() {
  // testWidgets : les minuteurs du contrôleur tournent sur l'horloge simulée de `pump`.
  testWidgets('minuteur : un seul rafraîchissement par seconde, calé sur la seconde affichée', (t) async {
    final clock = _PumpClock(t);
    final d = Device.create(clock);
    final c = buildTestController(d, engineClock: clock.call);
    final ue = d.store.addUE('Mathématiques');
    c.selectCourse(d.store.addCourse('Analyse', ue.id).id);

    Future<void> advance(int ms) => t.pump(Duration(milliseconds: ms));

    c.startPomodoro();
    final v0 = c.tick.value;
    await advance(600);
    expect(c.tick.value, v0, reason: 'rien avant que la seconde affichée change');
    await advance(500);
    expect(c.tick.value, v0 + 1);

    // Pas de 100 ms, décalés par rapport aux secondes : exactement un rafraîchissement par seconde.
    for (var i = 0; i < 100; i++) {
      await advance(100);
    }
    expect(c.tick.value, v0 + 11);

    // En pause, plus aucun rafraîchissement.
    c.togglePomodoroPause();
    final paused = c.tick.value;
    for (var i = 0; i < 30; i++) {
      await advance(100);
    }
    expect(c.tick.value, paused);

    c.dispose();
  });

  testWidgets('Flow Zone : un rafraîchissement par seconde au travail et en pause méritée, rien ensuite', (t) async {
    final clock = _PumpClock(t);
    final d = Device.create(clock);
    final c = buildTestController(d, engineClock: clock.call);
    final ue = d.store.addUE('Mathématiques');
    c.selectCourse(d.store.addCourse('Analyse', ue.id).id);

    Future<void> advance(int ms, {int times = 1}) async {
      for (var i = 0; i < times; i++) {
        await t.pump(Duration(milliseconds: ms));
      }
    }

    c.startFlow();
    var v = c.tick.value;
    await advance(600);
    expect(c.tick.value, v);
    await advance(100, times: 105); // 11,1 s au total
    expect(c.tick.value, v + 11);

    // Flow en pause : le temps affiché est figé, aucun rafraîchissement.
    c.toggleFlowPause();
    v = c.tick.value;
    await advance(100, times: 30);
    expect(c.tick.value, v);
    c.toggleFlowPause();
    await advance(1000, times: 60);

    // Pause méritée : décompte d'une seconde à l'autre.
    c.stopFlow();
    c.confirmFlowReview(withBreak: true);
    final total = c.flow.breakTotalSeconds;
    expect(total, greaterThan(5));
    v = c.tick.value;
    await advance(100, times: 53);
    expect(c.tick.value, v + 5);

    // Fin de la pause : le minuteur s'arrête.
    await advance(1000, times: total);
    v = c.tick.value;
    await advance(100, times: 30);
    expect(c.tick.value, v);

    c.dispose();
  });

  testWidgets('Flow avec objectif : alerte, un rafraîchissement par seconde, rien au repos', (t) async {
    final clock = _PumpClock(t);
    final d = Device.create(clock);
    final c = buildTestController(d, engineClock: clock.call);
    c.selectCourse(d.store.addCourse('Analyse', d.store.addUE('Mathématiques').id).id);
    final messages = <String>[];
    c.messages.listen(messages.add); // fermé par dispose()

    c.setMode(TimerMode.flow);
    c.setFlowGoal(const FlowGoal.duration(20));
    c.startFlow();
    final v0 = c.tick.value;
    for (var i = 0; i < 105; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(c.tick.value, v0 + 10);
    expect(messages, isEmpty);
    for (var i = 0; i < 120; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(messages.where((m) => m.startsWith('Objectif atteint')), hasLength(1));
    expect(c.flow.phase, FlowPhase.working); // le chrono continue

    // Heure de fin choisie au repos : un rafraîchissement par minute, puis oubliée une fois passée.
    c.stopFlow();
    c.confirmFlowReview(withBreak: false);
    final now = clock();
    c.setFlowGoal(FlowGoal.until(now.add(const Duration(minutes: 2, seconds: 30))));
    final idle = c.tick.value;
    await t.pump(const Duration(seconds: 29));
    expect(c.tick.value, idle);
    await t.pump(const Duration(seconds: 2));
    expect(c.tick.value, idle + 1);
    await t.pump(const Duration(seconds: 60));
    await t.pump(const Duration(seconds: 60));
    expect(c.flow.goal, isNull);
    c.dispose();
  });
}
