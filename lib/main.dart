import 'dart:io';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'core/data_store.dart';
import 'core/device_config.dart';
import 'core/paths.dart';
import 'core/single_instance.dart';
import 'core/session.dart';
import 'platform/alerts.dart';
import 'platform/panel_linux.dart';
import 'platform/session_android.dart';
import 'platform/wallpaper_colors.dart';
import 'platform/window_service.dart';
import 'ui/app.dart';
import 'ui/controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final mobile = Platform.isAndroid || Platform.isIOS;

  // Bureau : dossier utilisateur (ou portable). Mobile : dossier privé de l'appli, inaccessible
  // aux autres applications (pas de HOME ni d'exécutable à côté duquel écrire).
  final AppPaths paths;
  if (mobile) {
    final support = await getApplicationSupportDirectory();
    paths = AppPaths.at('${support.path}/${AppPaths.appDirName}');
  } else {
    paths = AppPaths.detect();
  }
  final window = WindowService();

  // Bureau : une seule instance par dossier de données, la 2ᵉ ramène la 1ʳᵉ devant et quitte.
  // (Sur mobile, Android/iOS n'ouvrent de toute façon qu'une instance de l'appli.)
  SingleInstance? instance;
  if (!mobile) {
    instance = await SingleInstance.acquire(
      paths.bootstrapDir,
      onShowRequested: () => window.bringToFront(),
    );
    if (instance == null) exit(0);
  }

  final store = DataStore(paths)..load();
  final device = DeviceConfig(paths)..load();

  await window.init();

  final alerts = AlertService();

  // Android : notification persistante + alarme de fin de phase (le chrono continue écran éteint).
  AppController? ref;
  AndroidSessionBackend? sessionBackend;
  String? sessionError;
  if (Platform.isAndroid) {
    try {
      final b = AndroidSessionBackend(onToggleRequested: () => ref?.toggleSessionPause());
      await b.init();
      alerts.nativeAlerts = () => b.notificationsEnabled;
      sessionBackend = b;
    } catch (e) {
      sessionBackend = null; // l'appli reste utilisable sans la notification
      sessionError = e.toString();
    }
  }

  // Linux : progression de la phase pour l'extension GNOME de la barre du haut.
  final panelDir = Platform.isLinux ? PanelFileBackend.defaultDir(Platform.environment) : null;
  final panelBackend = panelDir == null ? null : PanelFileBackend(dir: panelDir, pid: pid);

  // Version de l'appli lue dans le build (elle vient de pubspec.yaml) : jamais recopiée à la main.
  String version = '';
  try {
    version = (await PackageInfo.fromPlatform()).version;
  } catch (_) {}

  final controller = AppController(
    appVersion: version,
    paths: paths,
    store: store,
    device: device,
    alerts: alerts,
    window: window,
    // Bureau : pas de notification, mais la séance est quand même sauvegardée dans session.json
    // (reprise après un plantage / une coupure de courant).
    sessionBackend: sessionBackend ?? panelBackend ?? const NoopSessionBackend(),
    sessionStore: SessionStore(paths.sessionFile),
    sessionPermissions: sessionBackend,
    sessionInitError: sessionError,
  )..attachInstance(instance);
  ref = controller;
  controller.restoreSession();

  // Couleurs du fond d'écran (Android) lues avant la première image, pour ne pas changer sous les yeux.
  final wallpaper = WallpaperColors();
  await wallpaper.load();
  runApp(EtudeTimerApp(controller: controller, wallpaper: wallpaper));
  controller.start();
}
