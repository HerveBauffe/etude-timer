import 'dart:io';

import 'package:flutter/services.dart';

/// Alertes de fin de phase : son + notification du bureau (Linux).
///
/// * Son : Linux → `canberra-gtk-play` ou `paplay` s'ils existent, sinon le bip système ;
///   Windows → bip système (MessageBeep).
/// * Notification du bureau : Linux uniquement, envoyée par le lanceur natif (canal
///   « etude_timer/notify », `g_application_send_notification`) : rangée sous Étude Timer, elle
///   remplace la précédente et reste à l'écran (priorité urgente) sans ramener la fenêtre devant.
///   Sans ce canal (ancien lanceur), repli sur `notify-send` s'il est installé.
///   Sous Windows, pas de notification système : l'appli passe au premier plan
///   (voir WindowService) et affiche un message dans la fenêtre.
class AlertService {
  AlertService({ProcessRunner? run, bool? linux, NativeNotifier? native})
      : _run = run ?? Process.run,
        _linux = linux ?? Platform.isLinux,
        _native = native ?? _nativeNotify;

  final ProcessRunner _run;
  final bool _linux;
  final NativeNotifier _native;
  bool _soundBusy = false;

  static const _channel = MethodChannel('etude_timer/notify');

  static Future<void> _nativeNotify(String title, String body) =>
      _channel.invokeMethod<void>('show', {'title': title, 'body': body});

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
    try {
      await _native(title, body);
      return;
    } catch (_) {
      // canal absent (ancien lanceur) : notify-send
    }
    try {
      // Pas d'indice desktop-entry : GNOME 51 masque la notification quand l'expéditeur
      // (ici notify-send) n'est pas l'appli qu'il désigne.
      await _run('notify-send', ['--app-name=Étude Timer', '--urgency=critical', title, body])
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // notify-send absent : l'alerte reste visible dans la fenêtre
    }
  }
}

/// Lanceur de processus, injectable pour les tests.
typedef ProcessRunner = Future<ProcessResult> Function(String executable, List<String> arguments);

/// Notification envoyée par le lanceur natif ; lève une exception si le canal manque.
typedef NativeNotifier = Future<void> Function(String title, String body);
