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
}
