import 'dart:io';

import 'package:flutter/services.dart';

/// Alertes de fin de phase : son + notification du bureau (Linux).
///
/// * Son : Linux → `canberra-gtk-play` ou `paplay` s'ils existent, sinon le bip système ;
///   Windows → bip système (MessageBeep).
/// * Notification du bureau : Linux uniquement, via `notify-send` s'il est installé. Urgence
///   « critical » : la bannière reste à l'écran jusqu'à ce qu'on la ferme, sans ramener la fenêtre
///   devant. Rattachée à l'appli (indice `desktop-entry`) et remplaçant la précédente.
///   Sous Windows, pas de notification système : l'appli passe au premier plan
///   (voir WindowService) et affiche un message dans la fenêtre.
class AlertService {
  AlertService({ProcessRunner? run, bool? linux})
      : _run = run ?? Process.run,
        _linux = linux ?? Platform.isLinux;

  final ProcessRunner _run;
  final bool _linux;
  bool _soundBusy = false;

  /// Id de la dernière notification affichée (sortie de `--print-id`), remplacée par la suivante.
  int? _lastId;

  /// Android : la notification système de fin de phase (son + vibration) est active, inutile de
  /// vibrer en plus depuis l'appli.
  bool Function() nativeAlerts = () => false;

  bool get _mobile => Platform.isAndroid || Platform.isIOS;

  Future<void> playSound() async {
    if (_soundBusy) return;
    _soundBusy = true;
    try {
      if (_mobile) {
        if (nativeAlerts()) return;
        // Android n'a pas de « bip système » utilisable depuis Flutter : on vibre (3 impulsions).
        for (var i = 0; i < 3; i++) {
          await HapticFeedback.vibrate();
          await Future<void>.delayed(const Duration(milliseconds: 350));
        }
        return;
      }
      if (_linux) {
        for (final cmd in const [
          ['canberra-gtk-play', '-i', 'complete'],
          ['paplay', '/usr/share/sounds/freedesktop/stereo/complete.oga'],
        ]) {
          try {
            final r = await _run(cmd.first, cmd.sublist(1)).timeout(const Duration(seconds: 5));
            if (r.exitCode == 0) return;
          } catch (_) {
            // commande absente : on essaie la suivante
          }
        }
      }
      await SystemSound.play(SystemSoundType.alert);
    } finally {
      _soundBusy = false;
    }
  }

  Future<void> notify(String title, String body) async {
    if (!_linux) return; // Windows/mobile : message affiché dans l'appli
    const base = [
      '--app-name=Étude Timer',
      '--hint=string:desktop-entry:be.etudetimer.etude_timer',
      '--urgency=critical',
    ];
    try {
      final r = await _run('notify-send', [
        ...base,
        '--print-id',
        if (_lastId != null) '--replace-id=$_lastId',
        title,
        body,
      ]).timeout(const Duration(seconds: 5));
      if (r.exitCode == 0) {
        _lastId = int.tryParse('${r.stdout}'.trim());
        return;
      }
      // notify-send ancien, sans --print-id/--replace-id : on renvoie sans ces options.
      _lastId = null;
      await _run('notify-send', [...base, title, body]).timeout(const Duration(seconds: 5));
    } catch (_) {
      // notify-send absent : l'alerte reste visible dans la fenêtre
    }
  }
}

/// Lanceur de processus, injectable pour les tests.
typedef ProcessRunner = Future<ProcessResult> Function(String executable, List<String> arguments);
