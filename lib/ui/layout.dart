import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Appareil mobile (téléphone / tablette) : pas de souris, pas de fenêtre redimensionnable.
bool get isMobilePlatform => Platform.isAndroid || Platform.isIOS;

/// Force (tests) la branche mobile ou desktop du shell ; `null` = la plateforme réelle.
bool? debugMobileOverride;

/// Mobile pour le choix de la disposition du shell.
bool get shellIsMobile => debugMobileOverride ?? isMobilePlatform;

/// En dessous : disposition « téléphone » (barre de navigation en bas, liste des cours en feuille).
const double compactBreakpoint = 600;

/// À partir de cette largeur de fenêtre : la liste des cours reste affichée à côté du minuteur.
/// En dessous (tablette en portrait, petite fenêtre), elle s'ouvre dans une feuille modale.
const double wideBreakpoint = 900;

/// Largeur de la fenêtre entière (pas de la zone de contenu).
bool isCompactWidth(BuildContext context) =>
    MediaQuery.sizeOf(context).width < compactBreakpoint;

/// Largeur à partir de laquelle le rail de navigation latéral apparaît sur desktop.
const double railBreakpoint = 720;

/// Largeur à partir de laquelle le panneau des cours apparaît à côté du rail sur desktop.
const double desktopPanelBreakpoint = 1000;

/// Éléments de l'interface de l'écran principal visibles pour une taille donnée.
class ShellLayout {
  const ShellLayout({
    required this.bottomNav,
    required this.rail,
    required this.coursePanel,
  });

  /// Barre de navigation en bas (téléphone uniquement).
  final bool bottomNav;

  /// Rail de navigation latéral.
  final bool rail;

  /// Panneau des cours à côté de la zone de contenu.
  final bool coursePanel;

  @override
  bool operator ==(Object other) =>
      other is ShellLayout &&
      other.bottomNav == bottomNav &&
      other.rail == rail &&
      other.coursePanel == coursePanel;

  @override
  int get hashCode => Object.hash(bottomNav, rail, coursePanel);

  @override
  String toString() =>
      'ShellLayout(bottomNav: $bottomNav, rail: $rail, coursePanel: $coursePanel)';
}

/// Calcule la disposition de l'interface selon la largeur de la fenêtre.
///
/// Mobile : barre du bas sous 600 dp, rail entre 600 et 900 dp, rail et panneau à partir de 900 dp.
/// Desktop : rail à partir de 720 dp, panneau à partir de 1000 dp, jamais de barre du bas.
ShellLayout shellLayoutFor(double windowWidth, {required bool mobile}) {
  if (mobile) {
    if (windowWidth < compactBreakpoint) {
      return const ShellLayout(
        bottomNav: true,
        rail: false,
        coursePanel: false,
      );
    }
    return ShellLayout(
      bottomNav: false,
      rail: true,
      coursePanel: windowWidth >= wideBreakpoint,
    );
  }
  return ShellLayout(
    bottomNav: false,
    rail: windowWidth >= railBreakpoint,
    coursePanel: windowWidth >= desktopPanelBreakpoint,
  );
}

// Hauteurs fixes de l'écran minuteur, utilisées pour dimensionner le disque.

/// Disque maximal (dp).
const double kDiscMax = 420;

/// Disque minimal (dp), sauf si la zone est plus petite.
const double kDiscMin = 160;

/// En-tête sans repères (titre du cours et sélecteur de mode).
const double kHeaderShort = 70;

/// Hauteur d'une ligne de repère sous le titre (repère, « + repère » ou « +N »).
const double kMarkerRowHeight = 28;

/// Nombre maximal de lignes de repères dans l'en-tête avant la ligne « +N ».
const int kMaxMarkerRows = 3;

/// Hauteur de l'en-tête avec [markerLines] repères affichés : titre, au plus [kMaxMarkerRows] lignes
/// et une ligne « + repère » (ou « +N » s'il y en a davantage).
double headerHeightFor(int markerLines) =>
    kHeaderShort + kMarkerRowHeight * (math.min(markerLines, kMaxMarkerRows) + 1);

/// Hauteur des commandes (boutons) sous le disque.
const double kControlsHeight = 114;

/// Hauteur de la rangée de cartes de statistiques (cartes de 112 + marge de 16).
const double kCardsHeight = 128;

/// Part de la boîte du disque réellement occupée en hauteur : bague (rayon 178 + trait 7 sur 210,
/// à l'échelle 420) plus 3 dp de chaque côté. La mise en page ne réserve que cette hauteur ; la
/// marge restante de la boîte déborde sans rien recouvrir (planètes à ±45°, ombre).
const double kDiscFootprint = 376 / 420;

/// Espace libre au-dessus et en dessous de l'anneau du disque (l'en-tête et les repères ne le
/// touchent pas ; l'ombre portée a de l'air).
const double kDiscGap = 12;

/// Hauteur maximale de la rangée de cartes au bureau (cartes de 150 + marge de 16) : les cartes
/// grandissent de 112 à 150 avec la hauteur laissée une fois le disque à [kDiscMax].
const double kCardsMaxHeight = 166;

/// Hauteur de la rangée de cartes sur téléphone (cartes de 100 + marge de 12).
const double kCompactCardsHeight = 112;

