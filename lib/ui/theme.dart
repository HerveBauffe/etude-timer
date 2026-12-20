import 'package:flutter/material.dart';

import '../core/course_colors.dart';

/// Familles de polices embarquées (assets/fonts, licence OFL).
const kDigitsFont = 'Fraunces';
const kTitleFont = 'Bricolage Grotesque';
const kBodyFont = 'Atkinson Hyperlegible Next';

ThemeMode themeModeFrom(String s) => switch (s) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };

/// Chiffres de même largeur pour que le minuteur ne « tremble » pas.
const List<FontFeature> tabularFigures = [FontFeature.tabularFigures()];

/// Jetons de couleur « Galet » (voir docs/superpowers/specs/2026-12-01-galet-ui-design.md).
class GaletColors extends ThemeExtension<GaletColors> {
  final Color ground, rail, panel, raised, selected, track, emptyDot, ink, muted;
  final Color disc, discInk, discLabel, braise, petale, petaleText;

  /// Bleu des graphiques (courbe et carte thermique des statistiques).
  final Color chart;

  /// Fond d'une case du Planning selon le temps étudié ce jour-là (niveau de `heatLevel`, 0 à 4).
  Color dayTint(int level) {
    const t = [0.0, 0.04, 0.07, 0.10, 0.13];
    final i = level.clamp(0, 4);
    return i == 0 ? panel : Color.lerp(panel, chart, t[i])!;
  }

  const GaletColors({
    required this.ground,
    required this.rail,
    required this.panel,
    required this.raised,
    required this.selected,
    required this.track,
    required this.emptyDot,
    required this.ink,
    required this.muted,
    required this.disc,
    required this.discInk,
    required this.discLabel,
    required this.braise,
    required this.petale,
    required this.petaleText,
    required this.chart,
  });

  static const GaletColors dark = GaletColors(
    ground: Color(0xFF14161D),
    rail: Color(0xFF181A22),
    panel: Color(0xFF1A1D26),
    raised: Color(0xFF232733),
    selected: Color(0xFF2C3040),
    track: Color(0xFF262A36),
    emptyDot: Color(0xFF353948),
    ink: Color(0xFFECEAF2),
    muted: Color(0xFF9EA1B3),
    disc: Color(0xFFE8E1D3),
    discInk: Color(0xFF1C1F2A),
    discLabel: Color(0xFF4A4E60),
    braise: Color(0xFFFF6A4A),
    petale: Color(0xFFE9B8CB),
    petaleText: Color(0xFFF2C6D6),
    chart: Color(0xFF8DB0F5),
  );

  static const GaletColors light = GaletColors(
    ground: Color(0xFFE4E2EA),
    rail: Color(0xFFDCD9E3),
    panel: Color(0xFFEEECF2),
    raised: Color(0xFFF8F7FA),
    selected: Color(0xFFD3D0DB),
    track: Color(0xFFD3D0DB),
    emptyDot: Color(0xFFBDB9C8),
    ink: Color(0xFF1F2538),
    muted: Color(0xFF5B5F73),
    disc: Color(0xFFF6F0E4),
    discInk: Color(0xFF1C1F2A),
    discLabel: Color(0xFF4A4E60),
    braise: Color(0xFFE24A2B),
    petale: Color(0xFFC9799A),
    petaleText: Color(0xFF9E3F66),
    chart: Color(0xFF5B7FD0),
  );

  static GaletColors of(BuildContext c) => Theme.of(c).extension<GaletColors>() ?? dark;

  List<Color> get _all => [
        ground, rail, panel, raised, selected, track, emptyDot, ink, muted,
        disc, discInk, discLabel, braise, petale, petaleText, chart, //
      ];

  @override
  GaletColors copyWith({
    Color? ground, Color? rail, Color? panel, Color? raised, Color? selected, Color? track,
    Color? emptyDot, Color? ink, Color? muted, Color? disc, Color? discInk, Color? discLabel,
    Color? braise, Color? petale, Color? petaleText, Color? chart, //
  }) =>
      GaletColors(
        ground: ground ?? this.ground,
        rail: rail ?? this.rail,
        panel: panel ?? this.panel,
        raised: raised ?? this.raised,
        selected: selected ?? this.selected,
        track: track ?? this.track,
        emptyDot: emptyDot ?? this.emptyDot,
        ink: ink ?? this.ink,
        muted: muted ?? this.muted,
        disc: disc ?? this.disc,
        discInk: discInk ?? this.discInk,
        discLabel: discLabel ?? this.discLabel,
        braise: braise ?? this.braise,
        petale: petale ?? this.petale,
        petaleText: petaleText ?? this.petaleText,
        chart: chart ?? this.chart,
      );

