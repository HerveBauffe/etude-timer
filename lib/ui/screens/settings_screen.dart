import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/device_config.dart';
import '../../core/formatting.dart';
import '../controller.dart';
import '../layout.dart';
import '../widgets/dialogs.dart';
import 'timetable_links_screen.dart';

class SettingsScreen extends StatelessWidget {
  final AppController c;
  const SettingsScreen({super.key, required this.c});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(isCompactWidth(context) ? 14 : 24, 8, isCompactWidth(context) ? 14 : 24, 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Réglages', style: text.headlineSmall),
              const SizedBox(height: 4),
              if (c.appVersion.isNotEmpty)
                Text('Version ${c.appVersion}', style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
              _PomodoroSection(c: c),
              _FlowSection(c: c),
              _GoalsSection(c: c),
              _EcamSection(c: c),
              _AppearanceSection(c: c),
              if (c.sessionPermissions != null) _BackgroundSection(c: c),
              if (isMobilePlatform) _MobileDataSection(c: c) else _DataSection(c: c),
              _WebdavSection(c: c),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;
  const _Section({required this.title, this.subtitle, required this.children});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: text.titleMedium),
              if (subtitle != null)
                Text(subtitle!, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            ]),
          ),
          Card(
            color: scheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
            ),
          ),
        ],
      ),
    );
  }
}

/// Champ numérique : applique la valeur dès qu'elle est valide, corrige les bornes en quittant le champ.
class _NumField extends StatefulWidget {
  final String label;
  final String suffix;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  const _NumField({
    required this.label,
    required this.suffix,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  State<_NumField> createState() => _NumFieldState();
}

class _NumFieldState extends State<_NumField> {
  late final TextEditingController _c = TextEditingController(text: '${widget.value}');
  late final FocusNode _focus = FocusNode()..addListener(_onFocus);

  void _onFocus() {
    if (!_focus.hasFocus) {
      final v = (int.tryParse(_c.text) ?? widget.value).clamp(widget.min, widget.max);
      _c.text = '$v';
      widget.onChanged(v);
    }
  }

  @override
  void didUpdateWidget(_NumField old) {
    super.didUpdateWidget(old);
    // Valeur modifiée de l'extérieur (ex. synchro) pendant qu'on ne tape pas.
    if (!_focus.hasFocus && widget.value != int.tryParse(_c.text)) _c.text = '${widget.value}';
  }

  @override
  void dispose() {
    _focus.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(child: Text(widget.label)),
        SizedBox(
          width: 104,
          child: TextField(
            controller: _c,
            focusNode: _focus,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.end,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
            decoration: InputDecoration(isDense: true, suffixText: widget.suffix),
            onChanged: (t) {
              final v = int.tryParse(t);
              if (v != null && v >= widget.min && v <= widget.max) widget.onChanged(v);
            },
          ),
        ),
      ]),
    );
  }
}

class _PomodoroSection extends StatelessWidget {
  final AppController c;
  const _PomodoroSection({required this.c});

  @override
  Widget build(BuildContext context) {
    final s = c.store.data.settings;
    return _Section(
      title: 'Pomodoro',
      subtitle: 'Chaque phase démarre manuellement ; le travail continue en dépassement après la durée prévue.',
      children: [
        _NumField(label: 'Bloc de travail', suffix: 'min', value: s.workMin, min: 1, max: 240, onChanged: (v) => c.store.updateSettings((x) => x.workMin = v)),
        _NumField(label: 'Pause courte', suffix: 'min', value: s.shortBreakMin, min: 1, max: 120, onChanged: (v) => c.store.updateSettings((x) => x.shortBreakMin = v)),
        _NumField(label: 'Pause longue', suffix: 'min', value: s.longBreakMin, min: 1, max: 240, onChanged: (v) => c.store.updateSettings((x) => x.longBreakMin = v)),
        _NumField(label: 'Blocs avant la pause longue', suffix: '', value: s.blocksBeforeLongBreak, min: 1, max: 20, onChanged: (v) => c.store.updateSettings((x) => x.blocksBeforeLongBreak = v)),
      ],
    );
  }
}

class _FlowSection extends StatelessWidget {
  final AppController c;
  const _FlowSection({required this.c});

  @override
  Widget build(BuildContext context) {
    final s = c.store.data.settings;
    return _Section(
      title: 'Flow Zone',
      subtitle: 'À l\'arrêt, la pause méritée est un pourcentage du temps travaillé.',
      children: [
        _NumField(label: 'Pause méritée (en % du temps travaillé)', suffix: '%', value: s.flowBreakPercent, min: 1, max: 100, onChanged: (v) => c.store.updateSettings((x) => x.flowBreakPercent = v)),
      ],
    );
  }
}

