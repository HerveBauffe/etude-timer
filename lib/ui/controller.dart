import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show FocusNode;

import '../core/catalog.dart';
import '../core/close_log.dart';
import '../core/data_store.dart';
import '../core/day_study.dart';
import '../core/device_config.dart';
import '../core/exam_import.dart';
import '../core/flow.dart';
import '../core/models.dart';
import '../core/paths.dart';
import '../core/pomodoro.dart';
import '../core/quadri.dart';
import '../core/session.dart';
import '../core/single_instance.dart';
import '../core/sync.dart';
import '../core/timetable.dart';
import '../core/timetable_source.dart' as source;
import '../core/util.dart' show isoUtc;
import '../core/webdav_client.dart';
import '../platform/alerts.dart';
import '../platform/window_service.dart';

enum TimerMode { pomodoro, flow }

/// Lecture de l'horaire hors de l'isolate de l'interface. Fonction de premier niveau : la fermeture
/// envoyée à l'isolate ne capture que ces trois valeurs (une fermeture créée dans une méthode du
/// contrôleur emporterait aussi son contexte, qui n'est pas transférable).
Future<Timetable> _parseInIsolate(String text, DateTime now, String fetchedAt) =>
    Isolate.run(() => parseTimetable(text, now: now, fetchedAt: fetchedAt));

enum AppView { timer, courses, planning, stats, settings }

/// Chef d'orchestre : relie données, minuteurs, synchronisation, alertes et fenêtre.
/// L'interface n'écoute que ce contrôleur (ChangeNotifier) et le `tick` (≈ 2×/s).
class AppController extends ChangeNotifier {
  final AppPaths paths;
  final DataStore store;
  final DeviceConfig device;
  final AlertService alerts;
  final WindowService window;

  /// Version de l'appli (`version` de pubspec.yaml, lue dans le build) ; vide si inconnue.
  final String appVersion;

  /// Autorisations de la notification du chrono (Android) ; null ailleurs.
  final SessionPermissions? sessionPermissions;

  /// Séance sauvegardée dans session.json (Android : + notification et alarme).
  SessionCoordinator? _session;
  bool _restoring = false;
  String? _restoreMessage;
  String? _lastWriteError; // erreur d'écriture déjà signalée (une fois par épisode)

  /// Journal de fermeture (diagnostic d'un éventuel plantage en quittant).
  late final CloseLog closeLog = CloseLog(paths.join(paths.bootstrapDir, 'close.log'))..reset();
  SingleInstance? _instance;

  late final PomodoroEngine pomodoro;
  late final FlowEngine flow;
  late final SyncService sync;

  /// Incrémenté à chaque tick : seuls les widgets du minuteur l'écoutent.
  final ValueNotifier<int> tick = ValueNotifier<int>(0);

  final StreamController<String> _messages = StreamController<String>.broadcast();
  Stream<String> get messages => _messages.stream;

  Timer? _ticker;

  /// Rafraîchissement unique de l'écran de repos Pomodoro (règle d'absence).
  Timer? _restTimer;
  Timer? _syncTimer;
  bool _disposed = false;

  // État de l'interface
  AppView view = AppView.timer;
  TimerMode mode = TimerMode.pomodoro;
  String? selectedCourseId;
  String? statsCourseId; // null = tous les cours

  /// Filtre Q1 / Q2 / Q1+Q2 : restreint les cours affichés partout (liste, cours, planning, stats).
  late QuadriFilter quadri = QuadriFilter.parse(device.quadriFilter);

  /// Champ de recherche du sélecteur de cours (panneau du bureau) ; Ctrl+K lui donne le focus.
  final FocusNode courseSearchFocus = FocusNode(debugLabel: 'recherche de cours');

  // Horaire ECAM (cache local ; voir core/timetable.dart)
  Timetable? timetable;
  String? timetableError;
  bool timetableRefreshing = false;
  bool _timetableAgain = false; // lien changé pendant un téléchargement : recommencer ensuite
  Timer? _timetableTimer;
  final Future<String> Function(String url) _downloadIcs;

  // État de la synchronisation
  bool syncing = false;
  String? syncMessage;
  bool syncFailed = false;

