import 'dart:io';

import 'package:etude_timer/core/data_store.dart';
import 'package:etude_timer/core/device_config.dart';
import 'package:etude_timer/core/paths.dart';
import 'package:etude_timer/core/session.dart';
import 'package:etude_timer/platform/alerts.dart';
import 'package:etude_timer/platform/window_service.dart';
import 'package:etude_timer/ui/controller.dart';

/// Horloge de test contrôlable.
class FakeClock {
  DateTime t;
  FakeClock([DateTime? start]) : t = start ?? DateTime(2026, 10, 23, 10, 0);
  DateTime call() => t;
  void advance({int seconds = 0, int minutes = 0, int hours = 0, int days = 0}) {
    t = t.add(Duration(seconds: seconds, minutes: minutes, hours: hours, days: days));
  }
}

Directory tempDir([String prefix = 'etude']) => Directory.systemTemp.createTempSync('$prefix-');

class Device {
  final Directory dir;
  final AppPaths paths;
  final DataStore store;
  final DeviceConfig config;
  Device._(this.dir, this.paths, this.store, this.config);

  factory Device.create(FakeClock clock) {
    final dir = tempDir('dev');
    final paths = AppPaths.at(dir.path);
    final store = DataStore(paths, now: clock.call)..load();
    final config = DeviceConfig(paths)..load();
    return Device._(dir, paths, store, config);
  }
}

/// Alertes sans effet (pas de son ni de notification pendant les tests).
class _SilentAlerts extends AlertService {
  @override
  Future<void> playSound() async {}

  @override
  Future<void> notify(String title, String body) async {}
}

/// Fenêtre factice : aucune action sur une vraie fenêtre (ni `exit`).
class _NoWindow extends WindowService {
  @override
  Future<void> init() async {}

  @override
  Future<void> bringToFront() async {}

  @override
  Future<void> destroy() async {}
}

/// Contrôleur d'application sur un appareil de test, sans alertes ni fenêtre réelles.
/// À libérer avec `dispose()` en fin de test (le minuteur de rafraîchissement est alors arrêté).
/// Avec [sessionStore], la séance est sauvegardée (sans notification : [NoopSessionBackend]).
AppController buildTestController(Device d,
        {Future<String> Function(String url)? downloadIcs,
        SessionStore? sessionStore,
        String appVersion = '',
        DateTime Function()? engineClock}) =>
    AppController(
      paths: d.paths,
      store: d.store,
      device: d.config,
      alerts: _SilentAlerts(),
      window: _NoWindow(),
      appVersion: appVersion,
      downloadIcs: downloadIcs,
      sessionBackend: sessionStore == null ? null : const NoopSessionBackend(),
      sessionStore: sessionStore,
      engineClock: engineClock,
    );
