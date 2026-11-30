import 'dart:convert';

import 'data_store.dart';
import 'device_config.dart';
import 'merge.dart';
import 'models.dart';
import 'util.dart';
import 'webdav_client.dart';

export 'merge.dart';

/// Texte exact envoyé au serveur (JSON canonique, trié, sans espaces superflus).
String canonicalJson(AppData d) => jsonEncode(d.toJson());

class SyncOutcome {
  final bool localChanged;
  final bool uploaded;
  final String message;
  const SyncOutcome({required this.localChanged, required this.uploaded, required this.message});
}

/// Synchronise le magasin local avec le stockage distant.
class SyncService {
  final DataStore store;
  final DeviceConfig device;
  final RemoteStorage Function() remoteFactory;
  final DateTime Function() now;
  bool _running = false;

  SyncService(this.store, this.device, this.remoteFactory, {DateTime Function()? now})
      : now = now ?? DateTime.now;

  bool get isRunning => _running;

  /// Lance une synchronisation. Lève [SyncException] si une autre est déjà en cours (elle ne
  /// contient peut-être pas les dernières modifications : l'appelant ne doit pas croire que c'est fait).
  Future<SyncOutcome> sync() async {
    if (_running) throw const SyncException('Synchronisation déjà en cours.');
    _running = true;
    try {
      return await _syncWithRetry();
    } finally {
      _running = false;
    }
  }

  Future<SyncOutcome> _syncWithRetry() async {
    final remote = remoteFactory();
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        return await _once(remote);
      } on RemotePreconditionFailed {
        continue; // quelqu'un a écrit entre-temps : on relit et on refusionne
      }
    }
    throw const SyncException('Le fichier distant change sans arrêt ; réessaie dans un instant.');
  }

  Future<SyncOutcome> _once(RemoteStorage remote) async {
    final file = await remote.read();
    final local = store.data;
    var localChanged = false;
    var uploaded = false;

    AppData result;
    if (file == null) {
      result = mergeData(local, AppData.empty(), now: now());
    } else {
      AppData remoteData;
      try {
        final j = jsonDecode(file.text);
        if (j is! Map) throw const FormatException('racine JSON invalide');
        remoteData = AppData.fromJson(j.cast<String, Object?>());
      } on FormatException {
        // Ne JAMAIS écraser un fichier distant illisible.
        throw const SyncException('Le fichier distant est illisible (JSON invalide) : synchronisation annulée.');
      }
      result = mergeData(local, remoteData, now: now());
    }

    final resultJson = canonicalJson(result);
    if (resultJson != canonicalJson(local)) {
      store.replaceAll(result);
      localChanged = true;
    }
    if (file == null || resultJson != _canonicalOfText(file.text)) {
      await remote.write(resultJson, basedOn: file);
      uploaded = true;
    }

    device.lastSyncedAt = isoUtc(now());
    device.save();
    store.dirty = false;

    final msg = switch ((localChanged, uploaded)) {
      (true, true) => 'Fusionné : données locales et distantes mises à jour.',
      (true, false) => 'Données distantes récupérées.',
      (false, true) => 'Données locales envoyées.',
      (false, false) => 'Déjà à jour.',
    };
    return SyncOutcome(localChanged: localChanged, uploaded: uploaded, message: msg);
  }

  String _canonicalOfText(String text) {
    try {
      final j = jsonDecode(text);
      if (j is Map) return canonicalJson(AppData.fromJson(j.cast<String, Object?>()));
    } catch (_) {}
    return '';
  }
}
