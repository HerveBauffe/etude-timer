import 'formatting.dart';
import 'models.dart';
import 'pomodoro.dart' show WorkLog;
import 'util.dart';

enum FlowPhase { idle, working, review, breakTime }

/// Objectif d'une séance Flow, au choix : une durée de travail (les pauses la repoussent) ou une heure
/// de fin (« j'ai jusqu'à 15 h 30 » : les pauses n'y changent rien). Atteint, il prévient une fois ;
/// le chronomètre continue jusqu'à « Arrêter ».
class FlowGoal {
  final int? seconds;
  final DateTime? until;
  const FlowGoal.duration(int this.seconds) : until = null;
  const FlowGoal.until(DateTime this.until) : seconds = null;

  String get label {
    final u = until;
    return u == null ? 'Objectif ${formatMinutesLabel(seconds!)}' : "Jusqu'à ${pad2(u.hour)}:${pad2(u.minute)}";
  }

  /// Prochaine fois qu'il sera [hour]:[minute] (demain si l'heure est passée : séance à cheval sur
  /// minuit), ou null si c'est dans plus de [maxHours] h : l'heure choisie est alors déjà passée.
  static DateTime? nextTime(DateTime now, int hour, int minute, {int maxHours = 12}) {
    var t = DateTime(now.year, now.month, now.day, hour, minute);
    if (!t.isAfter(now)) t = DateTime(now.year, now.month, now.day + 1, hour, minute);
    return t.difference(now) > Duration(hours: maxHours) ? null : t;
  }

  Map<String, dynamic> toJson() => {'seconds': seconds, 'until': until?.toUtc().toIso8601String()};

  static FlowGoal? fromJson(Object? j) {
    if (j is! Map) return null;
    final s = j['seconds'], u = j['until'];
    if (s is num && s > 0) return FlowGoal.duration(s.toInt());
    final t = u is String ? DateTime.tryParse(u)?.toLocal() : null;
    return t == null ? null : FlowGoal.until(t);
  }

  @override
  bool operator ==(Object other) => other is FlowGoal && other.seconds == seconds && other.until == until;

  @override
  int get hashCode => Object.hash(seconds, until);
}

/// Flow Zone : chronomètre libre, avec un objectif facultatif ; à l'arrêt, une pause « méritée » proportionnelle
/// au temps travaillé (pourcentage réglable). La pause n'est jamais enregistrée.
class FlowEngine {
  final DateTime Function() now;
  final Settings Function() settings;
  final void Function(WorkLog log) onWorkLogged;
  final void Function(String? courseId) onBreakEnded;
  final void Function(String? courseId)? onGoalReached;

  FlowPhase phase = FlowPhase.idle;
  String? courseId;

  /// Début de la séance (sert à dater l'enregistrement).
  DateTime? _startedAt;

  /// Début de la séance en cours (lecture seule, pour l'affichage).
  DateTime? get startedAt => _startedAt;

  /// Temps de travail effectif : cumul avant la pause en cours + segment actif depuis `_segmentStart`.
  int _elapsedBeforeMs = 0;
  DateTime? _segmentStart;
  bool paused = false;

  /// Objectif de la séance en cours, ou de la prochaine (au repos, en pause méritée).
  FlowGoal? get goal => _goal;
  FlowGoal? _goal;
  bool _goalNotified = false;

  int reviewSeconds = 0;
  DateTime? _breakEndsAt;
  int breakTotalSeconds = 0;

