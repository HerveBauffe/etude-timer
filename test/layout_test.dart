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

    test('sans cartes sous 800 dp de hauteur', () {
      final layout = timerLayoutFor(const Size(904, 720), hasNote: true);
      expect(layout.cards, isFalse);
      expect(layout.note, isTrue);
      expect(layout.planets, isTrue);
      expect(layout.discSize, 420);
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
