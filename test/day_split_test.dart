import 'package:etude_timer/core/day_split.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('23:00 → 00:10 : 60 min + 10 min', () {
    final p = splitAtMidnight(DateTime(2026, 12, 14, 23), DateTime(2026, 12, 15, 0, 10), 70 * 60);
    expect(p.map((e) => e.seconds), [3600, 600]);
    expect(p[0].end, DateTime(2026, 12, 15));
    expect(p[1].start, DateTime(2026, 12, 15));
  });
  test('même jour : une seule pièce', () {
    expect(splitAtMidnight(DateTime(2026, 12, 14, 10), DateTime(2026, 12, 14, 10, 25), 1500).length, 1);
  });
  test('fin à minuit pile : une seule pièce', () {
    expect(splitAtMidnight(DateTime(2026, 12, 14, 23), DateTime(2026, 12, 15), 3600).length, 1);
  });
  test('deux minuits : trois pièces, somme exacte', () {
    final p = splitAtMidnight(DateTime(2026, 12, 14, 22), DateTime(2026, 12, 16, 1), 27 * 3600 - 7);
    expect(p.length, 3);
    expect(p.fold<int>(0, (a, e) => a + e.seconds), 27 * 3600 - 7);
  });
}
