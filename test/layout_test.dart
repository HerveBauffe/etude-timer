import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:etude_timer/ui/layout.dart';

void main() {
  group('shellLayoutFor', () {
    test('desktop : rail et panneau à partir de 1000 dp', () {
      expect(
        shellLayoutFor(1280, mobile: false),
        const ShellLayout(bottomNav: false, rail: true, coursePanel: true),
      );
    });

    test('desktop : rail seul entre 720 et 1000 dp', () {
      expect(
        shellLayoutFor(900, mobile: false),
        const ShellLayout(bottomNav: false, rail: true, coursePanel: false),
      );
    });

    test('desktop : aucun rail sous 720 dp (bouton tiroir)', () {
      expect(
        shellLayoutFor(700, mobile: false),
        const ShellLayout(bottomNav: false, rail: false, coursePanel: false),
      );
    });

    test('mobile : barre de navigation seule sous 600 dp', () {
      expect(
        shellLayoutFor(500, mobile: true),
        const ShellLayout(bottomNav: true, rail: false, coursePanel: false),
      );
    });

    test('mobile : rail seul entre 600 et 900 dp', () {
      expect(
        shellLayoutFor(700, mobile: true),
        const ShellLayout(bottomNav: false, rail: true, coursePanel: false),
      );
    });

    test('mobile : rail et panneau à partir de 900 dp', () {
      expect(
        shellLayoutFor(900, mobile: true),
        const ShellLayout(bottomNav: false, rail: true, coursePanel: true),
      );
    });
  });

  // En-tête avec un repère : rangée de titre + 1 ligne + « + repère ».
  const hdr1 = kHeaderShort + kMarkerRowHeight * 2;

  group('timerLayoutFor', () {
    test('grande zone : tout est affiché, disque au maximum', () {
      expect(
        timerLayoutFor(const Size(904, 860), markerLines: 1),
        const TimerLayout(
          cards: true,
          note: true,
          planets: true,
          chrome: true,
          discSize: 420,
          cardsHeight: kCardsMaxHeight,
          discSpace: kDiscMax * kDiscFootprint + 2 * kDiscGap,
        ),
      );
    });

    test('fenêtre par défaut (zone 904×736) : cartes affichées, disque réduit', () {
      final layout = timerLayoutFor(const Size(904, 736), markerLines: 1);
      expect(layout.cards, isTrue);
      expect(layout.note, isTrue);
      expect(layout.discSize, (736 - hdr1 - kControlsHeight - kCardsHeight - 2 * kDiscGap) / kDiscFootprint);
    });

    test('cartes jusqu\'à 660 dp : le disque descend à 292 (un repère), au-dessus du minimum de 240', () {
      final at = timerLayoutFor(const Size(904, 660), markerLines: 1);
      expect(at.cards, isTrue);
      expect(at.discSize, (660 - hdr1 - kControlsHeight - kCardsHeight - 2 * kDiscGap) / kDiscFootprint);
      expect(at.discSize, greaterThanOrEqualTo(kDiscMinWithCards));
      expect(timerLayoutFor(const Size(904, 659), markerLines: 1).cards, isFalse);
    });

    test('fenêtre par défaut sous GNOME (zone 904×666) : cartes affichées', () {
      expect(timerLayoutFor(const Size(904, 666), markerLines: 1).cards, isTrue);
    });

    test('sans note, cartes jamais affichées sans les planètes', () {
      final layout = timerLayoutFor(const Size(904, 640), markerLines: 0);
      expect(layout.cards, isFalse);
      expect(layout.planets, isFalse);
    });

    test('sans note ni planètes sous 660 dp, disque borné par la hauteur', () {
      final layout = timerLayoutFor(const Size(904, 600), markerLines: 1);
      expect(layout.note, isFalse);
      expect(layout.planets, isFalse);
      expect(layout.chrome, isTrue);
      expect(layout.discSize, kDiscMax); // 416 dp réservés suffisent au disque de 420
    });

    test('hauteur réduite : disque plus petit', () {
      expect(timerLayoutFor(const Size(904, 480), markerLines: 1).discSize, (296 - 2 * kDiscGap) / kDiscFootprint);
    });

    test('sans chrome sous 440 dp de hauteur', () {
      final layout = timerLayoutFor(const Size(388, 388), markerLines: 1);
      expect(layout.chrome, isFalse);
      expect(layout.discSize, 388);
    });

    test('largeur contraignante : disque borné par la largeur', () {
      final layout = timerLayoutFor(const Size(240, 600), markerLines: 0);
      expect(layout.note, isFalse);
      expect(layout.discSize, 240);
    });

    test('sans chrome pour une zone basse', () {
      final layout = timerLayoutFor(const Size(904, 300), markerLines: 1);
      expect(layout.chrome, isFalse);
      expect(layout.discSize, 300);
    });

    test('le disque ne dépasse jamais la zone', () {
      expect(timerLayoutFor(const Size(300, 150), markerLines: 1).discSize, 150);
    });
  });

  group('repères dans l\'en-tête', () {
    test('kMarkerRowHeight vaut 28', () {
      expect(kMarkerRowHeight, 28);
    });

    test('l\'en-tête grandit avec le nombre de repères (+1 ligne « + repère » ou « +N »)', () {
      const size = Size(904, 900);
      double disc(int n) => timerLayoutFor(size, markerLines: n).discSize;
      // Zone haute : le disque est au maximum, on mesure via une zone qui le contraint.
      const tight = Size(904, 700);
      double tightDisc(int n) => timerLayoutFor(tight, markerLines: n).discSize;
      expect(disc(0), kDiscMax);
      expect(tightDisc(0), (700 - (kHeaderShort + kMarkerRowHeight) - kControlsHeight - kCardsHeight - 2 * kDiscGap) / kDiscFootprint);
      expect(tightDisc(1), (700 - (kHeaderShort + 2 * kMarkerRowHeight) - kControlsHeight - kCardsHeight - 2 * kDiscGap) / kDiscFootprint);
      expect(tightDisc(3), (700 - (kHeaderShort + 4 * kMarkerRowHeight) - kControlsHeight - kCardsHeight - 2 * kDiscGap) / kDiscFootprint);
    });

    test('au-delà de 3 repères, l\'en-tête ne grandit plus', () {
      const size = Size(904, 700);
      expect(timerLayoutFor(size, markerLines: 5), timerLayoutFor(size, markerLines: 3));
      expect(timerLayoutFor(size, markerLines: 3).discSize, isNot(timerLayoutFor(size, markerLines: 2).discSize));
    });

    test('sans note (zone basse), l\'en-tête reste court quel que soit le nombre de repères', () {
      const size = Size(904, 600);
      expect(timerLayoutFor(size, markerLines: 3).note, isFalse);
      expect(timerLayoutFor(size, markerLines: 3).discSize, kDiscMax);
    });

    test('fenêtre par défaut (zone 904×736) avec 3 repères : cartes affichées', () {
      final l = timerLayoutFor(const Size(904, 736), markerLines: 3);
      expect(l.cards, isTrue);
      expect(l.discSize, greaterThanOrEqualTo(kDiscMinWithCards));
    });
  });

  group('seuils exacts', () {
    test('shell desktop : rail à 720, panneau à 1000', () {
      expect(shellLayoutFor(719, mobile: false).rail, isFalse);
      expect(shellLayoutFor(720, mobile: false).rail, isTrue);
      expect(shellLayoutFor(999, mobile: false).coursePanel, isFalse);
      expect(shellLayoutFor(1000, mobile: false).coursePanel, isTrue);
    });

    test('shell mobile : barre du bas sous 600, panneau à 900', () {
      expect(shellLayoutFor(599, mobile: true).bottomNav, isTrue);
      expect(shellLayoutFor(600, mobile: true).bottomNav, isFalse);
      expect(shellLayoutFor(600, mobile: true).rail, isTrue);
      expect(shellLayoutFor(899, mobile: true).coursePanel, isFalse);
      expect(shellLayoutFor(900, mobile: true).coursePanel, isTrue);
    });

    TimerLayout at(double h, {bool compact = false}) =>
        timerLayoutFor(Size(compact ? 390 : 904, h), markerLines: 1, compact: compact);

    test('minuteur desktop : cartes et note 660, chrome 440', () {
      expect(at(659).cards, isFalse);
      expect(at(660).cards, isTrue);
      expect(at(659).note, isFalse);
      expect(at(659).planets, isFalse);
      expect(at(660).note, isTrue);
      expect(at(660).planets, isTrue);
      expect(at(439).chrome, isFalse);
      expect(at(440).chrome, isTrue);
    });

    test('minuteur téléphone : cartes 560, note 520, chrome 440', () {
      expect(at(559, compact: true).cards, isFalse);
      expect(at(560, compact: true).cards, isTrue);
      expect(at(519, compact: true).note, isFalse);
      expect(at(519, compact: true).planets, isFalse);
      expect(at(520, compact: true).note, isTrue);
      expect(at(520, compact: true).planets, isTrue);
      expect(at(439, compact: true).chrome, isFalse);
      expect(at(440, compact: true).chrome, isTrue);
    });
  });

  group('timerLayoutFor téléphone', () {
    test('390×600 : cartes affichées, disque réduit par les cartes compactes', () {
      final l = timerLayoutFor(const Size(390, 600), markerLines: 1, compact: true);
      expect(l.cards, isTrue);
      expect(l.note, isTrue);
      expect(l.chrome, isTrue);
      // 600 − en-tête avec un repère (126) − commandes (114) − cartes compactes (112) = 224.
      expect(l.discSize, (600 - hdr1 - kControlsHeight - kCompactCardsHeight - 2 * kDiscGap) / kDiscFootprint);
    });

    test('390×540 : pas de cartes, note affichée', () {
      final l = timerLayoutFor(const Size(390, 540), markerLines: 1, compact: true);
      expect(l.cards, isFalse);
      expect(l.note, isTrue);
      expect(l.discSize, (540 - hdr1 - kControlsHeight - 2 * kDiscGap) / kDiscFootprint);
    });
  });

  group('égalité et affichage', () {
    test('ShellLayout : égalité par valeur', () {
      const a = ShellLayout(bottomNav: false, rail: true, coursePanel: true);
      const b = ShellLayout(bottomNav: false, rail: true, coursePanel: true);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.toString(), contains('rail: true'));
    });

    test('TimerLayout : égalité par valeur', () {
      const a = TimerLayout(
        cards: true,
        note: false,
        planets: false,
        chrome: true,
        discSize: 200,
        cardsHeight: kCardsHeight,
      );
      const b = TimerLayout(
        cards: true,
        note: false,
        planets: false,
        chrome: true,
        discSize: 200,
        cardsHeight: kCardsHeight,
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.toString(), contains('discSize: 200.0'));
      expect(a.toString(), contains('cardsHeight: 128.0'));
    });
  });

  group('hauteur des cartes', () {
    test('fenêtre par défaut : cartes à 112 (rangée de 128)', () {
      expect(timerLayoutFor(const Size(904, 736), markerLines: 1).cardsHeight, kCardsHeight);
    });

    test('fenêtre haute : les cartes grandissent une fois le disque à 420', () {
      const h = hdr1 + kControlsHeight + kDiscMax * kDiscFootprint + 2 * kDiscGap + kCardsHeight + 20;
      final l = timerLayoutFor(const Size(904, h), markerLines: 1);
      expect(l.cardsHeight, kCardsHeight + 20);
      expect(l.discSize, kDiscMax);
      final big = timerLayoutFor(const Size(904, 1200), markerLines: 1);
      expect(big.cardsHeight, kCardsMaxHeight);
      expect(big.discSize, kDiscMax);
    });

    test('3 repères, 904 × 666 : cartes toujours affichées, à 112', () {
      final l = timerLayoutFor(const Size(904, 666), markerLines: 3);
      expect(l.cards, isTrue);
      expect(l.cardsHeight, kCardsHeight);
    });

    test('téléphone : hauteur fixe', () {
      expect(timerLayoutFor(const Size(400, 800), compact: true).cardsHeight, kCompactCardsHeight);
    });

    test('sans cartes : 0', () {
      expect(timerLayoutFor(const Size(904, 500)).cardsHeight, 0);
    });
  });

  group('place gagnée autour du disque', () {
    test('fenêtre par défaut : disque plus grand qu\'avant', () {
      final l = timerLayoutFor(const Size(904, 736), markerLines: 1);
      expect(l.discSize, greaterThan(736 - hdr1 - kControlsHeight - kCardsHeight));
      expect(l.discSpace, closeTo(l.discSize * kDiscFootprint + 2 * kDiscGap, 1e-9));
    });

    test('sans cours : pas de ligne de repères', () {
      final without = timerLayoutFor(const Size(904, 700), markersRow: false);
      final withRow = timerLayoutFor(const Size(904, 700), markerLines: 0);
      expect(without.discSize, greaterThan(withRow.discSize));
    });

    test('3 repères, 904 × 666 : cartes affichées, disque ≥ 205', () {
      final l = timerLayoutFor(const Size(904, 666), markerLines: 3);
      expect(l.cards, isTrue);
      expect(l.discSize, greaterThanOrEqualTo(205));
    });

    test('sans chrome : le disque seul garde toute la zone', () {
      final l = timerLayoutFor(const Size(388, 388), markerLines: 1);
      expect(l.discSpace, 388);
    });
  });

  group('largeur des cartes', () {
    test('zone étroite : toute la largeur, comme la colonne du minuteur', () {
      expect(cardsWidthFor(690), 690);
      expect(cardsWidthFor(760), 760);
    });
    test('zone moyenne : jamais plus étroites que la colonne (760)', () {
      expect(cardsWidthFor(900), kTimerColumnWidth);
    });
    test('zone large : trois quarts de la zone, au plus 980', () {
      expect(cardsWidthFor(1200), 900);
      expect(cardsWidthFor(1600), kCardsMaxWidth);
      expect(kCardsMaxWidth, 980);
    });
  });
}