  FlowEngine({
    required this.settings,
    required this.onWorkLogged,
    required this.onBreakEnded,
    this.onGoalReached,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  bool get isBusy => phase != FlowPhase.idle;

  int get elapsedSeconds {
    if (phase == FlowPhase.working && _startedAt != null) return elapsedMs ~/ 1000;
    return phase == FlowPhase.review ? reviewSeconds : 0;
  }

  /// Temps de travail écoulé en millisecondes (phase de travail uniquement, sinon 0).
  int get elapsedMs {
    if (phase != FlowPhase.working || _startedAt == null) return 0;
    final seg = (paused || _segmentStart == null) ? 0 : now().difference(_segmentStart!).inMilliseconds;
    return _elapsedBeforeMs + seg;
  }

  double get breakRemainingSeconds {
    if (phase != FlowPhase.breakTime || _breakEndsAt == null) return 0;
    final ms = _breakEndsAt!.difference(now()).inMilliseconds;
    return ms <= 0 ? 0 : ms / 1000.0;
  }

  /// Pause méritée pour une durée de travail donnée.
  int earnedBreakSeconds(int workSeconds) {
    final v = (workSeconds * settings().flowBreakPercent / 100).round();
    return v < 1 ? 1 : v;
  }

  /// Choisit ou retire l'objectif. Un objectif déjà dépassé n'alerte pas.
  void setGoal(FlowGoal? g) {
    _goal = g;
    _goalNotified = phase == FlowPhase.working && goalRemainingSeconds <= 0;
  }

  /// Au repos ou en pause méritée : oublie une heure de fin déjà passée.
  void dropExpiredGoal() {
    final u = _goal?.until;
    if (phase != FlowPhase.working && u != null && !u.isAfter(now())) _goal = null;
  }

  /// Temps avant l'objectif, négatif une fois dépassé (0 sans objectif).
  double get goalRemainingSeconds {
    final g = _goal;
    if (g == null) return 0;
    final ms = g.until?.difference(now()).inMilliseconds ?? g.seconds! * 1000 - elapsedMs;
    return ms / 1000.0;
  }

  /// Durée totale visée : la durée choisie, ou du début de la séance à l'heure de fin.
  int get goalTotalSeconds {
    final g = _goal;
    if (g == null) return 0;
    return g.seconds ?? g.until!.difference(_startedAt ?? now()).inSeconds;
  }

  /// Avancement 0..1 vers l'objectif.
  double get goalProgress {
    final total = goalTotalSeconds;
    return total <= 0 ? 1 : (1 - goalRemainingSeconds / total).clamp(0.0, 1.0);
  }

  void start(String course) {
    dropExpiredGoal();
    _goalNotified = false;
    courseId = course;
    phase = FlowPhase.working;
    _startedAt = now();
    _segmentStart = _startedAt;
    _elapsedBeforeMs = 0;
    paused = false;
  }

  /// Pause / reprise du chronomètre (le temps en pause n'est pas compté).
  void togglePause() {
    if (phase != FlowPhase.working || _startedAt == null) return;
    if (paused) {
      _segmentStart = now();
      paused = false;
    } else {
      if (_segmentStart != null) _elapsedBeforeMs += now().difference(_segmentStart!).inMilliseconds;
      _segmentStart = null;
      paused = true;
    }
  }

  /// Arrête le chronomètre → écran de bilan.
  void stop() {
    if (phase != FlowPhase.working || _startedAt == null) return;
    reviewSeconds = elapsedSeconds;
    paused = false;
    _goal = null; // un objectif vaut pour une séance
    phase = FlowPhase.review;
  }

  /// Valide le bilan : enregistre le temps de travail, puis démarre la pause ou revient au repos.
  void confirmReview({required bool withBreak}) {
    if (phase != FlowPhase.review || _startedAt == null || courseId == null) return;
    final start = _startedAt!;
    final secs = reviewSeconds;
    final c = courseId!;
    if (withBreak) {
      breakTotalSeconds = earnedBreakSeconds(secs);
      _breakEndsAt = now().add(Duration(seconds: breakTotalSeconds));
      phase = FlowPhase.breakTime;
    } else {
      phase = FlowPhase.idle;
    }
    if (secs > 0) onWorkLogged(WorkLog(c, 'flow', start, start.add(Duration(seconds: secs)), secs));
  }

  /// Abandonne la pause (« Arrêter la pause »).
  void stopBreak() {
    if (phase == FlowPhase.breakTime) phase = FlowPhase.idle;
  }

  /// À appeler régulièrement : détecte l'objectif atteint et la fin naturelle de la pause.
  void tick() {
    if (phase == FlowPhase.working && _goal != null && !_goalNotified && goalRemainingSeconds <= 0) {
      _goalNotified = true;
      onGoalReached?.call(courseId);
    }
    if (phase == FlowPhase.breakTime && breakRemainingSeconds <= 0) {
      phase = FlowPhase.idle;
      onBreakEnded(courseId);
    }
  }

  /// Fermeture de l'application en plein travail : on enregistre ce qui a été fait.
  /// Retourne true si une séance a été enregistrée.
  bool flushOnClose() {
    if ((phase == FlowPhase.working || phase == FlowPhase.review) && _startedAt != null && courseId != null) {
      final secs = phase == FlowPhase.review ? reviewSeconds : elapsedSeconds;
      final start = _startedAt!;
      phase = FlowPhase.idle;
      if (secs >= 1) {
        onWorkLogged(WorkLog(courseId!, 'flow', start, start.add(Duration(seconds: secs)), secs));
        return true;
      }
    }
    return false;
  }

  // ───────────── Persistance (reprise après arrêt du processus) ─────────────

  Map<String, dynamic> toJson() => {
        'phase': phase.name,
        'courseId': courseId,
        'startedAt': _startedAt?.toUtc().toIso8601String(),
        'elapsedBeforeMs': _elapsedBeforeMs,
        'segmentStart': _segmentStart?.toUtc().toIso8601String(),
        'paused': paused,
        'reviewSeconds': reviewSeconds,
        'breakEndsAt': _breakEndsAt?.toUtc().toIso8601String(),
        'breakTotalSeconds': breakTotalSeconds,
        'goal': _goal?.toJson(),
      };

  void restore(Map<String, dynamic> j) {
    DateTime? d(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
    phase = FlowPhase.values.asNameMap()[j['phase']] ?? FlowPhase.idle;
    courseId = j['courseId'] as String?;
    _startedAt = d(j['startedAt']);
    _elapsedBeforeMs = (j['elapsedBeforeMs'] as num?)?.toInt() ?? 0;
    _segmentStart = d(j['segmentStart']);
    paused = j['paused'] == true;
    reviewSeconds = (j['reviewSeconds'] as num?)?.toInt() ?? 0;
    _breakEndsAt = d(j['breakEndsAt']);
    breakTotalSeconds = (j['breakTotalSeconds'] as num?)?.toInt() ?? 0;
    if (phase == FlowPhase.working && (_startedAt == null || (!paused && _segmentStart == null))) phase = FlowPhase.idle;
    if (phase == FlowPhase.breakTime && _breakEndsAt == null) phase = FlowPhase.idle;
    // Objectif déjà dépassé : l'alarme du système a sonné pendant que l'appli ne tournait pas.
    setGoal(FlowGoal.fromJson(j['goal']));
  }

  /// Plafonne le temps de travail et met en pause (reprise d'une séance très ancienne).
  void capElapsed(int maxSeconds) {
    if (phase != FlowPhase.working || elapsedSeconds <= maxSeconds) return;
    _elapsedBeforeMs = maxSeconds * 1000;
    _segmentStart = null;
    paused = true;
  }
}
