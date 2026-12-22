import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:etude_timer/ui/theme.dart';

void main() {
  test('thème sombre Galet', () {
    final t = buildTheme(Brightness.dark);
    expect(t.extension<GaletColors>(), GaletColors.dark);
    expect(t.scaffoldBackgroundColor, const Color(0xFF14161D));
    expect(t.textTheme.bodyMedium!.fontFamily, kAppFont);
    expect(t.textTheme.headlineSmall!.fontFamily, kAppFont);
  });

  test('thème clair Galet', () {
    final t = buildTheme(Brightness.light);
    expect(t.extension<GaletColors>(), GaletColors.light);
    expect(t.scaffoldBackgroundColor, const Color(0xFFE4E2EA));
    expect(t.textTheme.bodyMedium!.fontFamily, kAppFont);
    expect(t.textTheme.headlineSmall!.fontFamily, kAppFont);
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

  double ratio(Color a, Color b) {
    final l1 = a.computeLuminance(), l2 = b.computeLuminance();
    return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
  }

  // Deux fonds d'écran d'essai : les couleurs d'Android viennent d'un ColorScheme.
  final wallpapers = {
    for (final seed in [const Color(0xFF4A6FA5), const Color(0xFF63A002)])
      for (final b in Brightness.values) '$seed $b': ColorScheme.fromSeed(seedColor: seed, brightness: b),
  };

  test('fond d\'écran : chaque jeton suit son rôle Material', () {
    for (final s in wallpapers.values) {
      final g = GaletColors.fromScheme(s);
      expect(g.ground, s.surface);
      expect(g.panel, s.surfaceContainer);
      expect(g.raised, s.surfaceContainerHigh);
      expect(g.track, s.surfaceContainerHighest);
      expect(g.ink, s.onSurface);
      expect(g.muted, s.onSurfaceVariant);
      expect(g.braise, s.primary);
      expect(g.petale, s.tertiary);
      expect(g.overtime, s.tertiary);
      expect(g.accent, s.primary);
      expect(g.highlight, s.primaryContainer);
      expect(g.chart, s.primary);
    }
  });

  test('thème du fond d\'écran : jetons et ColorScheme du système', () {
    final s = wallpapers.values.first;
    final t = buildTheme(s.brightness, wallpaper: s);
    expect(t.extension<GaletColors>(), GaletColors.fromScheme(s));
    expect(t.colorScheme.primary, s.primary);
    expect(t.scaffoldBackgroundColor, s.surface);
    // Sans fond d'écran, retour aux couleurs Galet.
    expect(buildTheme(s.brightness).extension<GaletColors>(),
        s.brightness == Brightness.dark ? GaletColors.dark : GaletColors.light);
  });

  test('textes lisibles (4,5:1) dans tous les thèmes', () {
    final all = {
      'sombre': GaletColors.dark,
      'clair': GaletColors.light,
      for (final e in wallpapers.entries) e.key: GaletColors.fromScheme(e.value),
    };
    for (final MapEntry(key: name, value: g) in all.entries) {
      for (final (what, fg, bg) in [
        ('ink/ground', g.ink, g.ground),
        ('ink/panel', g.ink, g.panel),
        ('ink/raised', g.ink, g.raised),
        ('ink/selected', g.ink, g.selected),
        ('muted/ground', g.muted, g.ground),
        ('muted/panel', g.muted, g.panel),
        ('muted/raised', g.muted, g.raised),
        ('onBraise', g.onBraise, g.braise),
        ('onPetale', g.onPetale, g.petale),
        ('onOvertime', g.onOvertime, g.overtime),
        ('onAccent', g.onAccent, g.accent),
        ('onHighlight', g.onHighlight, g.highlight),
      ]) {
        expect(ratio(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name $what');
      }
    }
  });

  test('courseFill : barres visibles (3:1) en clair, teinte d\'origine en sombre', () {
    final ids = [for (var i = 0; i < 60; i++) 'cours-$i'];
    for (final id in ids) {
      expect(GaletColors.dark.courseFill(id), courseColor(id));
      for (final g in [GaletColors.light, GaletColors.fromScheme(wallpapers.values.first)]) {
        final light = g.ground.computeLuminance() > 0.5;
        if (light) expect(ratio(g.courseFill(id), g.track), greaterThanOrEqualTo(3));
      }
    }
  });

  test('dayTint : niveau 0 = panel, niveaux distincts', () {
    for (final g in [GaletColors.dark, GaletColors.light]) {
      expect(g.dayTint(0), g.panel);
      expect(g.dayTint(4), isNot(g.dayTint(1)));
      expect(g.dayTint(1), isNot(g.panel));
    }
  });
}
