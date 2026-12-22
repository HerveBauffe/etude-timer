import 'dart:async';

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/quadri.dart';
import '../platform/wallpaper_colors.dart';
import 'controller.dart';
import 'fr_localizations.dart';
import 'layout.dart';
import 'widgets/course_picker.dart';
import 'screens/courses_screen.dart';
import 'screens/planning_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/timer_screen.dart';
import 'theme.dart';

class EtudeTimerApp extends StatelessWidget {
  final AppController controller;

  /// Couleurs du fond d'écran (Android) ; sans elles, couleurs Galet.
  final WallpaperColors? wallpaper;
  const EtudeTimerApp({super.key, required this.controller, this.wallpaper});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, wallpaper]),
      builder: (context, _) {
        final s = controller.store.data.settings;
        return MaterialApp(
          title: 'Étude Timer',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light, wallpaper: wallpaper?.value?.light),
          darkTheme: buildTheme(Brightness.dark, wallpaper: wallpaper?.value?.dark),
          themeMode: themeModeFrom(s.themeMode),
          locale: const Locale('fr'),
          supportedLocales: const [Locale('fr')],
          localizationsDelegates: const [
            FrMaterialLocalizations.delegate,
            DefaultWidgetsLocalizations.delegate,
            FrCupertinoDelegate(),
          ],
          // Barre de titre Linux aux couleurs du thème effectif (clair, sombre ou système).
          builder: (context, child) {
            final g = GaletColors.of(context);
            controller.window.setTitleBarColors(g.ground, g.ink);
            return child!;
          },
          home: Shell(controller: controller, onResumed: wallpaper?.load),
        );
      },
    );
  }
}

/// Coque de l'application : rail de navigation à gauche, contenu à droite.
class Shell extends StatefulWidget {
  final AppController controller;

  /// Retour au premier plan (mobile) : relit les couleurs du fond d'écran.
  final VoidCallback? onResumed;
  const Shell({super.key, required this.controller, this.onResumed});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  StreamSubscription<String>? _sub;
  final GlobalKey<ScaffoldMessengerState> _messenger = GlobalKey<ScaffoldMessengerState>();

  AppController get c => widget.controller;

