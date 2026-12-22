import 'dart:io';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';

typedef WallpaperSchemes = ({ColorScheme light, ColorScheme dark});

/// Couleurs du fond d'écran d'Android 12+ (Material You). `null` sur ordinateur (le paquet y donne
/// la couleur d'accent du système, ignorée exprès), sur un Android plus ancien, ou en cas d'échec :
/// l'interface garde alors les couleurs Galet.
class WallpaperColors extends ValueNotifier<WallpaperSchemes?> {
  final bool _supported;
  WallpaperColors({@visibleForTesting bool? supported})
      : _supported = supported ?? Platform.isAndroid,
        super(null);

  /// Lit les couleurs : au démarrage, puis à chaque retour au premier plan (fond d'écran changé).
  Future<void> load() async {
    if (!_supported) return;
    try {
      final p = await DynamicColorPlugin.getCorePalette();
      if (p == null) return;
      // Le paquet fabrique les surfaces récentes à partir d'une seule couleur ; on les prend dans la
      // palette neutre du système, aux tons de Material 3.
      ColorScheme scheme(Brightness b, List<int> tones) {
        Color n(int i) => Color(p.neutral.get(tones[i]));
        return p.toColorScheme(brightness: b).copyWith(
              surface: n(0),
              surfaceContainerLowest: n(1),
              surfaceContainerLow: n(2),
              surfaceContainer: n(3),
              surfaceContainerHigh: n(4),
              surfaceContainerHighest: n(5),
            );
      }

      value = (
        light: scheme(Brightness.light, const [98, 100, 96, 94, 92, 90]),
        dark: scheme(Brightness.dark, const [6, 4, 10, 12, 17, 22]),
      );
    } catch (e) {
      debugPrint("Couleurs du fond d'écran indisponibles : $e");
    }
  }
}
