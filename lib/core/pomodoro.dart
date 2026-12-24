import 'dart:math' as math;

import 'models.dart';

/// Bloc de travail terminé, à enregistrer (les pauses ne sont jamais enregistrées).
class WorkLog {
  final String courseId;
  final String mode; // 'pomodoro' | 'flow'
  final DateTime start;
  final DateTime end;
  final int seconds;
  const WorkLog(this.courseId, this.mode, this.start, this.end, this.seconds);
}

/// `idle` = au repos (avant le premier bloc, après une pause terminée ou après « Arrêter »).
enum PomoPhase { idle, work, shortBreak, longBreak }

enum PomoEvent {
  /// La durée prévue du bloc est atteinte : notification, mais le minuteur continue.
  workTargetReached,
  shortBreakEnded,
  longBreakEnded,
}

/// Machine à états du Pomodoro. Aucune dépendance : l'horloge est injectable pour les tests.
///
/// Modèle de temps : `elapsedBeforePause` (secondes cumulées avant la pause en cours) +
/// segment actif depuis `_segmentStart`. Cela permet Pause/Reprendre ET le dépassement
/// (un bloc de travail ne s'arrête jamais tout seul).
class PomodoroEngine {
  final DateTime Function() now;
  final Settings Function() settings;
  final void Function(WorkLog log) onWorkLogged;
  final void Function(PomoEvent event, String? courseId) onEvent;

  PomoPhase phase = PomoPhase.idle;

  /// Numéro du bloc en cours ou du prochain bloc (1..N).
  int blockIndex = 1;
  int totalSeconds = 0;
  bool paused = false;
  String? courseId;

  /// Dernier instant travaillé (fin du bloc, arrêt ou mise en pause d'un bloc) ; null pendant le
  /// travail ou si inconnu. Une pause, même mise en pause, ne le change pas.
  DateTime? restSince;

  double _elapsedBeforePause = 0;
  DateTime? _segmentStart;
  bool _overtimeNotified = false;