  static const _titles = {
    AppView.timer: 'Minuteur',
    AppView.courses: 'Cours',
    AppView.planning: 'Planning',
    AppView.stats: 'Statistiques',
    AppView.settings: 'Réglages',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = c.messages.listen((m) {
      final state = _messenger.currentState;
      if (state == null) return;
      state.hideCurrentSnackBar();
      state.showSnackBar(SnackBar(content: Text(m), duration: const Duration(seconds: 5)));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!isMobilePlatform) return; // sur bureau, perdre le focus ne veut pas dire « en arrière-plan »
    if (state == AppLifecycleState.resumed) {
      c.onResumed();
      widget.onResumed?.call();
    }
    if (state == AppLifecycleState.paused) c.onBackgrounded();
  }

  /// Bouton « retour » du système (Android) : revient au minuteur ; ne quitte jamais en pleine séance.
  void _onBack() {
    if (c.view != AppView.timer) {
      c.setView(AppView.timer);
    } else if (c.timerActive) {
      c.showMessage("Une séance est en cours : utilise le bouton Accueil pour laisser l'appli en arrière-plan.");
    }
  }

  Widget _content(ColorScheme scheme, {required bool sidebar, bool topBarPicker = false}) {
    return switch (c.view) {
      AppView.timer => sidebar
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CoursePickerPanel(c: c),
                const SizedBox(width: 12),
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(kCardRadius)),
                    child: TimerScreen(c: c),
                  ),
                ),
              ],
            )
          : TimerScreen(c: c, sidebarVisible: false, topBarPicker: topBarPicker),
      AppView.courses => CoursesScreen(c: c),
      AppView.planning => PlanningScreen(c: c),
      AppView.stats => StatsScreen(c: c),
      AppView.settings => SettingsScreen(c: c),
    };
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final layout = shellLayoutFor(box.maxWidth, mobile: shellIsMobile);
        return ScaffoldMessenger(
          key: _messenger,
          child: Builder(
            builder: (context) {
              final scheme = Theme.of(context).colorScheme;
              final g = GaletColors.of(context);
              final Widget scaffold;
              if (layout.bottomNav) {
                scaffold = Scaffold(
                  backgroundColor: g.ground,
                  body: SafeArea(
                    bottom: false,
                    child: Column(
                      children: [
                        _PhoneTopBar(c: c, title: _titles[c.view]!),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
                            child: _content(scheme, sidebar: false, topBarPicker: true),
                          ),
                        ),
                      ],
                    ),
                  ),
                  bottomNavigationBar: NavigationBarTheme(
                    data: NavigationBarThemeData(
                      backgroundColor: g.rail,
                      indicatorColor: g.selected,
                      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      labelTextStyle: WidgetStateProperty.resolveWith((st) => TextStyle(
                            fontSize: 12,
                            fontWeight: st.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
                            color: st.contains(WidgetState.selected) ? g.ink : g.muted,
                          )),
                      iconTheme: WidgetStateProperty.resolveWith((st) => IconThemeData(
                            size: 24,
                            color: st.contains(WidgetState.selected) ? g.ink : g.muted,
                          )),
                    ),
                    child: NavigationBar(
                      selectedIndex: AppView.values.indexOf(c.view),
                      onDestinationSelected: (i) => c.setView(AppView.values[i]),
                      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                      destinations: [
                        for (final (_, icon, selectedIcon, label) in _SideNav.items)
                          NavigationDestination(icon: Icon(icon), selectedIcon: Icon(selectedIcon), label: label),
                      ],
                    ),
                  ),
                );
              } else if (layout.rail) {
                scaffold = Scaffold(
                  backgroundColor: g.ground,
                  body: SafeArea(
                    child: Row(
                      children: [
                        _SideNav(c: c),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
                            child: _content(scheme, sidebar: layout.coursePanel),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              } else {
                // Fenêtre étroite sur desktop : pas de rail, un bouton flottant ouvre un tiroir.
                scaffold = Scaffold(
                  backgroundColor: g.ground,
                  drawer: _NavDrawer(c: c),
                  body: SafeArea(
                    child: Stack(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(64, 12, 12, 12),
                          child: _content(scheme, sidebar: false),
                        ),
                        Positioned(
                          left: 12,
                          top: 12,
                          child: Builder(
                            builder: (ctx) => Tooltip(
                              message: 'Menu',
                              child: Material(
                                color: g.raised,
                                shape: const CircleBorder(),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () => Scaffold.of(ctx).openDrawer(),
                                  child: SizedBox(
                                    width: 44,
                                    height: 44,
                                    child: Icon(Icons.menu, color: g.ink),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return PopScope(
                canPop: c.view == AppView.timer && !c.timerActive,
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop) _onBack();
                },
                child: scaffold,
              );
            },
          ),
        );
      },
    );
  }
}

/// En-tête du téléphone : cours choisi (un appui ouvre le sélecteur) ou titre de la vue en grand,
/// puis quadrimestre et synchro.
class _PhoneTopBar extends StatelessWidget {
  final AppController c;
  final String title;
  const _PhoneTopBar({required this.c, required this.title});

  @override
  Widget build(BuildContext context) {
    final course = c.view == AppView.timer ? c.store.courseById(c.activeCourseId) : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 14, 6),
      child: SizedBox(
        height: 60,
        child: Row(children: [
          Expanded(
            child: c.view == AppView.timer
                ? _CourseTitle(c: c, course: course)
                : Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 32)),
          ),
          const SizedBox(width: 8),
          _QuadriChip(c: c),
          const SizedBox(width: 8),
          _SyncButton(c: c),
        ]),
      ),
    );
  }
}

/// UE en petit, cours en grand ; ouvre le sélecteur (récents en tête), sauf pendant un bloc de travail.
class _CourseTitle extends StatelessWidget {
  final AppController c;
  final Course? course;
  const _CourseTitle({required this.c, required this.course});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final course = this.course;
    final ue = course == null ? null : c.store.ueById(course.ueId);
    return Semantics(
      button: true,
      hint: c.busy ? null : 'Changer de cours',
      child: InkWell(
        borderRadius: BorderRadius.circular(kInnerRadius),
        onTap: c.busy ? null : () => showCoursePickerSheet(context, c),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (ue != null)
              Text(ue.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, height: 1.2, color: g.muted)),
            Row(children: [
              if (course != null) ...[courseDot(course.id, size: 14), const SizedBox(width: 10)],
              Flexible(
                child: Text(
                  course?.name ?? 'Choisir un cours',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: course == null ? 24 : 28,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    color: g.ink,
                  ),
                ),
              ),
              if (!c.busy) Icon(Icons.expand_more_rounded, size: 26, color: g.muted),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Puce « Q1 » : un appui passe au filtre suivant (Q1 → Q2 → Q1+Q2).
class _QuadriChip extends StatelessWidget {
  final AppController c;
  const _QuadriChip({required this.c});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    const all = QuadriFilter.values;
    final next = all[(all.indexOf(c.quadri) + 1) % all.length];
    return Tooltip(
      message: 'Quadrimestre affiché : ${c.quadri.label} (toucher pour passer à ${next.label})',
      child: Material(
        color: g.raised,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => c.setQuadri(next),
          child: Container(
            height: 44,
            constraints: const BoxConstraints(minWidth: 44),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            child: Text(c.quadri.label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: g.ink)),
          ),
        ),
      ),
    );
  }
}