/// Objectifs des cartes de motivation (galets de la semaine, série d'étude).
class _GoalsSection extends StatelessWidget {
  final AppController c;
  const _GoalsSection({required this.c});

  @override
  Widget build(BuildContext context) {
    final s = c.store.data.settings;
    return _Section(
      title: 'Objectifs',
      children: [
        _NumField(label: 'Objectif de la semaine', suffix: 'h', value: (s.weeklyGoalMinutes / 60).round().clamp(1, 100), min: 1, max: 100, onChanged: (v) => c.store.updateSettings((x) => x.weeklyGoalMinutes = v * 60)),
        _NumField(label: 'Minimum par jour pour la série', suffix: 'min', value: s.streakMinMinutes, min: 5, max: 600, onChanged: (v) => c.store.updateSettings((x) => x.streakMinMinutes = v)),
      ],
    );
  }
}

/// Horaire ECAM : lien ICS (propre à cette machine), actualisation, liens code → cours.
class _EcamSection extends StatefulWidget {
  final AppController c;
  const _EcamSection({required this.c});

  @override
  State<_EcamSection> createState() => _EcamSectionState();
}

class _EcamSectionState extends State<_EcamSection> {
  late final TextEditingController _url = TextEditingController(text: widget.c.device.ecamIcsUrl);
  bool _show = false;

  AppController get c => widget.c;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final t = c.timetable;
        final pending = c.undecidedCodes;
        return _Section(
          title: 'Horaire ECAM',
          subtitle: "Le lien reste sur cet appareil ; il n'est jamais synchronisé.",
          children: [
            TextField(
              controller: _url,
              obscureText: !_show,
              decoration: InputDecoration(
                labelText: 'Lien du calendrier (ICS)',
                suffixIcon: IconButton(
                  tooltip: _show ? 'Masquer' : 'Afficher',
                  icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => _show = !_show),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              FilledButton(onPressed: () => c.setEcamUrl(_url.text), child: const Text('Enregistrer')),
              OutlinedButton.icon(
                onPressed: c.timetableRefreshing || c.device.ecamIcsUrl.isEmpty ? null : c.refreshTimetable,
                icon: c.timetableRefreshing
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh, size: 18),
                label: const Text('Actualiser'),
              ),
              FilledButton.tonalIcon(
                onPressed: t == null ? null : () => TimetableLinksScreen.open(context, c),
                icon: const Icon(Icons.link, size: 18),
                label: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Lier les cours'),
                  if (pending > 0) ...[const SizedBox(width: 8), Badge(label: Text('$pending'))],
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Text(
              [
                if (t != null)
                  'Dernière mise à jour : ${relativeDate(t.fetchedAt)} à ${timeOfDay(t.fetchedAt)}'
                else if (c.device.ecamIcsUrl.isNotEmpty)
                  'Pas encore téléchargé.',
                if (c.timetableError != null) c.timetableError!,
              ].join(' — '),
              style: text.bodySmall?.copyWith(color: c.timetableError != null ? scheme.error : scheme.onSurfaceVariant),
            ),
          ],
        );
      },
    );
  }
}

class _AppearanceSection extends StatelessWidget {
  final AppController c;
  const _AppearanceSection({required this.c});

  @override
  Widget build(BuildContext context) {
    final s = c.store.data.settings;
    return _Section(
      title: 'Apparence',
      subtitle: 'Ces réglages sont synchronisés entre tes machines.',
      children: [
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'dark', label: Text('Sombre'), icon: Icon(Icons.dark_mode_outlined)),
            ButtonSegment(value: 'light', label: Text('Clair'), icon: Icon(Icons.light_mode_outlined)),
            ButtonSegment(value: 'system', label: Text('Système'), icon: Icon(Icons.brightness_auto_outlined)),
          ],
          selected: {s.themeMode},
          onSelectionChanged: (v) => c.store.updateSettings((x) => x.themeMode = v.first),
        ),
      ],
    );
  }
}

/// Android : le chrono continue écran éteint grâce à une notification persistante ; deux
/// autorisations du système le rendent plus fiable.
class _BackgroundSection extends StatefulWidget {
  final AppController c;
  const _BackgroundSection({required this.c});

  @override
  State<_BackgroundSection> createState() => _BackgroundSectionState();
}

