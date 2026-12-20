import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:etude_timer/ui/theme.dart';

void main() {
  test('thème sombre Galet', () {
    final t = buildTheme(Brightness.dark);
    expect(t.extension<GaletColors>(), GaletColors.dark);
    expect(t.scaffoldBackgroundColor, const Color(0xFF14161D));
    expect(t.textTheme.bodyMedium!.fontFamily, kBodyFont);
    expect(t.textTheme.headlineSmall!.fontFamily, kTitleFont);
  });

  test('thème clair Galet', () {
    final t = buildTheme(Brightness.light);
    expect(t.extension<GaletColors>(), GaletColors.light);
    expect(t.scaffoldBackgroundColor, const Color(0xFFE4E2EA));
    expect(t.textTheme.bodyMedium!.fontFamily, kBodyFont);
    expect(t.textTheme.headlineSmall!.fontFamily, kTitleFont);
  });

  test('lerp à 0 rend la couleur de départ', () {
    expect(GaletColors.dark.lerp(GaletColors.light, 0), GaletColors.dark);
  });

  // La braise est réservée au minuteur en marche : la couleur primaire du thème est l'encre.
  test('primaire = encre, jamais la braise', () {
    for (final (b, g) in [(Brightness.dark, GaletColors.dark), (Brightness.light, GaletColors.light)]) {
      final s = buildTheme(b).colorScheme;
      expect(s.primary, g.ink);
      expect(s.onPrimary, g.ground);
      expect(s.secondary, g.petale);
      expect(s.primary, isNot(g.braise));
      // Contraste WCAG AA (≥ 4,5:1) du texte onPrimary sur primary.
      final l1 = s.primary.computeLuminance(), l2 = s.onPrimary.computeLuminance();
      final ratio = (l1 > l2 ? (l1 + 0.05) / (l2 + 0.05) : (l2 + 0.05) / (l1 + 0.05));
      expect(ratio, greaterThanOrEqualTo(4.5), reason: '$b');
    }
  });

  test('courseDot : couleur du cours, taille et clé', () {
    const k = ValueKey('dot');
    final dot = courseDot('abc', size: 12, key: k) as Container;
    expect(dot.key, k);
    expect((dot.decoration as BoxDecoration).color, courseColor('abc'));
    expect((dot.decoration as BoxDecoration).shape, BoxShape.circle);
    expect(dot.constraints, const BoxConstraints.tightFor(width: 12, height: 12));
  });

  // Disque crème : moins lumineux que le blanc, teinte chaude, texte toujours lisible.
  test('disque crème, lisible', () {
    double ratio(Color a, Color b) {
      final l1 = a.computeLuminance(), l2 = b.computeLuminance();
      return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
    }

    for (final g in [GaletColors.dark, GaletColors.light]) {
      expect(g.disc, isNot(const Color(0xFFFFFFFF)));
      expect(g.disc.r, greaterThan(g.disc.b)); // chaud
      expect(ratio(g.disc, g.discInk), greaterThanOrEqualTo(7));
      expect(ratio(g.disc, g.discLabel), greaterThanOrEqualTo(4.5));
    }
    expect(GaletColors.dark.disc.computeLuminance(), lessThan(0.8));
  });

  test('dayTint : niveau 0 = panel, niveaux distincts', () {
    for (final g in [GaletColors.dark, GaletColors.light]) {
      expect(g.dayTint(0), g.panel);
      expect(g.dayTint(4), isNot(g.dayTint(1)));
      expect(g.dayTint(1), isNot(g.panel));
    }
  });
}