  PomodoroEngine({
    required this.settings,
    required this.onWorkLogged,
    required this.onEvent,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  bool get isIdle => phase == PomoPhase.idle;
  bool get isRunning => phase == PomoPhase.work || phase == PomoPhase.shortBreak || phase == PomoPhase.longBreak;
  bool get isWork => phase == PomoPhase.work;
  bool get isBreak => phase == PomoPhase.shortBreak || phase == PomoPhase.longBreak;

  double get elapsedSeconds {
    final seg = (paused || _segmentStart == null) ? 0.0 : now().difference(_segmentStart!).inMilliseconds / 1000.0;
    return _elapsedBeforePause + seg;
  }

  /// Secondes restantes de la phase (négatif = dépassement).
  double get remainingSeconds => totalSeconds - elapsedSeconds;

  bool get isOvertime => phase == PomoPhase.work && remainingSeconds <= 0;

  void _begin(PomoPhase p, int seconds) {
    phase = p;
    totalSeconds = seconds;
    _elapsedBeforePause = 0;
    _segmentStart = now();
    paused = false;
    _overtimeNotified = false;
  }

  /// Sans travailler depuis plus longtemps que ça (la pause longue réglée), le cycle repart au bloc 1.
  /// Jamais moins que la pause courte, sinon la prendre en entier effacerait le cycle.
  int get awayResetSeconds {
    final s = settings();
    return math.max(s.longBreakMin, s.shortBreakMin) * 60;
  }

  /// Absence trop longue, au repos comme avec un bloc ou une pause en pause.
  bool get awayTooLong {
    final since = restSince;
    return since != null && now().difference(since).inSeconds > awayResetSeconds;
  }

  /// Bloc en cours (ou prochain bloc, au repos) en tenant compte de la règle d'absence.
  int get effectiveBlockIndex => awayTooLong ? 1 : blockIndex;

  /// Démarre le prochain bloc ([effectiveBlockIndex]) depuis le repos.
  void startWork(String course) {
    blockIndex = effectiveBlockIndex;
    restSince = null;
    courseId = course;
    _begin(PomoPhase.work, settings().workMin * 60);
  }

  void togglePause() {
    if (!isRunning) return;
    if (paused) {
      if (isWork) {
        // Après une longue absence, le bloc repris devient le bloc 1 (son temps est gardé).
        blockIndex = effectiveBlockIndex;
        restSince = null;
      }
      _segmentStart = now();
      paused = false;
    } else {
      if (isWork) restSince = now();
      _elapsedBeforePause = elapsedSeconds;
      _segmentStart = null;
      paused = true;
    }
  }

  void _logWork() {
    if (phase != PomoPhase.work || courseId == null) return;
    final secs = elapsedSeconds.round();
    if (secs < 1) return;
    final end = now();
    final start = end.subtract(Duration(seconds: secs));
    onWorkLogged(WorkLog(courseId!, 'pomodoro', start, end, secs));
  }

  /// « Passer » : termine la phase en cours et enchaîne directement sur la suivante.
  void skip() {
    if (!isRunning) return;
    final s = settings();
    if (phase == PomoPhase.work) {
      _logWork();
      blockIndex = effectiveBlockIndex;
      restSince ??= now();
      final long = blockIndex >= s.blocksBeforeLongBreak;
      _begin(long ? PomoPhase.longBreak : PomoPhase.shortBreak, (long ? s.longBreakMin : s.shortBreakMin) * 60);
    } else {
      _advanceIndex();
      blockIndex = effectiveBlockIndex;
      restSince = null;
      _begin(PomoPhase.work, s.workMin * 60);
    }
  }

  /// Bloc suivant du cycle : après le dernier bloc (pause longue), on repart au bloc 1.
  void _advanceIndex() {
    if (phase == PomoPhase.longBreak || blockIndex >= settings().blocksBeforeLongBreak) {
      blockIndex = 1;
    } else {
      blockIndex += 1;
    }
  }

  /// Retour au repos ; [at] = fin de la phase, utilisée si le dernier instant travaillé est inconnu.
  void _rest(DateTime at) {
    phase = PomoPhase.idle;
    restSince ??= at;
    paused = false;
    _segmentStart = null;
    _elapsedBeforePause = 0;
  }

  /// « Arrêter » : enregistre le bloc en cours (il compte comme fait : le cycle avance comme si sa
  /// pause avait été prise) ou interrompt la pause, puis retour au repos.
  void stop() {
    if (!isRunning) return;
    _logWork();
    _advanceIndex();
    _rest(now());
  }

  /// À appeler régulièrement (≈ 2×/s). Déclenche les événements de fin de phase.
  void tick() {
    if (paused) return;
    if (phase == PomoPhase.work) {
      if (!_overtimeNotified && remainingSeconds <= 0) {
        _overtimeNotified = true;
        onEvent(PomoEvent.workTargetReached, courseId);
      }
    } else if (isBreak) {
      if (remainingSeconds <= 0) {
        final long = phase == PomoPhase.longBreak;
        // Fin prévue de la pause, même si le tick arrive en retard (appli absente).
        final end = now().subtract(Duration(milliseconds: ((elapsedSeconds - totalSeconds) * 1000).round()));
        _advanceIndex();
        _rest(end);
        onEvent(long ? PomoEvent.longBreakEnded : PomoEvent.shortBreakEnded, courseId);
      }
    }
  }

  // ───────────── Persistance (reprise après arrêt du processus) ─────────────

  Map<String, dynamic> toJson() => {
        'phase': phase.name,
        'blockIndex': blockIndex,
        'totalSeconds': totalSeconds,
        'paused': paused,
        'courseId': courseId,
        'elapsedBeforePause': _elapsedBeforePause,
        'segmentStart': _segmentStart?.toUtc().toIso8601String(),
        'overtimeNotified': _overtimeNotified,
        'restSince': restSince?.toUtc().toIso8601String(),
        // Pour « Reprendre » depuis la notification Android, où les réglages ne sont pas chargés.
        'awayResetSeconds': awayResetSeconds,
      };

  /// Remet le moteur dans l'état sauvegardé. Le temps passé « mort » (appli tuée) compte comme
  /// du temps écoulé, puisque le modèle est basé sur l'horloge : un chrono qui tournait continue.
  void restore(Map<String, dynamic> j) {
    phase = PomoPhase.values.asNameMap()[j['phase']] ?? PomoPhase.idle;
    blockIndex = (j['blockIndex'] as num?)?.toInt() ?? 1;
    if (blockIndex < 1) blockIndex = 1;
    final rest = j['restSince'];
    restSince = rest is String ? DateTime.tryParse(rest)?.toLocal() : null;
    totalSeconds = (j['totalSeconds'] as num?)?.toInt() ?? 0;
    paused = j['paused'] == true;
    courseId = j['courseId'] as String?;
    _elapsedBeforePause = (j['elapsedBeforePause'] as num?)?.toDouble() ?? 0;
    final seg = j['segmentStart'];
    _segmentStart = seg is String ? DateTime.tryParse(seg)?.toLocal() : null;
    _overtimeNotified = j['overtimeNotified'] == true;
    // Phase « en cours » sans repère de temps exploitable : on repart au repos plutôt que de planter.
    if (isRunning && !paused && _segmentStart == null) phase = PomoPhase.idle;
    if (isWork && !paused) restSince = null;
    // Objectif déjà dépassé : l'alerte a (ou aurait) été donnée pendant que l'appli ne tournait pas.
    if (phase == PomoPhase.work && remainingSeconds <= 0) _overtimeNotified = true;
  }

  /// Plafonne le temps écoulé et met en pause (reprise d'une séance très ancienne).
  void capElapsed(double maxSeconds) {
    if (!isRunning || elapsedSeconds <= maxSeconds) return;
    if (isWork) restSince ??= now().subtract(Duration(seconds: (elapsedSeconds - maxSeconds).round()));
    _elapsedBeforePause = maxSeconds;
    _segmentStart = null;
    paused = true;
  }
}
