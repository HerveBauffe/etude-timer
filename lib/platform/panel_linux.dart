import 'dart:convert';
import 'dart:io';

import '../core/session.dart';

/// Linux : écrit la phase en cours dans `$XDG_RUNTIME_DIR/etude-timer/panel.json` pour l'extension
/// GNOME qui dessine une barre de progression dans la barre du haut.
///
/// Le fichier n'est écrit que quand le plan de la séance change (début, pause, reprise, fin de
/// phase) : l'appli ne se réveille jamais pour la barre, c'est l'extension qui se redessine. Il
/// porte le PID de l'appli : si elle plante, l'extension cache la barre. `$XDG_RUNTIME_DIR` est
/// vidé à la déconnexion ; rien ne touche aux données ni à la synchro.
class PanelFileBackend implements SessionBackend {
  final String dir;
  final int pid;

  PanelFileBackend({required this.dir, required this.pid});

  /// Dossier `$XDG_RUNTIME_DIR/etude-timer`, ou null si la variable manque.
  static String? defaultDir(Map<String, String> env) {
    final run = env['XDG_RUNTIME_DIR'];
    return (run == null || run.isEmpty) ? null : '$run/etude-timer';
  }

  String get path => '$dir/panel.json';

  @override
  Future<void> apply(SessionPlan plan) async {
    // La barre est un confort : une erreur de fichier ne doit jamais gêner le minuteur.
    try {
      final bar = plan.bar;
      if (bar == null) {
        final f = File(path);
        if (f.existsSync()) f.deleteSync();
        return;
      }
      Directory(dir).createSync(recursive: true);
      // Écriture atomique : l'extension ne lit jamais un fichier à moitié écrit.
      final tmp = File('$path.tmp')..writeAsStringSync(jsonEncode({'pid': pid, ...bar.toJson()}));
      tmp.renameSync(path);
    } on FileSystemException {
      // dossier impossible à créer ou à écrire : pas de barre, rien d'autre
    }
  }
}