/// Tiroir de navigation (desktop, fenêtre étroite) : mêmes entrées que le rail, plus quadrimestre et synchro.
class _NavDrawer extends StatelessWidget {
  final AppController c;
  const _NavDrawer({required this.c});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    return Drawer(
      backgroundColor: g.rail,
      width: 280,
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
                children: [
                  for (final (view, icon, selectedIcon, _) in _SideNav.items)
                    _DrawerItem(
                      icon: c.view == view ? selectedIcon : icon,
                      label: _ShellState._titles[view]!,
                      selected: c.view == view,
                      onTap: () {
                        c.setView(view);
                        Navigator.of(context).pop();
                      },
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  _QuadriToggle(c: c, horizontal: true),
                  const Spacer(),
                  _SyncButton(c: c),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _DrawerItem({required this.icon, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: selected ? g.selected : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(
            height: 48,
            child: Row(children: [
              const SizedBox(width: 16),
              Icon(icon, size: 20, color: selected ? g.ink : g.muted),
              const SizedBox(width: 14),
              Text(label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? g.ink : g.muted,
                  )),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Rail gauche : navigation, sélecteur de quadrimestre, bouton de synchronisation.
/// Fait à la main (et non avec NavigationRail) pour rester utilisable sur une fenêtre peu haute :
/// la navigation défile, le sélecteur et la synchro restent collés en bas.
class _SideNav extends StatelessWidget {
  final AppController c;
  const _SideNav({required this.c});

  static const items = [
    (AppView.timer, Icons.timer_outlined, Icons.timer, 'Minuteur'),
    (AppView.courses, Icons.school_outlined, Icons.school, 'Cours'),
    (AppView.planning, Icons.calendar_month_outlined, Icons.calendar_month, 'Planning'),
    (AppView.stats, Icons.bar_chart_outlined, Icons.bar_chart, 'Stats'),
    (AppView.settings, Icons.settings_outlined, Icons.settings, 'Réglages'),
  ];

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    return Container(
      width: 88,
      color: g.rail,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(top: 24, bottom: 8),
              children: [
                for (final (view, icon, selectedIcon, label) in items)
                  _NavItem(
                    icon: c.view == view ? selectedIcon : icon,
                    label: label,
                    selected: c.view == view,
                    onTap: () => c.setView(view),
                  ),
              ],
            ),
          ),
          _QuadriToggle(c: c),
          const SizedBox(height: 12),
          _SyncButton(c: c),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _NavItem({required this.icon, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    return Center(
      child: SizedBox(
        width: 64,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 52,
                height: 32,
                decoration: BoxDecoration(
                  color: selected ? g.selected : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, size: 20, color: selected ? g.ink : g.muted),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? g.ink : g.muted,
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Q1 / Q2 / Q1+Q2 : n'affiche que les cours du quadrimestre choisi dans tous les écrans.
class _QuadriToggle extends StatelessWidget {
  final AppController c;

  /// En ligne (tiroir) ou en colonne (rail).
  final bool horizontal;
  const _QuadriToggle({required this.c, this.horizontal = false});

  static const _tips = {
    QuadriFilter.q1: 'Afficher les cours du 1er quadrimestre',
    QuadriFilter.q2: 'Afficher les cours du 2e quadrimestre',
    QuadriFilter.both: 'Afficher les cours des deux quadrimestres',
  };

  Widget _pill(BuildContext context, QuadriFilter f) {
    final g = GaletColors.of(context);
    final selected = c.quadri == f;
    return Tooltip(
      message: _tips[f]!,
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? g.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => c.setQuadri(f),
            child: SizedBox(
              height: 32,
              width: 56,
              child: Center(
                child: Text(
                  f.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                    color: selected ? g.onAccent : g.muted,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final pills = [for (final f in QuadriFilter.values) _pill(context, f)];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: g.ground, borderRadius: BorderRadius.circular(22)),
      child: horizontal
          ? Row(mainAxisSize: MainAxisSize.min, children: pills)
          : Column(mainAxisSize: MainAxisSize.min, children: pills),
    );
  }
}

class _SyncButton extends StatelessWidget {
  final AppController c;
  const _SyncButton({required this.c});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final usable = c.device.webdav.isUsable;
    final Widget icon = c.syncing
        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
        : Icon(
            c.syncFailed ? Icons.sync_problem : (usable ? Icons.sync : Icons.sync_disabled),
            color: c.syncFailed ? scheme.error : g.muted,
          );
    return IconButton(
      tooltip: !usable
          ? 'Synchronisation désactivée (voir Réglages)'
          : (c.syncFailed ? 'Échec de la synchro : ${c.syncMessage ?? ''}' : 'Synchroniser maintenant'),
      onPressed: c.syncing ? null : () => c.syncNow(),
      style: IconButton.styleFrom(
        fixedSize: const Size(44, 44),
        backgroundColor: g.raised,
        disabledBackgroundColor: g.raised,
      ),
      icon: icon,
    );
  }
}