  @override
  GaletColors lerp(ThemeExtension<GaletColors>? other, double t) {
    if (other is! GaletColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return GaletColors(
      ground: l(ground, other.ground),
      rail: l(rail, other.rail),
      panel: l(panel, other.panel),
      raised: l(raised, other.raised),
      selected: l(selected, other.selected),
      track: l(track, other.track),
      emptyDot: l(emptyDot, other.emptyDot),
      ink: l(ink, other.ink),
      muted: l(muted, other.muted),
      disc: l(disc, other.disc),
      discInk: l(discInk, other.discInk),
      discLabel: l(discLabel, other.discLabel),
      braise: l(braise, other.braise),
      petale: l(petale, other.petale),
      petaleText: l(petaleText, other.petaleText),
      chart: l(chart, other.chart),
    );
  }

  @override
  bool operator ==(Object other) {
    if (other is! GaletColors) return false;
    final a = _all, b = other._all;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(_all);
}

/// Style des chiffres du minuteur : Fraunces (axes SOFT/WONK/opsz/wght), chiffres tabulaires.
TextStyle timerDigitsStyle(BuildContext c, {double size = 86}) => TextStyle(
      fontFamily: kDigitsFont,
      fontSize: size,
      fontWeight: FontWeight.w400,
      fontVariations: const [
        FontVariation('SOFT', 100),
        FontVariation('WONK', 0),
        FontVariation('opsz', 144),
        FontVariation('wght', 420),
      ],
      fontFeatures: tabularFigures,
      color: GaletColors.of(c).discInk,
      height: 1,
    );

/// Les 8 teintes de cours, dans l'ordre de [courseColorIndex].
const List<Color> _courseColors = [
  Color(0xFFB9A4F2),
  Color(0xFF8DB0F5),
  Color(0xFFF0B47D),
  Color(0xFF93D3AE),
  Color(0xFFE3D27A),
  Color(0xFF7FC8D6),
  Color(0xFFE9A0A0),
  Color(0xFFC7B8A0),
];

/// Couleur stable d'un cours (identique sur tous les appareils).
Color courseColor(String courseId) => _courseColors[courseColorIndex(courseId)];

/// Pastille de la couleur d'un cours, placée devant son nom (seule façon de dessiner une pastille
/// de cours dans l'interface).
Widget courseDot(String courseId, {double size = 8, Key? key}) => Container(
      key: key,
      width: size,
      height: size,
      decoration: BoxDecoration(color: courseColor(courseId), shape: BoxShape.circle),
    );

final Map<Brightness, ThemeData> _themeCache = {};

/// Thème Material 3 « Galet » pour une luminosité (mis en cache : l'interface se reconstruit à
/// chaque modification de données).
ThemeData buildTheme(Brightness brightness) =>
    _themeCache.putIfAbsent(brightness, () => _buildTheme(brightness));

ThemeData _buildTheme(Brightness brightness) {
  final g = brightness == Brightness.dark ? GaletColors.dark : GaletColors.light;
  // La braise signifie uniquement « un minuteur tourne » : elle n'est jamais la couleur primaire.
  // Le minuteur l'emploie explicitement (anneau, bouton principal, point du jour de la série).
  final scheme = ColorScheme(
    brightness: brightness,
    primary: g.ink,
    onPrimary: g.ground,
    secondary: g.petale,
    onSecondary: g.discInk,
    error: const Color(0xFFB3261E),
    onError: Colors.white,
    surface: g.ground,
    onSurface: g.ink,
    onSurfaceVariant: g.muted,
    surfaceContainerLowest: g.ground,
    surfaceContainerLow: g.panel,
    surfaceContainer: g.panel,
    surfaceContainerHigh: g.raised,
    surfaceContainerHighest: g.raised,
    secondaryContainer: g.selected,
    onSecondaryContainer: g.ink,
    outline: g.muted,
    outlineVariant: g.track,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: brightness);
  final text = base.textTheme.apply(fontFamily: kBodyFont, bodyColor: g.ink, displayColor: g.ink);
  TextStyle? title(TextStyle? s) => s?.copyWith(fontFamily: kTitleFont);
  return base.copyWith(
    scaffoldBackgroundColor: g.ground,
    visualDensity: VisualDensity.standard,
    extensions: [g],
    textTheme: text.copyWith(
      displayLarge: title(text.displayLarge)?.copyWith(fontFeatures: tabularFigures),
      displayMedium: title(text.displayMedium),
      displaySmall: title(text.displaySmall),
      headlineLarge: title(text.headlineLarge),
      headlineMedium: title(text.headlineMedium),
      headlineSmall: title(text.headlineSmall),
      titleLarge: title(text.titleLarge),
      titleMedium: title(text.titleMedium),
      titleSmall: title(text.titleSmall),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: g.panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: g.raised,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: g.raised,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: g.rail,
      indicatorColor: g.selected,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: g.rail,
      indicatorColor: g.selected,
    ),
    dividerTheme: DividerThemeData(color: g.track, space: 1, thickness: 1),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