/// Disque minimal (dp) quand la rangée de cartes est affichée (desktop) : en dessous, les cartes
/// disparaissent et le disque reprend leur place.
const double kDiscMinWithCards = 240;

/// Largeur de la colonne du minuteur (en-tête, repères, disque, commandes).
const double kTimerColumnWidth = 760;

/// Largeur maximale de la rangée des cartes sous le minuteur.
const double kCardsMaxWidth = 980;

/// Largeur de la rangée des cartes pour une zone de minuteur large de [areaWidth] : comme la colonne
/// tant que la zone est étroite, puis trois quarts de la zone (jamais toute la largeur), au plus
/// [kCardsMaxWidth].
double cardsWidthFor(double areaWidth) =>
    math.min(areaWidth, (areaWidth * 0.75).clamp(kTimerColumnWidth, kCardsMaxWidth));

/// Éléments de l'écran minuteur visibles pour une zone donnée, et taille du disque.
class TimerLayout {
  const TimerLayout({
    required this.cards,
    required this.note,
    required this.planets,
    required this.chrome,
    required this.discSize,
    required this.cardsHeight,
    double? discSpace,
  }) : discSpace = discSpace ?? discSize;

  /// Rangée de cartes de statistiques.
  final bool cards;

  /// Repères (notes de reprise) dans l'en-tête.
  final bool note;

  /// Planètes décoratives autour du disque.
  final bool planets;

  /// En-tête et commandes.
  final bool chrome;

  /// Diamètre du disque (dp), jamais plus grand que la zone.
  final double discSize;

  /// Hauteur de la rangée de cartes, marge comprise (0 sans cartes).
  final double cardsHeight;

  /// Hauteur réservée au disque dans la colonne : `discSize * kDiscFootprint + 2 * kDiscGap` avec
  /// l'en-tête et les commandes, toute la boîte sinon (disque seul, centré).
  final double discSpace;

  @override
  bool operator ==(Object other) =>
      other is TimerLayout &&
      other.cards == cards &&
      other.note == note &&
      other.planets == planets &&
      other.chrome == chrome &&
      other.discSize == discSize &&
      other.cardsHeight == cardsHeight &&
      other.discSpace == discSpace;

  @override
  int get hashCode => Object.hash(cards, note, planets, chrome, discSize, cardsHeight, discSpace);

  @override
  String toString() =>
      'TimerLayout(cards: $cards, note: $note, planets: $planets, chrome: $chrome, discSize: $discSize, cardsHeight: $cardsHeight, discSpace: $discSpace)';
}

/// Calcule les éléments visibles de l'écran minuteur et la taille du disque pour [area].
///
/// Desktop, quand la hauteur diminue : le disque rétrécit (au plus jusqu'à [kDiscMinWithCards]) en gardant
/// les cartes, puis les cartes disparaissent (jamais affichées sans la note et les planètes),
/// puis les repères et les planètes (< 660), puis le disque rétrécit, puis il reste seul (< 440).
/// [compact] (téléphone, largeur < 600) : cartes ≥ 560, repères et planètes ≥ 520, chrome ≥ 440,
/// avec la rangée de cartes plus basse du téléphone.
/// [markerLines] : nombre de repères ouverts ; l'en-tête grandit d'une ligne par repère (au plus
/// [kMaxMarkerRows]) plus la ligne « + repère » / « +N », voir [headerHeightFor].
TimerLayout timerLayoutFor(Size area, {int markerLines = 0, bool compact = false, bool markersRow = true}) {
  final w = area.width;
  final h = area.height;
  final note = h >= (compact ? 520 : 660);
  final planets = note;
  final chrome = h >= 440;
  // Sans cours choisi, la ligne « + repère » n'est pas réservée (elle serait vide).
  final header = !chrome ? 0.0 : (note && markersRow ? headerHeightFor(markerLines) : kHeaderShort);
  final baseCards = compact ? kCompactCardsHeight : kCardsHeight;
  final rest = h - header - (chrome ? kControlsHeight : 0);
  final cards = compact
      ? h >= 560
      : note && rest - kCardsHeight >= kDiscMinWithCards * kDiscFootprint + 2 * kDiscGap;
  // Au bureau, la hauteur en trop une fois le disque à son maximum fait grandir les cartes.
  final cardsHeight = !cards
      ? 0.0
      : compact
          ? baseCards
          : baseCards +
              (rest - baseCards - kDiscMax * kDiscFootprint - 2 * kDiscGap).clamp(0.0, kCardsMaxHeight - kCardsHeight);
  final available = rest - cardsHeight;
  // Avec l'en-tête et les commandes, seule la hauteur utile du disque est réservée ; seul, il est
  // centré dans la zone et garde toute sa boîte. Il ne dépasse jamais la zone, même sous kDiscMin.
  final fit = chrome ? (available - 2 * kDiscGap) / kDiscFootprint : available;
  final discSize = math
      .min(math.min(kDiscMax, w), fit)
      .clamp(math.min(math.min(kDiscMin, w), h), kDiscMax)
      .toDouble();
  return TimerLayout(
    cards: cards,
    note: note,
    planets: planets,
    chrome: chrome,
    discSize: discSize,
    cardsHeight: cardsHeight,
    discSpace: chrome ? discSize * kDiscFootprint + 2 * kDiscGap : discSize,
  );
}