class _BackgroundSectionState extends State<_BackgroundSection> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh(); // retour des réglages Android
  }

  Future<void> _refresh() async {
    await widget.c.sessionPermissions?.refresh();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final perms = widget.c.sessionPermissions!;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final ok = perms.notificationsEnabled;
    return _Section(
      title: 'Chrono en arrière-plan',
      subtitle: "Écran éteint ou appli en arrière-plan, le chrono continue : une notification affiche le temps "
          "avec un bouton Pause / Reprendre, et sonne à la fin du bloc ou de la pause.",
      children: [
        Row(children: [
          Icon(ok ? Icons.check_circle_outline : Icons.notifications_off_outlined, color: ok ? scheme.onSurface : scheme.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              ok ? 'Notifications autorisées.' : 'Notifications désactivées : autorise-les pour voir le chrono et être prévenu à la fin.',
              style: text.bodyMedium,
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (!ok)
            FilledButton.icon(
              onPressed: () async {
                await perms.requestNotifications();
                if (mounted) setState(() {});
              },
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text('Autoriser les notifications'),
            ),
          OutlinedButton.icon(
            onPressed: perms.requestFullScreen,
            icon: const Icon(Icons.screen_lock_portrait_outlined),
            label: const Text("Réveil de l'écran (plein écran)"),
          ),
        ]),
        const SizedBox(height: 10),
        Text(
          "Sur Android 14 et plus, « notifications plein écran » doit être autorisé pour que l'écran s'allume à la fin d'une phase. "
          "Certains téléphones (Xiaomi, Huawei, Samsung…) arrêtent les applis en arrière-plan : si le chrono s'arrête, "
          "désactive l'optimisation de la batterie pour Étude Timer.",
          style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// Sur mobile les données restent dans le dossier privé de l'appli ; on les partage via WebDAV.
class _MobileDataSection extends StatelessWidget {
  final AppController c;
  const _MobileDataSection({required this.c});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return _Section(
      title: 'Données',
      subtitle: "Stockées dans l'espace privé de l'appli (invisible pour les autres applications).",
      children: [
        Text(
          'Pour retrouver tes données sur un autre appareil (ordinateur, autre téléphone), '
          'configure la synchronisation WebDAV ci-dessous avec le même serveur et le même fichier.',
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        Text(
          "Désinstaller l'appli efface les données locales : garde la synchronisation activée.",
          style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _DataSection extends StatelessWidget {
  final AppController c;
  const _DataSection({required this.c});

  Future<void> _choose(BuildContext context) async {
    if (c.timerActive) {
      c.showMessage("Arrête d'abord le minuteur en cours.");
      return;
    }
    final dir = await getDirectoryPath(confirmButtonText: 'Utiliser ce dossier');
    if (dir == null) return;
    if (!context.mounted) return;
    final ok = await confirmDialog(
      context,
      title: 'Changer le dossier de données ?',
      message: 'Tes données seront copiées dans :\n$dir\n\nLes fichiers actuels ne sont pas supprimés. '
          "Si ce dossier contient déjà un data.json, c'est celui-là qui sera utilisé.",
      confirmLabel: 'Changer',
    );
    if (ok) c.chooseDataDir(dir);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final custom = c.paths.isCustom(c.store.dataDir);
    final mode = c.paths.isPortable
        ? 'Mode portable : tout reste à côté de l\'exécutable.'
        : (custom ? 'Dossier personnalisé.' : 'Dossier par défaut.');
    return _Section(
      title: 'Emplacement des données',
      subtitle: mode,
      children: [
        Text('Fichier de données', style: text.labelLarge),
        const SizedBox(height: 4),
        SelectableText(c.store.filePath, style: text.bodyMedium?.copyWith(fontFamily: 'monospace')),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.tonalIcon(
            onPressed: () => _choose(context),
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            label: const Text('Choisir un dossier…'),
          ),
          if (custom)
            OutlinedButton.icon(
              onPressed: c.timerActive ? null : c.resetDataDir,
              icon: const Icon(Icons.restore, size: 18),
              label: const Text('Revenir au dossier par défaut'),
            ),
        ]),
        const SizedBox(height: 8),
        Text(
          'Astuce : un dossier synchronisé (Nextcloud, Syncthing…) fonctionne : l\'app fusionne les changements faits sur un autre ordinateur. Pour utiliser l\'app sur plusieurs appareils en même temps, préfère la synchronisation WebDAV ci-dessous.',
          style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _WebdavSection extends StatefulWidget {
  final AppController c;
  const _WebdavSection({required this.c});

  @override
  State<_WebdavSection> createState() => _WebdavSectionState();
}

class _WebdavSectionState extends State<_WebdavSection> {
  late final TextEditingController _url;
  late final TextEditingController _user;
  late final TextEditingController _pass;
  late final TextEditingController _path;
  late int _minutes;
  late bool _enabled;
  bool _showPass = false;
  bool _testing = false;
  String? _testResult;
  bool _testOk = false;

  AppController get c => widget.c;

  @override
  void initState() {
    super.initState();
    final w = c.device.webdav;
    _url = TextEditingController(text: w.url);
    _user = TextEditingController(text: w.username);
    _pass = TextEditingController(text: w.password);
    _path = TextEditingController(text: w.remotePath);
    _minutes = w.autoSyncMinutes;
    _enabled = w.enabled;
  }

  @override
  void dispose() {
    _url.dispose();
    _user.dispose();
    _pass.dispose();
    _path.dispose();
    super.dispose();
  }

  WebdavConfig _current() {
    var p = _path.text.trim();
    if (p.isEmpty) p = '/EtudeTimer/data.json';
    if (!p.startsWith('/')) p = '/$p';
    return WebdavConfig(
      enabled: _enabled,
      url: _url.text.trim(),
      username: _user.text.trim(),
      password: _pass.text,
      remotePath: p,
      autoSyncMinutes: _minutes,
    );
  }

  void _save() {
    c.updateWebdav(_current());
    c.showMessage('Réglages WebDAV enregistrés.');
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final err = await c.testWebdav(_current());
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testOk = err == null;
      _testResult = err ?? 'Connexion réussie.';
    });
  }

  Future<void> _syncNow() async {
    c.updateWebdav(_current());
    await c.syncNow();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final last = c.device.lastSyncedAt;
    return _Section(
      title: 'Synchronisation WebDAV',
      subtitle: 'Nextcloud ou tout serveur WebDAV. Un seul fichier JSON est échangé ; la fusion est automatique.',
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Activer la synchronisation'),
          value: _enabled,
          onChanged: (v) {
            setState(() => _enabled = v);
            c.updateWebdav(_current());
          },
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _url,
          decoration: const InputDecoration(
            labelText: 'URL WebDAV',
            hintText: 'https://cloud.exemple.com/remote.php/dav/files/mon-nom',
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TextField(controller: _user, decoration: const InputDecoration(labelText: 'Identifiant'))),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _pass,
              obscureText: !_showPass,
              decoration: InputDecoration(
                labelText: 'Mot de passe',
                suffixIcon: IconButton(
                  tooltip: _showPass ? 'Masquer' : 'Afficher',
                  icon: Icon(_showPass ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => _showPass = !_showPass),
                ),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        TextField(controller: _path, decoration: const InputDecoration(labelText: 'Chemin du fichier distant')),
        const SizedBox(height: 12),
        _NumField(
          label: 'Synchroniser automatiquement toutes les (0 = jamais)',
          suffix: 'min',
          value: _minutes,
          min: 0,
          max: 1440,
          onChanged: (v) => _minutes = v,
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.info_outline, size: 18, color: scheme.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                "Le mot de passe est enregistré en clair dans un fichier réservé à cet ordinateur (jamais envoyé sur le serveur). "
                "Utilise de préférence un « mot de passe d'application » Nextcloud (Paramètres › Sécurité), révocable à tout moment.",
                style: text.bodySmall,
              ),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          FilledButton(onPressed: _save, child: const Text('Enregistrer')),
          OutlinedButton.icon(
            onPressed: _testing ? null : _test,
            icon: _testing
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.wifi_tethering, size: 18),
            label: const Text('Tester la connexion'),
          ),
          FilledButton.tonalIcon(
            onPressed: c.syncing ? null : _syncNow,
            icon: c.syncing
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sync, size: 18),
            label: const Text('Synchroniser maintenant'),
          ),
        ]),
        if (_testResult != null) ...[
          const SizedBox(height: 12),
          Row(children: [
            Icon(_testOk ? Icons.check_circle_outline : Icons.error_outline, size: 18, color: _testOk ? scheme.onSurface : scheme.error),
            const SizedBox(width: 8),
            Expanded(child: Text(_testResult!, style: TextStyle(color: _testOk ? null : scheme.error))),
          ]),
        ],
        const SizedBox(height: 12),
        Text(
          [
            if (last != null) 'Dernière synchronisation : ${relativeDate(last)} à ${timeOfDay(last)}' else 'Jamais synchronisé sur cet ordinateur.',
            if (c.syncMessage != null) c.syncMessage!,
          ].join(' — '),
          style: text.bodySmall?.copyWith(color: c.syncFailed ? scheme.error : scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
