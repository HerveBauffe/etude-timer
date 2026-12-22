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

/// Vrai si la barre du haut du téléphone affiche déjà le titre de la vue.
bool hasPhoneTopBar(BuildContext context) =>
    shellLayoutFor(MediaQuery.sizeOf(context).width, mobile: shellIsMobile).bottomNav;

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

// Hauteurs fixes de l'écran minuteur, utilisées pour dimensionner l'anneau.

/// Anneau maximal (dp).
const double kRingMax = 376;

/// Anneau minimal (dp), sauf si la zone est plus petite.
const double kRingMin = 144;

/// Anneau minimal (dp) quand la rangée de cartes est affichée (bureau) : en dessous, les cartes
/// disparaissent et l'anneau reprend leur place.
const double kRingMinWithCards = 208;

/// Espace libre au-dessus et en dessous de l'anneau.
const double kRingGap = 8;

/// En-tête sans repères (titre du cours et choix du mode).
const double kHeaderShort = 70;

/// En-tête du téléphone : le choix du mode seul (le cours est dans la barre du haut).
const double kHeaderPhone = 54;

/// Hauteur d'une ligne de repère sous le titre (repère, « + repère » ou « +N »).
const double kMarkerRowHeight = 28;

/// Nombre maximal de lignes de repères dans l'en-tête avant la ligne « +N ».
const int kMaxMarkerRows = 3;

/// Hauteur ajoutée à l'en-tête par [markerLines] repères : au plus [kMaxMarkerRows] lignes et une
/// ligne « + repère » (ou « +N » s'il y en a davantage).
double markersHeightFor(int markerLines) => kMarkerRowHeight * (math.min(markerLines, kMaxMarkerRows) + 1);

/// Hauteur de la ligne « 14:05 → 14:30 » sous l'anneau.
const double kTimesHeight = 26;

/// Hauteur des commandes sous l'anneau : barres du cycle et pilule de boutons.
const double kControlsHeight = 100;

/// Hauteur de la rangée de cartes de statistiques (cartes de 112 + marge de 16).
const double kCardsHeight = 128;

/// Hauteur maximale de la rangée de cartes au bureau (cartes de 150 + marge de 16) : les cartes
/// grandissent de 112 à 150 avec la hauteur laissée une fois l'anneau à [kRingMax].
const double kCardsMaxHeight = 166;

/// Hauteur de la rangée de cartes sur téléphone (cartes de 104 + marge de 12).
const double kCompactCardsHeight = 116;

/// Largeur de la colonne du minuteur (en-tête, repères, disque, commandes).
const double kTimerColumnWidth = 760;

/// Largeur maximale de la rangée des cartes sous le minuteur.
const double kCardsMaxWidth = 980;

/// Largeur de la rangée des cartes pour une zone de minuteur large de [areaWidth] : comme la colonne
/// tant que la zone est étroite, puis trois quarts de la zone (jamais toute la largeur), au plus
/// [kCardsMaxWidth].
double cardsWidthFor(double areaWidth) =>
    math.min(areaWidth, (areaWidth * 0.75).clamp(kTimerColumnWidth, kCardsMaxWidth));

/// Éléments de l'écran minuteur visibles pour une zone donnée, et taille de l'anneau.
class TimerLayout {
  const TimerLayout({
    required this.cards,
    required this.note,
    required this.times,
    required this.chrome,
    required this.ringSize,
    required this.cardsHeight,
    double? ringSpace,
  }) : ringSpace = ringSpace ?? ringSize;

  /// Rangée de cartes de statistiques.
  final bool cards;

  /// Repères (notes de reprise) dans l'en-tête.
  final bool note;

  /// Ligne des heures (début → fin) sous l'anneau.
  final bool times;

  /// En-tête et commandes.
  final bool chrome;

  /// Diamètre de l'anneau (dp), jamais plus grand que la zone.
  final double ringSize;

  /// Hauteur de la rangée de cartes, marge comprise (0 sans cartes).
  final double cardsHeight;

  /// Hauteur réservée à l'anneau dans la colonne, espace [kRingGap] compris ; l'anneau seul n'en a pas.
  final double ringSpace;

  @override
  bool operator ==(Object other) =>
      other is TimerLayout &&
      other.cards == cards &&
      other.note == note &&
      other.times == times &&
      other.chrome == chrome &&
      other.ringSize == ringSize &&
      other.cardsHeight == cardsHeight &&
      other.ringSpace == ringSpace;

  @override
  int get hashCode => Object.hash(cards, note, times, chrome, ringSize, cardsHeight, ringSpace);

  @override
  String toString() =>
      'TimerLayout(cards: $cards, note: $note, times: $times, chrome: $chrome, ringSize: $ringSize, cardsHeight: $cardsHeight, ringSpace: $ringSpace)';
}

/// Calcule les éléments visibles de l'écran minuteur et la taille de l'anneau pour [area].
///
/// Desktop, quand la hauteur diminue : l'anneau rétrécit (au plus jusqu'à [kRingMinWithCards]) en
/// gardant les cartes, puis les cartes disparaissent (jamais affichées sans les repères et les
/// heures), puis les repères et les heures (< 660), puis l'anneau rétrécit, puis il reste seul (< 440).
/// [compact] (téléphone, largeur < 600) : cartes ≥ 560, repères et heures ≥ 520, chrome ≥ 440,
/// avec la rangée de cartes plus basse du téléphone.
/// [markerLines] : nombre de repères ouverts, voir [markersHeightFor]. [header] : hauteur de
/// l'en-tête sans eux ([kHeaderShort] ou [kHeaderPhone]).
TimerLayout timerLayoutFor(Size area,
    {int markerLines = 0, bool compact = false, bool markersRow = true, double header = kHeaderShort}) {
  final w = area.width;
  final h = area.height;
  final note = h >= (compact ? 520 : 660);
  final chrome = h >= 440;
  // Sans cours choisi, la ligne « + repère » n'est pas réservée (elle serait vide).
  final top = !chrome ? 0.0 : header + (note && markersRow ? markersHeightFor(markerLines) : 0);
  final rest = h - top - (chrome ? kControlsHeight : 0) - (note ? kTimesHeight : 0);
  final cards = compact ? h >= 560 : note && rest - kCardsHeight >= kRingMinWithCards + 2 * kRingGap;
  // Au bureau, la hauteur en trop une fois l'anneau à son maximum fait grandir les cartes.
  final cardsHeight = !cards
      ? 0.0
      : compact
          ? kCompactCardsHeight
          : kCardsHeight +
              (rest - kCardsHeight - kRingMax - 2 * kRingGap).clamp(0.0, kCardsMaxHeight - kCardsHeight);
  final available = rest - cardsHeight;
  // L'anneau ne dépasse jamais la zone, même sous kRingMin.
  final fit = chrome ? available - 2 * kRingGap : available;
  final ringSize = math
      .min(math.min(kRingMax, w), fit)
      .clamp(math.min(math.min(kRingMin, w), h), kRingMax)
      .toDouble();
  return TimerLayout(
    cards: cards,
    note: note,
    times: note,
    chrome: chrome,
    ringSize: ringSize,
    cardsHeight: cardsHeight,
    ringSpace: chrome ? ringSize + 2 * kRingGap : ringSize,
  );
}