  AppController({
    required this.paths,
    required this.store,
    required this.device,
    required this.alerts,
    required this.window,
    this.appVersion = '',
    SessionBackend? sessionBackend,
    SessionStore? sessionStore,
    this.sessionPermissions,
    String? sessionInitError,
    Future<String> Function(String url)? downloadIcs,
    // Horloge des moteurs (tests) ; par défaut l'heure réelle.
    DateTime Function()? engineClock,
  }) : _downloadIcs = downloadIcs ?? source.downloadIcs {
    _restoreMessage = sessionInitError == null
        ? null
        : 'Notification du chrono indisponible : $sessionInitError (relance le build avec scripts/build_android).';
    pomodoro = PomodoroEngine(
      now: engineClock,
      settings: () => store.data.settings,
      onWorkLogged: _logWork,
      onEvent: _onPomodoroEvent,
    );
    flow = FlowEngine(
      now: engineClock,
      settings: () => store.data.settings,
      onWorkLogged: _logWork,
      onBreakEnded: _onFlowBreakEnded,
      onGoalReached: _onFlowGoalReached,
    );
    sync = SyncService(store, device, () => WebDavClient(device.webdav));
    if (sessionBackend != null && sessionStore != null) {
      _session = SessionCoordinator(
        pomodoro: pomodoro,
        flow: flow,
        store: sessionStore,
        backend: sessionBackend,
        courseLabel: courseLabel,
      )..onError = (e) => showMessage('Notification du chrono impossible : $e');
    }
    store.addListener(_onStoreChanged);
    window.onCloseRequested = shutdown;
    window.log = closeLog.add;
  }

  // ───────────── Démarrage / arrêt ─────────────

  void attachInstance(SingleInstance? i) => _instance = i;

  /// À appeler une fois l'UI affichée : première synchro + synchro périodique.
  void start() {
    final msg = _restoreMessage;
    _restoreMessage = null;
    if (msg != null) Future<void>.delayed(const Duration(milliseconds: 800), () => showMessage(msg));
    // Échec d'écriture survenu au chargement (avant la création du contrôleur).
    final err = store.writeError;
    if (err != null && _lastWriteError == null) {
      Future<void>.delayed(const Duration(milliseconds: 800), () => showMessage(err));
    }
    _lastWriteError = err;
    // Dossier de données personnalisé absent (disque non branché) : on travaille sur le
    // dossier par défaut, mais l'utilisateur doit le savoir.
    final missing = paths.missingDataDir;
    if (missing != null) {
      Future<void>.delayed(
        const Duration(milliseconds: 800),
        () => showMessage(
          'Dossier de données introuvable : $missing. Les données du dossier par défaut sont '
          'utilisées ; rebranche le disque puis redémarre l\'appli.',
        ),
      );
    }
    _restartSyncTimer();
    // Horaire ECAM : le cache s'affiche tout de suite ; le téléchargement suit la première synchro,
    // pour que l'import voie les suppressions faites sur les autres machines.
    timetable = source.loadTimetableCache(paths);
    unawaited(() async {
      if (device.webdav.isUsable) await syncNow(silent: true);
      await refreshTimetable();
    }());
    _timetableTimer = Timer.periodic(const Duration(hours: 6), (_) => unawaited(refreshTimetable()));
  }

  // ───────────── Horaire ECAM ─────────────

  /// Codes de l'horaire sans décision (ni lien ni « ignorer ») : badge de « Lier les cours ».
  int get undecidedCodes {
    final t = timetable;
    if (t == null) return 0;
    final decided = {for (final l in store.data.timetableLinks) if (!store.data.tombstones.containsKey(l.id)) l.id};
    return t.codes.where((c) => !decided.contains(c)).length;
  }

  /// Télécharge l'horaire, le lit hors de l'interface (isolate), l'enregistre et importe les examens.
  /// En cas d'échec, l'horaire précédent est conservé et aucun examen n'est touché.
  Future<void> refreshTimetable() async {
    if (device.ecamIcsUrl.trim().isEmpty) return;
    if (timetableRefreshing) {
      _timetableAgain = true; // lien changé pendant un téléchargement : on recommencera
      return;
    }
    timetableRefreshing = true;
    _notifySafe();
    try {
      do {
        _timetableAgain = false;
        final url = device.ecamIcsUrl.trim();
        if (url.isEmpty) break;
        await _refreshTimetableOnce(url);
      } while (_timetableAgain && !_disposed);
    } finally {
      timetableRefreshing = false;
      _notifySafe();
    }
  }

