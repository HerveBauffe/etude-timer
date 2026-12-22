import 'package:flutter/material.dart';

import '../core/course_colors.dart';

/// Police embarquée de toute l'interface (assets/fonts, licence OFL).
const kAppFont = 'Onest';

ThemeMode themeModeFrom(String s) => switch (s) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };

/// Rayon des cartes, panneaux, feuilles et dialogues ; et des éléments posés dedans.
const double kCardRadius = 28;
const double kInnerRadius = 16;

/// Chiffres de même largeur (colonnes de nombres alignées).
const List<FontFeature> tabularFigures = [FontFeature.tabularFigures()];

/// Rapport de contraste WCAG entre deux couleurs.
double _contrast(Color a, Color b) {
  final l1 = a.computeLuminance(), l2 = b.computeLuminance();
  return l1 > l2 ? (l1 + 0.05) / (l2 + 0.05) : (l2 + 0.05) / (l1 + 0.05);
}

/// Jetons de couleur de l'interface : couleurs « Galet » ([dark], [light]) sur ordinateur, couleurs
/// du fond d'écran sur Android 12+ ([GaletColors.fromScheme]). Voir
/// docs/superpowers/specs/2026-12-22-kalimory-restyle-design.md.
class GaletColors extends ThemeExtension<GaletColors> {
  final Color ground, rail, panel, raised, selected, track, emptyDot, ink, muted;

  /// Bloc de travail en cours (anneau, bouton principal), et texte posé dessus.
  final Color braise, onBraise;

  /// Pause (anneau, bouton principal, examens) ; [petaleText] : la même idée en texte.
  final Color petale, onPetale, petaleText;

  /// Bloc de travail dont l'objectif est dépassé.
  final Color overtime, onOvertime;

  /// Choix sélectionné (segments, jour choisi).
  final Color accent, onAccent;

  /// Carte mise en avant (révision du jour).
  final Color highlight, onHighlight;

  /// Contour discret (boutons, cases vides) : [emptyDot].
  Color get outline => emptyDot;

