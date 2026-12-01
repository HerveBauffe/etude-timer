import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'paths.dart';
import 'timetable.dart';

/// Téléchargement de l'horaire ECAM et cache local `timetable.json` (propre à la machine).
/// Le lien contient un jeton personnel : il n'apparaît dans aucun message d'erreur.

const int _maxBytes = 5000000;

bool _isLoopback(String host) => host == 'localhost' || host == '127.0.0.1' || host == '::1';

/// Télécharge l'ICS et renvoie son texte (BOM retiré). `https` obligatoire, sauf vers la machine
/// locale (tests).
Future<String> downloadIcs(String url, {Duration timeout = const Duration(seconds: 30)}) async {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || !(uri.scheme == 'https' || (uri.scheme == 'http' && _isLoopback(uri.host))) || uri.host.isEmpty) {
    throw const TimetableException('Lien ECAM invalide (https requis)');
  }
  final client = HttpClient()..connectionTimeout = timeout;
  final List<int> bytes;
  try {
    final req = await client.getUrl(uri).timeout(timeout);
    final resp = await req.close().timeout(timeout);
    if (resp.statusCode != 200) {
      unawaited(resp.drain<void>().catchError((_) {}));
      throw TimetableException('Le serveur du calendrier a répondu HTTP ${resp.statusCode}');
    }
    final buf = <int>[];
    await for (final chunk in resp.timeout(timeout)) {
      buf.addAll(chunk);
      if (buf.length > _maxBytes) throw const TimetableException('Fichier anormalement gros');
    }
    bytes = buf;
  } on TimetableException {
    rethrow;
  } catch (_) {
    // Les exceptions réseau citent souvent l'adresse : on ne les relaie pas.
    throw const TimetableException('Téléchargement impossible');
  } finally {
    client.close(force: true);
  }
  var text = utf8.decode(bytes, allowMalformed: true);
  if (text.startsWith('﻿')) text = text.substring(1);
  if (!text.trimLeft().startsWith('BEGIN:VCALENDAR')) {
    throw const TimetableException("La réponse n'est pas un calendrier ICS");
  }
  return text;
}

/// Dernier horaire enregistré, ou null (absent ou illisible).
Timetable? loadTimetableCache(AppPaths p) {
  try {
    final f = File(p.timetableFile);
    if (!f.existsSync()) return null;
    final j = jsonDecode(f.readAsStringSync());
    return j is Map ? Timetable.fromJson(j.cast<String, Object?>()) : null;
  } catch (_) {
    return null;
  }
}

/// Écriture atomique (fichier temporaire puis renommage).
void saveTimetableCache(AppPaths p, Timetable t) {
  Directory(p.bootstrapDir).createSync(recursive: true);
  final tmp = File('${p.timetableFile}.tmp');
  tmp.writeAsStringSync(jsonEncode(t.toJson()));
  tmp.renameSync(p.timetableFile);
}
