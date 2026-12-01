import 'package:etude_timer/core/course_colors.dart';
import 'package:etude_timer/core/util.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('courseColorIndex est déterministe', () {
    expect(courseColorIndex('abc'), courseColorIndex('abc'));
  });

  test('courseColorIndex reste dans 0..7 et couvre les 8 teintes', () {
    final seen = <int>{};
    for (var i = 0; i < 1000; i++) {
      final idx = courseColorIndex(newId());
      expect(idx, inInclusiveRange(0, 7));
      seen.add(idx);
    }
    expect(seen, hasLength(8));
  });

  test('courseColorIndex ne lève pas d\'exception pour une chaîne vide', () {
    expect(() => courseColorIndex(''), returnsNormally);
    expect(courseColorIndex(''), inInclusiveRange(0, 7));
  });

  test('courseColorIndex suit FNV-1a 32 bits (valeur figée, les appareils doivent s\'accorder)', () {
    // Calcul indépendant, écrit ici volontairement : ne pas l'appeler depuis le code testé.
    var h = 0x811C9DC5;
    for (final c in 'course-1'.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    expect(courseColorIndex('course-1'), h % 8);
  });

  test('courseColor renvoie les 8 couleurs de la spec, dans l\'ordre', () {
    const expected = [
      Color(0xFFB9A4F2),
      Color(0xFF8DB0F5),
      Color(0xFFF0B47D),
      Color(0xFF93D3AE),
      Color(0xFFE3D27A),
      Color(0xFF7FC8D6),
      Color(0xFFE9A0A0),
      Color(0xFFC7B8A0),
    ];
    for (var i = 0; i < expected.length; i++) {
      final id = _idWithIndex(i);
      expect(courseColor(id), expected[i], reason: 'index $i');
    }
  });
}

/// Un identifiant dont l'index de teinte vaut [index].
String _idWithIndex(int index) {
  for (var n = 0;; n++) {
    final id = 'c$n';
    if (courseColorIndex(id) == index) return id;
  }
}