  /// Couleur des graphiques (courbe et carte thermique des statistiques).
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
    required this.braise,
    required this.onBraise,
    required this.petale,
    required this.onPetale,
    required this.petaleText,
    required this.overtime,
    required this.onOvertime,
    required this.accent,
    required this.onAccent,
    required this.highlight,
    required this.onHighlight,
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
    braise: Color(0xFFFF6A4A),
    onBraise: Color(0xFF1C1F2A),
    petale: Color(0xFFE9B8CB),
    onPetale: Color(0xFF1C1F2A),
    petaleText: Color(0xFFF2C6D6),
    overtime: Color(0xFFFF6A4A),
    onOvertime: Color(0xFF1C1F2A),
    accent: Color(0xFFECEAF2),
    onAccent: Color(0xFF14161D),
    highlight: Color(0xFF2C3040),
    onHighlight: Color(0xFFECEAF2),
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
    braise: Color(0xFFE24A2B),
    onBraise: Color(0xFF0D0E14),
    petale: Color(0xFFC9799A),
    onPetale: Color(0xFF1C1F2A),
    petaleText: Color(0xFF9E3F66),
    overtime: Color(0xFFE24A2B),
    onOvertime: Color(0xFF0D0E14),
    accent: Color(0xFF1F2538),
    onAccent: Color(0xFFE4E2EA),
    highlight: Color(0xFFD3D0DB),
    onHighlight: Color(0xFF1F2538),
    chart: Color(0xFF5B7FD0),
  );

  /// Jetons tirés du fond d'écran (Material You) : [s] est le ColorScheme du système.
  factory GaletColors.fromScheme(ColorScheme s) => GaletColors(
        ground: s.surface,
        rail: s.surfaceContainer,
        panel: s.surfaceContainer,
        raised: s.surfaceContainerHigh,
        selected: s.secondaryContainer,
        track: s.surfaceContainerHighest,
        emptyDot: s.surfaceContainerHighest,
        ink: s.onSurface,
        muted: s.onSurfaceVariant,
        braise: s.primary,
        onBraise: s.onPrimary,
        petale: s.tertiary,
        onPetale: s.onTertiary,
        petaleText: s.tertiary,
        overtime: s.tertiary,
        onOvertime: s.onTertiary,
        accent: s.primary,
        onAccent: s.onPrimary,
        highlight: s.primaryContainer,
        onHighlight: s.onPrimaryContainer,
        chart: s.primary,
      );

  static final Map<(int, Color), Color> _fills = {};

  /// Couleur d'un cours pour une barre ou un anneau : foncée en thème clair jusqu'à 3:1 sur [track]
  /// (les teintes pâles y disparaîtraient) ; les pastilles gardent [courseColor].
  Color courseFill(String courseId) {
    final base = courseColor(courseId);
    if (ground.computeLuminance() < 0.5) return base;
    return _fills.putIfAbsent((courseColorIndex(courseId), track), () {
      var hsl = HSLColor.fromColor(base);
      while (hsl.lightness > 0.1 && _contrast(hsl.toColor(), track) < 3) {
        hsl = hsl.withLightness(hsl.lightness - 0.02);
      }
      return hsl.toColor();
    });
  }

  /// [c] si un texte de cette couleur se lit sur le fond (4,5:1), sinon l'encre.
  Color readable(Color c) => _contrast(c, ground) >= 4.5 ? c : ink;

  static GaletColors of(BuildContext c) => Theme.of(c).extension<GaletColors>() ?? dark;

  List<Color> get _all => [
        ground, rail, panel, raised, selected, track, emptyDot, ink, muted,
        braise, onBraise, petale, onPetale, petaleText, overtime, onOvertime,
        accent, onAccent, highlight, onHighlight, chart, //
      ];

  @override
  GaletColors copyWith({
    Color? ground, Color? rail, Color? panel, Color? raised, Color? selected, Color? track,
    Color? emptyDot, Color? ink, Color? muted, Color? braise, Color? onBraise,
    Color? petale, Color? onPetale, Color? petaleText, Color? overtime, Color? onOvertime,
    Color? accent, Color? onAccent, Color? highlight, Color? onHighlight, Color? chart, //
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
        braise: braise ?? this.braise,
        onBraise: onBraise ?? this.onBraise,
        petale: petale ?? this.petale,
        onPetale: onPetale ?? this.onPetale,
        petaleText: petaleText ?? this.petaleText,
        overtime: overtime ?? this.overtime,
        onOvertime: onOvertime ?? this.onOvertime,
        accent: accent ?? this.accent,
        onAccent: onAccent ?? this.onAccent,
        highlight: highlight ?? this.highlight,
        onHighlight: onHighlight ?? this.onHighlight,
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
      braise: l(braise, other.braise),
      onBraise: l(onBraise, other.onBraise),
      petale: l(petale, other.petale),
      onPetale: l(onPetale, other.onPetale),
      petaleText: l(petaleText, other.petaleText),
      overtime: l(overtime, other.overtime),
      onOvertime: l(onOvertime, other.onOvertime),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      highlight: l(highlight, other.highlight),
      onHighlight: l(onHighlight, other.onHighlight),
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

/// Style des chiffres du minuteur : Onest très gras, serré.
TextStyle timerDigitsStyle(BuildContext c, {double size = 86}) => TextStyle(
      fontFamily: kAppFont,
      fontSize: size,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.03 * size,
      color: GaletColors.of(c).ink,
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

/// Un thème par luminosité, avec le ColorScheme du fond d'écran dont il vient (null : Galet).
final Map<Brightness, (ColorScheme?, ThemeData)> _themeCache = {};

/// Thème Material 3 pour une luminosité : couleurs Galet, ou celles du fond d'écran ([wallpaper],
/// Android 12+). Mis en cache : l'interface se reconstruit à chaque modification de données.
ThemeData buildTheme(Brightness brightness, {ColorScheme? wallpaper}) {
  final cached = _themeCache[brightness];
  if (cached != null && cached.$1 == wallpaper) return cached.$2;
  final theme = _buildTheme(brightness, wallpaper);
  _themeCache[brightness] = (wallpaper, theme);
  return theme;
}

/// ColorScheme des couleurs Galet. La braise signifie uniquement « un minuteur tourne » : elle n'est
/// jamais la couleur primaire ; le minuteur l'emploie explicitement (anneau, bouton principal).
ColorScheme _galetScheme(Brightness brightness, GaletColors g) => ColorScheme(
      brightness: brightness,
      primary: g.ink,
      onPrimary: g.ground,
      secondary: g.petale,
      onSecondary: g.onPetale,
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

ThemeData _buildTheme(Brightness brightness, ColorScheme? wallpaper) {
  final g = wallpaper != null
      ? GaletColors.fromScheme(wallpaper)
      : brightness == Brightness.dark
          ? GaletColors.dark
          : GaletColors.light;
  final scheme = wallpaper ?? _galetScheme(brightness, g);
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: brightness, fontFamily: kAppFont);
  final text = base.textTheme.apply(fontFamily: kAppFont, bodyColor: g.ink, displayColor: g.ink);
  // Titres larges et gras ; le corps garde ses graisses.
  TextStyle? title(TextStyle? s, FontWeight w) => s?.copyWith(fontWeight: w, letterSpacing: -0.01 * (s.fontSize ?? 16));
  const label = TextStyle(fontFamily: kAppFont, fontSize: 15, fontWeight: FontWeight.w600);
  const buttonSize = Size(48, 44);
  final fields = InputDecorationTheme(
    filled: true,
    fillColor: g.raised,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(kInnerRadius), borderSide: BorderSide.none),
  );
  return base.copyWith(
    scaffoldBackgroundColor: g.ground,
    visualDensity: VisualDensity.standard,
    extensions: [g],
    textTheme: text.copyWith(
      displayLarge: title(text.displayLarge, FontWeight.w800),
      displayMedium: title(text.displayMedium, FontWeight.w800),
      displaySmall: title(text.displaySmall, FontWeight.w800),
      headlineLarge: title(text.headlineLarge, FontWeight.w800),
      headlineMedium: title(text.headlineMedium, FontWeight.w800)?.copyWith(fontSize: 34, height: 1.15),
      headlineSmall: title(text.headlineSmall, FontWeight.w800),
      titleLarge: title(text.titleLarge, FontWeight.w700),
      titleMedium: title(text.titleMedium, FontWeight.w700)?.copyWith(fontSize: 18),
      titleSmall: title(text.titleSmall, FontWeight.w600)?.copyWith(fontSize: 15),
      labelSmall: text.labelSmall?.copyWith(fontSize: 12),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: g.panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kCardRadius)),
    ),
    filledButtonTheme:
        FilledButtonThemeData(style: FilledButton.styleFrom(textStyle: label, minimumSize: buttonSize)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        textStyle: label,
        minimumSize: buttonSize,
        foregroundColor: g.ink,
        side: BorderSide(color: g.outline, width: 1.5),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(textStyle: label)),
    dialogTheme: DialogThemeData(
      backgroundColor: g.raised,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kCardRadius)),
    ),
    // Menus ⋯ : même fond et mêmes arrondis que les autres éléments posés sur une carte.
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(g.raised),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(kInnerRadius))),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: g.raised,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kInnerRadius)),
    ),
    inputDecorationTheme: fields,
    dropdownMenuTheme: DropdownMenuThemeData(inputDecorationTheme: fields),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kCardRadius)),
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kInnerRadius)),
    ),
  );
}
