// La palette du système est encore livrée sous cette forme par `dynamic_color`.
// ignore_for_file: deprecated_member_use
import 'dart:typed_data';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:etude_timer/platform/wallpaper_colors.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  void answer(Object? Function() f) =>
      messenger.setMockMethodCallHandler(DynamicColorPlugin.channel, (_) async => f());
  tearDown(() => messenger.setMockMethodCallHandler(DynamicColorPlugin.channel, null));

  test('hors Android : rien, même si le système donne une couleur', () async {
    var calls = 0;
    answer(() => calls++);
    final w = WallpaperColors(supported: false);
    await w.load();
    expect(w.value, isNull);
    expect(calls, 0);
  });

  test('Android sans Material You, ou en erreur : null, sans exception', () async {
    final w = WallpaperColors(supported: true);
    answer(() => null);
    await w.load();
    expect(w.value, isNull);
    answer(() => throw PlatformException(code: 'x'));
    await w.load();
    expect(w.value, isNull);
  });

  test('palette du système : thèmes clair et sombre, surfaces étagées', () async {
    final p = CorePalette.of(0xFF4A6FA5);
    answer(() => Int32List.fromList(p.asList()));
    final w = WallpaperColors(supported: true);
    await w.load();
    final v = w.value!;
    expect(v.dark.brightness, Brightness.dark);
    expect(v.light.brightness, Brightness.light);
    expect(v.dark.primary, Color(p.primary.get(80)));
    double l(Color c) => c.computeLuminance();
    expect(l(v.dark.surface), lessThan(l(v.dark.surfaceContainer)));
    expect(l(v.dark.surfaceContainer), lessThan(l(v.dark.surfaceContainerHigh)));
    expect(l(v.light.surface), greaterThan(l(v.light.surfaceContainer)));
  });
}