  Future<void> _refreshTimetableOnce(String url) async {
    bool current() => !_disposed && device.ecamIcsUrl.trim() == url;
    try {
      final text = await _downloadIcs(url);
      final now = store.now();
      final fetchedAt = isoUtc(now);
      final t = await _parseInIsolate(text, now, fetchedAt);
      if (!current()) return; // lien changé entre-temps : résultat ignoré
      if (t.events.isEmpty && (timetable?.events.isNotEmpty ?? false)) {
        throw const TimetableException("Le calendrier reçu est vide ; l'ancien est conservé.");
      }
      source.saveTimetableCache(paths, t);
      timetable = t;
      timetableError = null;
      store.applyExamImport(planExamImport(store.data, t, now: now, fresh: true));
    } on TimetableException catch (e) {
      if (current()) timetableError = e.message;
    } catch (_) {
      if (current()) timetableError = "Impossible de mettre à jour l'horaire.";
    }
  }

  /// Enregistre le lien ECAM de cette machine (device.json) puis actualise.
  void setEcamUrl(String url) {
    device.ecamIcsUrl = url.trim();
    device.save();
    timetableError = null;
    if (device.ecamIcsUrl.isEmpty) {
      _notifySafe();
      return;
    }
    unawaited(refreshTimetable());
  }

  /// Lie un code ECAM à un cours (ou l'ignore), puis met les examens à jour depuis le cache.
  void linkCode(String code, {String? courseId, bool ignored = false}) {
    store.setTimetableLink(code, courseId: courseId, ignored: ignored);
    final t = timetable;
    if (t != null) store.applyExamImport(planExamImport(store.data, t, now: store.now(), fresh: false));
  }

  bool _shuttingDown = false;

  /// Reprend la séance qui tournait quand l'appli a été fermée / tuée (le temps écoulé est
  /// recalculé d'après l'horloge). À appeler avant d'afficher l'interface.
  void restoreSession() {
    final c = _session;
    if (c == null) return;
    _restoring = true; // pas d'alerte (son, message) pour ce qui s'est passé pendant l'absence
    try {
      final r = c.restore();
      if (!r.restored) {
        _syncSession(force: true); // aucune séance : retire une éventuelle notification restée affichée
        return;
      }
      if (r.mode == 'flow') {
        mode = TimerMode.flow;
        selectedCourseId = flow.courseId;
      } else {
        mode = TimerMode.pomodoro;
        selectedCourseId = pomodoro.courseId;
      }
      pomodoro.tick(); // rattrape une pause terminée pendant l'absence
      flow.tick();
      if (r.stale) {
        _restoreMessage = 'Séance restaurée : elle semblait oubliée, le temps a été plafonné et mis en pause.';
      }
    } finally {
      _restoring = false;
    }
    _refreshTicker();
  }

  void _syncSession({bool force = false}) {
    final c = _session;
    if (c == null || _shuttingDown) return;
    unawaited(c.sync(force: force));
  }

  /// Bouton Pause / Reprendre (notification Android) : agit sur la séance en cours.
  void toggleSessionPause() {
    if (_shuttingDown) return;
    if (pomodoro.isRunning) {
      togglePomodoroPause();
    } else if (flow.phase == FlowPhase.working) {
      toggleFlowPause();
    }
  }

