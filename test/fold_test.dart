import 'package:etude_timer/core/util.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('foldAccents enlève les accents et la casse', () {
    expect(foldAccents('Évaluation'), 'evaluation');
    expect(foldAccents('Œuvre ÇÀ âäêëîïôöùûü ãõìòýÿ'), 'oeuvre ca aaeeiioouuu aoioyy');
    expect(foldAccents('Æ'), 'ae');
    expect(foldAccents('chimie'), 'chimie');
  });
}
