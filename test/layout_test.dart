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

  group('timerLayoutFor', () {
    test('grande zone : tout est affiché, disque au maximum', () {
      expect(
        timerLayoutFor(const Size(904, 860), hasNote: true),
        const TimerLayout(
          cards: true,
          note: true,
          planets: true,
          chrome: true,
          discSize: 420,
        ),
      );
    });

    test('fenêtre par défaut (zone 904×736) : cartes affichées, disque réduit', () {
      final layout = timerLayoutFor(const Size(904, 736), hasNote: true);
      expect(layout.cards, isTrue);
      expect(layout.note, isTrue);
      expect(layout.discSize, 736 - kHeaderTall - kControlsHeight - kCardsHeight);
    });

    test('cartes jusqu\'à 660 dp : le disque descend à 268, au-dessus du minimum de 240', () {
      final at = timerLayoutFor(const Size(904, 660), hasNote: true);
      expect(at.cards, isTrue);
      expect(at.discSize, 660 - kHeaderTall - kControlsHeight - kCardsHeight);
      expect(at.discSize, greaterThanOrEqualTo(kDiscMinWithCards));
      expect(timerLayoutFor(const Size(904, 659), hasNote: true).cards, isFalse);
    });

    test('fenêtre par défaut sous GNOME (zone 904×666) : cartes affichées', () {
      expect(timerLayoutFor(const Size(904, 666), hasNote: true).cards, isTrue);
    });

    test('sans note, cartes jamais affichées sans les planètes', () {
      final layout = timerLayoutFor(const Size(904, 640), hasNote: false);
      expect(layout.cards, isFalse);
      expect(layout.planets, isFalse);
    });

    test('sans note ni planètes sous 660 dp, disque borné par la hauteur', () {
      final layout = timerLayoutFor(const Size(904, 600), hasNote: true);
      expect(layout.note, isFalse);
      expect(layout.planets, isFalse);
      expect(layout.chrome, isTrue);
      expect(layout.discSize, 416);
    });

    test('hauteur réduite : disque plus petit', () {
      expect(timerLayoutFor(const Size(904, 480), hasNote: true).discSize, 296);
    });

    test('sans chrome sous 440 dp de hauteur', () {
      final layout = timerLayoutFor(const Size(388, 388), hasNote: true);
      expect(layout.chrome, isFalse);
      expect(layout.discSize, 388);
    });

    test('largeur contraignante : disque borné par la largeur', () {
      final layout = timerLayoutFor(const Size(240, 600), hasNote: false);
      expect(layout.note, isFalse);
      expect(layout.discSize, 240);
    });

    test('sans chrome pour une zone basse', () {
      final layout = timerLayoutFor(const Size(904, 300), hasNote: true);
      expect(layout.chrome, isFalse);
      expect(layout.discSize, 300);
    });

    test('le disque ne dépasse jamais la zone', () {
      expect(timerLayoutFor(const Size(300, 150), hasNote: true).discSize, 150);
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
        timerLayoutFor(Size(compact ? 390 : 904, h), hasNote: true, compact: compact);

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
      final l = timerLayoutFor(const Size(390, 600), hasNote: true, compact: true);
      expect(l.cards, isTrue);
      expect(l.note, isTrue);
      expect(l.chrome, isTrue);
      // 600 − en-tête avec note (150) − commandes (114) − cartes compactes (112) = 224.
      expect(l.discSize, 600 - kHeaderTall - kControlsHeight - kCompactCardsHeight);
    });

    test('390×540 : pas de cartes, note affichée', () {
      final l = timerLayoutFor(const Size(390, 540), hasNote: true, compact: true);
      expect(l.cards, isFalse);
      expect(l.note, isTrue);
      expect(l.discSize, 540 - kHeaderTall - kControlsHeight);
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
      );
      const b = TimerLayout(
        cards: true,
        note: false,
        planets: false,
        chrome: true,
        discSize: 200,
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.toString(), contains('discSize: 200.0'));
    });
  });
}