  /// Fermeture : enregistre le travail en cours, synchronise une dernière fois (10 s max) et libère
  /// le verrou. Idempotente. La fenêtre est détruite ensuite par [WindowService].
  Future<void> shutdown() async {
    if (_shuttingDown) return;
    _shuttingDown = true;
    closeLog.add('arrêt : début (pomodoro=${pomodoro.phase.name}, flow=${flow.phase.name})');
    try {
      // Bloc ou pause : « Arrêter » (le bloc est enregistré ; l'index et la fin de phase sont gardés).
      if (pomodoro.isRunning) pomodoro.stop();
      flow.flushOnClose();
      closeLog.add('arrêt : séance en cours enregistrée');
    } catch (e) {
      closeLog.add('arrêt : erreur à l\'enregistrement $e'); // on continue : la fermeture ne doit jamais rester bloquée
    }
    try {
      // Le travail vient d'être enregistré : la séance sauvegardée ne doit pas être reprise (et
      // comptée une 2e fois) au prochain démarrage ; seul l'état au repos du Pomodoro est gardé.
      // _syncSession est inactif pendant l'arrêt.
      final keptRest = _session?.saveOnClose() ?? false;
      closeLog.add(keptRest
          ? 'arrêt : aucune séance à reprendre, état au repos du Pomodoro gardé'
          : 'arrêt : séance sauvegardée effacée');
    } catch (e) {
      closeLog.add('arrêt : erreur à l\'effacement de la séance sauvegardée $e');
    }
    _ticker?.cancel();
    _ticker = null;
    _syncTimer?.cancel();
    _syncTimer = null;
    if (device.webdav.isUsable) {
      try {
        // Une synchro déjà en cours ne contient pas la séance qu'on vient d'enregistrer : on
        // l'attend (5 s max) pour relancer une vraie synchro juste après. Si elle tourne encore,
        // sync() lève une SyncException : la synchro finale est signalée comme abandonnée.
        final deadline = DateTime.now().add(const Duration(seconds: 5));
        while (sync.isRunning && DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        closeLog.add('arrêt : synchro finale…');
        await sync.sync().timeout(const Duration(seconds: 5));
        closeLog.add('arrêt : synchro finale terminée');
      } catch (e) {
        closeLog.add('arrêt : synchro finale abandonnée ($e)'); // hors ligne ou trop lent : données déjà enregistrées
      }
    }
    try {
      await _instance?.release();
      closeLog.add('arrêt : verrou mono-instance libéré');
    } catch (e) {
      closeLog.add('arrêt : erreur libération du verrou $e');
    }
    _instance = null;
  }

  /// L'appli revient au premier plan (mobile : écran rallumé, retour d'une autre appli).
  /// Les minuteurs sont basés sur l'horloge : on les remet à l'heure d'un coup, puis on synchronise
  /// si la dernière synchro est ancienne.
  void onResumed() {
    if (_shuttingDown) return;
    pomodoro.tick();
    flow.tick();
    tick.value++;
    _refreshTicker();
    _notifySafe();
    if (device.webdav.isUsable && !syncing) {
      final last = DateTime.tryParse(device.lastSyncedAt ?? '');
      final every = device.webdav.autoSyncMinutes;
      final stale = last == null || DateTime.now().difference(last).inMinutes >= (every > 0 ? every : 15);
      if (stale) unawaited(syncNow(silent: true));
    }
  }

  /// L'appli passe en arrière-plan (mobile) : les données sont déjà enregistrées à chaque
  /// modification ; on tente seulement d'envoyer ce qui est nouveau.
  void onBackgrounded() {
    if (_shuttingDown || !device.webdav.isUsable || syncing) return;
    unawaited(syncNow(silent: true));
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _restTimer?.cancel();
    _syncTimer?.cancel();
    _timetableTimer?.cancel();
    store.removeListener(_onStoreChanged);
    _messages.close();
    tick.dispose();
    newMarkerRequest.dispose();
    courseSearchFocus.dispose();
    super.dispose();
  }

  void _notifySafe() {
    if (!_disposed) notifyListeners();
  }

  void _onStoreChanged() {
    _scheduleRestRefresh(); // la durée de la pause longue a pu changer
    final err = store.writeError;
    if (err != null && _lastWriteError == null) showMessage(err);
    _lastWriteError = err;
    _dropHiddenSelections();
    _notifySafe();
  }

  /// Cours de l'ensemble affiché par le filtre de quadrimestre (non modifiable, mis en cache avec
  /// [dayIndex]).
  Set<String> get visibleIds => dayIndex.visible;

  /// Index par jour des cours visibles (temps étudié, séances, planning), refait seulement quand
  /// les données ou le filtre de quadrimestre changent : un affichage sans changement ne recalcule rien.
  DayIndex get dayIndex {
    final data = store.data;
    final cached = _dayIndex;
    if (cached != null &&
        identical(_dayIndexData, data) &&
        _dayIndexRevision == store.revision &&
        _dayIndexQuadri == quadri) {
      return cached;
    }
    _dayIndexData = data;
    _dayIndexRevision = store.revision;
    _dayIndexQuadri = quadri;
    return _dayIndex = DayIndex.build(data, visible: visibleCourseIds(data, quadri));
  }

  DayIndex? _dayIndex;
  AppData? _dayIndexData;
  int _dayIndexRevision = -1;
  QuadriFilter? _dayIndexQuadri;

  bool isCourseVisible(String? id) => id != null && visibleIds.contains(id);

  /// Désélectionne un cours supprimé ou masqué par le filtre (sauf pendant une session en cours).
  void _dropHiddenSelections() {
    final vis = visibleIds;
    if (selectedCourseId != null && !busy && !vis.contains(selectedCourseId)) selectedCourseId = null;
    if (statsCourseId != null && !vis.contains(statsCourseId)) statsCourseId = null;
  }

  void setQuadri(QuadriFilter f) {
    if (f == quadri) return;
    quadri = f;
    device.quadriFilter = f.name;
    device.save();
    _dropHiddenSelections();
    _notifySafe();
  }

  // ───────────── Navigation / sélection ─────────────

  void setView(AppView v) {
    view = v;
    _notifySafe();
  }

  void selectCourse(String? id) {
    if (busy) return; // pas de changement de cours pendant un bloc de travail
    selectedCourseId = id;
    view = AppView.timer;
    if (pomodoro.isBreak && id != null && pomodoro.courseId != id) {
      // Pendant une pause : fin de pause, notification et reprise après un arrêt suivent le cours choisi.
      pomodoro.courseId = id;
      _syncSession();
    }
    _notifySafe();
  }

  /// Ouvre le minuteur depuis une révision du planning : sélectionne son cours,
  /// sauf si un bloc de travail tourne (le cours ne change pas, seule la vue change).
  void openRevision(PlanItem p) {
    if (busy) {
      setView(AppView.timer);
    } else {
      selectCourse(p.courseId);
    }
  }

  void setMode(TimerMode m) {
    if (timerActive) return; // pas de Flow pendant une pause Pomodoro (deux minuteurs à la fois)
    mode = m;
    _notifySafe();
  }

  void setStatsCourse(String? id) {
    statsCourseId = id;
    _notifySafe();
  }

  /// Un bloc de travail Pomodoro ou une séance Flow est en cours : on ne change ni de cours ni de
  /// mode. Pendant une pause Pomodoro et au repos, le cours peut changer (le prochain bloc l'utilise).
  bool get busy => pomodoro.isWork || flow.isBusy;

  /// Un minuteur tourne (bloc, pause Pomodoro ou séance Flow) : règle du bouton Retour Android,
  /// changement de dossier de données.
  bool get timerActive => pomodoro.isRunning || flow.isBusy;

  /// Cours affiché : celui du bloc / de la séance en cours, sinon celui sélectionné.
  String? get activeCourseId {
    if (pomodoro.isWork && mode == TimerMode.pomodoro) return pomodoro.courseId;
    if (flow.isBusy && mode == TimerMode.flow) return flow.courseId;
    return selectedCourseId;
  }

  String courseLabel(String? courseId) {
    final c = store.courseById(courseId);
    if (c == null) return '';
    final ue = store.ueById(c.ueId);
    return ue == null ? c.name : '${ue.name} — ${c.name}';
  }

  // ───────────── Minuteur ─────────────

  /// Délai avant que la règle d'absence change l'écran de repos (« Démarrer le bloc N/4 », points du
  /// cycle), ou null s'il n'y a rien à prévoir. Aucun ticker ne tourne au repos.
  @visibleForTesting
  Duration? get restRefreshDelay {
    final a = _awayRefreshDelay, b = _goalRefreshDelay;
    return a == null || (b != null && b < a) ? b : a;
  }

  /// Au repos avec une heure de fin choisie : le temps qui reste, affiché en minutes, change.
  Duration? get _goalRefreshDelay {
    final u = flow.goal?.until;
    if (u == null || flow.phase == FlowPhase.working) return null;
    final ms = u.difference(flow.now()).inMilliseconds;
    return Duration(milliseconds: (ms <= 0 ? 0 : (ms - 1) % 60000 + 1) + 20);
  }

  Duration? get _awayRefreshDelay {
    final since = pomodoro.restSince;
    if (since == null) return null;
    final d = since.add(Duration(seconds: pomodoro.awayResetSeconds + 1)).difference(pomodoro.now());
    return d.isNegative ? null : d;
  }

  /// Programme (ou annule) le rafraîchissement unique de l'écran de repos.
  void _scheduleRestRefresh() {
    _restTimer?.cancel();
    _restTimer = null;
    final d = restRefreshDelay;
    if (d == null || _disposed) return;
    _restTimer = Timer(d, () {
      _restTimer = null;
      flow.dropExpiredGoal();
      _scheduleRestRefresh();
      tick.value++;
      _notifySafe();
    });
  }

  /// Un moteur avance : l'affichage change chaque seconde.
  bool get _needsTicker =>
      (pomodoro.isRunning && !pomodoro.paused) ||
      // Même en pause, une heure de fin continue d'approcher.
      (flow.phase == FlowPhase.working && (!flow.paused || flow.goal?.until != null)) ||
      flow.phase == FlowPhase.breakTime;

  /// Délai jusqu'au prochain changement de la seconde affichée. Le minuteur se recale ainsi sur
  /// les secondes du moteur : un seul rafraîchissement par seconde, jamais en retard d'une seconde.
  Duration _nextTickDelay() {
    var ms = 1000;
    int untilNext(double secs) {
      final frac = ((secs - secs.floorToDouble()) * 1000).round();
      return frac <= 0 || frac >= 1000 ? 1000 : 1000 - frac;
    }

    if (pomodoro.isRunning && !pomodoro.paused) ms = math.min(ms, untilNext(pomodoro.elapsedSeconds));
    final goal = flow.phase == FlowPhase.working && flow.goal != null;
    if (flow.phase == FlowPhase.working && !goal) ms = math.min(ms, untilNext(flow.elapsedMs / 1000));
    if (goal || flow.phase == FlowPhase.breakTime) {
      // Le décompte affiché (arrondi supérieur) change quand le reste franchit un entier.
      final r = goal ? flow.goalRemainingSeconds : flow.breakRemainingSeconds;
      final frac = ((r - r.floorToDouble()) * 1000).round();
      ms = math.min(ms, frac <= 0 ? 1000 : frac);
    }
    // Petite marge pour tomber juste après le changement, pas juste avant.
    return Duration(milliseconds: ms.clamp(20, 1000) + 15);
  }

  void _scheduleTick() {
    _ticker?.cancel();
    _ticker = null;
    if (_disposed || !_needsTicker) return;
    _ticker = Timer(_nextTickDelay(), _onTick);
  }

  void _onTick() {
    _ticker = null;
    pomodoro.tick();
    flow.tick();
    tick.value++;
    if (_needsTicker) {
      _scheduleTick();
    } else {
      _notifySafe();
    }
  }

  void _refreshTicker() {
    _scheduleTick();
    _scheduleRestRefresh();
    tick.value++;
    _syncSession();
  }

  void startPomodoro() {
    final c = selectedCourseId;
    if (c == null) return;
    pomodoro.startWork(c);
    _refreshTicker();
    _notifySafe();
  }

  void togglePomodoroPause() {
    pomodoro.togglePause();
    _refreshTicker();
    _notifySafe();
  }

  void skipPomodoroPhase() {
    // Pendant une pause, le cours a pu changer : le bloc suivant utilise le cours choisi.
    final c = selectedCourseId;
    if (pomodoro.isBreak && c != null) pomodoro.courseId = c;
    pomodoro.skip();
    _refreshTicker();
    _notifySafe();
  }

  /// « Arrêter » : enregistre le bloc en cours (ou interrompt la pause) et revient au repos.
  void stopPomodoro() {
    pomodoro.stop();
    _refreshTicker();
    _notifySafe();
  }

  void startFlow() {
    final c = selectedCourseId;
    if (c == null) return;
    flow.start(c);
    _refreshTicker();
    _notifySafe();
  }

  /// Objectif de la séance Flow en cours ou de la prochaine ; null = sans objectif.
  void setFlowGoal(FlowGoal? goal) {
    flow.setGoal(goal);
    _refreshTicker();
    _notifySafe();
  }

  /// « Jusqu'à une heure » : prévient si l'heure choisie est déjà passée.
  void setFlowGoalUntil(int hour, int minute) {
    final t = FlowGoal.nextTime(flow.now(), hour, minute);
    if (t == null) {
      showMessage('Cette heure est déjà passée.');
      return;
    }
    setFlowGoal(FlowGoal.until(t));
  }

  void toggleFlowPause() {
    flow.togglePause();
    _refreshTicker();
    _notifySafe();
  }

  void stopFlow() {
    flow.stop();
    _refreshTicker();
    _notifySafe();
  }

  void confirmFlowReview({required bool withBreak}) {
    flow.confirmReview(withBreak: withBreak);
    _refreshTicker();
    _notifySafe();
  }

  void stopFlowBreak() {
    flow.stopBreak();
    _refreshTicker();
    _notifySafe();
  }

  void _logWork(WorkLog l) {
    store.addSession(courseId: l.courseId, mode: l.mode, start: l.start, end: l.end, seconds: l.seconds);
  }

  void _onPomodoroEvent(PomoEvent e, String? courseId) {
    final label = courseLabel(courseId);
    final w = store.data.settings.workMin;
    switch (e) {
      case PomoEvent.workTargetReached:
        _alert('$w min atteintes', label.isEmpty ? 'Continue ou passe à la pause quand tu veux.' : '$label — continue ou passe à la pause quand tu veux.');
      case PomoEvent.shortBreakEnded:
        _alert('Pause terminée', label);
      case PomoEvent.longBreakEnded:
        _alert('Pause longue terminée', label);
    }
    _refreshTicker();
    _notifySafe();
  }

  void _onFlowGoalReached(String? courseId) {
    final label = courseLabel(courseId);
    const body = 'tu peux arrêter ; le chrono continue en attendant.';
    _alert('Objectif atteint', label.isEmpty ? 'T${body.substring(1)}' : '$label — $body');
    _refreshTicker();
    _notifySafe();
  }

  void _onFlowBreakEnded(String? courseId) {
    _alert('Pause terminée', courseLabel(courseId));
    _refreshTicker();
    _notifySafe();
  }

  void _alert(String title, String body) {
    if (_restoring) return;
    unawaited(alerts.playSound());
    unawaited(alerts.notify(title, body));
    // Sous Linux, la notification (« critical », elle reste à l'écran) suffit : GNOME refuse le focus
    // à une fenêtre en arrière-plan et publierait une seconde notification « est prêt ».
    if (!Platform.isLinux) unawaited(window.bringToFront());
    if (!_messages.isClosed) _messages.add(body.isEmpty ? title : '$title — $body');
  }

  // ───────────── Données : raccourcis ─────────────

  void addNote(String courseId, String text) {
    if (noteLine(text).isEmpty) return;
    store.addNote(courseId, text);
  }

  /// Incrémenté par ⋯ → « Repère » : le panneau des repères affiché ouvre alors un champ vide.
  final ValueNotifier<int> newMarkerRequest = ValueNotifier<int>(0);

  /// Demande au panneau des repères d'ouvrir un nouveau repère en saisie.
  void requestNewMarker() => newMarkerRequest.value++;

  void showMessage(String text) {
    if (!_messages.isClosed) _messages.add(text);
  }

  // ───────────── Réglages & synchronisation ─────────────

  void updateWebdav(WebdavConfig cfg) {
    device.webdav = cfg;
    device.save();
    _restartSyncTimer();
    _notifySafe();
  }

  void _restartSyncTimer() {
    _syncTimer?.cancel();
    _syncTimer = null;
    final w = device.webdav;
    if (w.isUsable && w.autoSyncMinutes > 0) {
      _syncTimer = Timer.periodic(Duration(minutes: w.autoSyncMinutes), (_) => unawaited(syncNow(silent: true)));
    }
  }

  /// Teste URL + identifiants sans rien envoyer. Retourne null si OK, sinon le message d'erreur.
  Future<String?> testWebdav(WebdavConfig cfg) async {
    try {
      await WebDavClient(cfg).testConnection();
      return null;
    } on SyncException catch (e) {
      return e.message;
    } catch (e) {
      return 'Erreur : $e';
    }
  }

  Future<void> syncNow({bool silent = false}) async {
    if (syncing) return;
    if (!device.webdav.isUsable) {
      if (!silent) showMessage('Configure d\'abord le serveur WebDAV dans les réglages.');
      return;
    }
    syncing = true;
    syncFailed = false;
    _notifySafe();
    try {
      final r = await sync.sync();
      syncMessage = r.message;
      if (!silent) showMessage(r.message);
    } on SyncException catch (e) {
      syncFailed = true;
      syncMessage = e.message;
      if (!silent) showMessage('Synchronisation impossible : ${e.message}');
    } catch (e) {
      syncFailed = true;
      syncMessage = 'Erreur inattendue : $e';
      if (!silent) showMessage(syncMessage!);
    } finally {
      syncing = false;
      _notifySafe();
    }
  }

  // ───────────── Emplacement des données ─────────────

  void chooseDataDir(String dir) {
    selectedCourseId = null;
    store.setDataDir(dir);
    _notifySafe();
  }

  void resetDataDir() {
    selectedCourseId = null;
    store.resetDataDir();
    _notifySafe();
  }
}
