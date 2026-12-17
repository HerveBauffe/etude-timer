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
}
