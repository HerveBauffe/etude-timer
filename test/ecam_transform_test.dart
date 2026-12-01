import 'package:etude_timer/core/ecam_transform.dart';
import 'package:flutter_test/flutter_test.dart';

// Cas repris de ../ecam-sync/tests/test_transform.py (mêmes entrées, mêmes résultats).
void main() {
  test('format Act', () {
    expect(transformTexts('®-XX3T-T1-G1>', 'Act:Signals and systems\nGroupe:G1\nEns:AAA'),
        ('Signals and systems', 'Groupe:G1\nEns:AAA'));
  });

  test('format Act avec ligne Rem', () {
    expect(transformTexts('x', 'Act:Séminaire\nGroupe:G3\nRem:Conférence\nEns:').$2, 'Groupe:G3\nRem:Conférence\nEns:');
  });

  test('examen : antislash final retiré', () {
    expect(transformTexts('PM1C:Pont Math', 'PM1C:Pont Math[ECRIT]\\ \nEns:BBB CCC'),
        ('PM1C:Pont Math[ECRIT]', 'Ens:BBB CCC'));
  });

  test('espaces doubles réduits', () {
    expect(cleanTitle('Act:Chimie Th  ex & labo'), 'Chimie Th ex & labo');
  });

  test('préfixe Act insensible à la casse et seulement en tête', () {
    expect(cleanTitle('ACT : Coordination'), 'Coordination');
    expect(cleanTitle('Reactions Act:2'), 'Reactions Act:2');
  });

  test('description vide : repli sur le résumé', () {
    expect(transformTexts('Réunion', ''), ('Réunion', ''));
  });

  test('tout vide : titre de remplacement', () {
    expect(transformTexts('', '').$1, fallbackTitle);
    expect(fallbackTitle, '(sans titre)');
  });

  test('description CRLF', () {
    expect(transformTexts('x', 'Act:Cours\r\nGroupe:A\r\nEns:B'), ('Cours', 'Groupe:A\nEns:B'));
  });

  const names = {'TH2C': 'Thermo'};

  test('titre générique préfixé du nom du cours', () {
    expect(transformTexts('®-TH2C-T1-G3', 'Act:théorie\nGroupe:G3', names), ('Thermo – théorie', 'Groupe:G3'));
    expect(transformTexts('®-TH2C-X1-G3-A', 'Act:Exercices', names).$1, 'Thermo – Exercices');
  });

  test('titre générique : repli sur le code', () {
    expect(transformTexts('®-ZZ9C-X1-G3', 'Act:exercices', names).$1, 'ZZ9C – exercices');
    expect(transformTexts('®-ZZ9C-X1-G3', 'Act:exercices').$1, 'ZZ9C – exercices');
  });

  test('titres précis inchangés', () {
    expect(transformTexts('®-TH2C-T1-G3', 'Act:Thermodynamique appliquée', names).$1, 'Thermodynamique appliquée');
    expect(transformTexts('2BCD-H1-G3', 'Act:Coordination', names).$1, 'Coordination');
    expect(transformTexts('TH2C:Thermo', 'TH2C:Thermo[ECRIT]\\ \nEns:EEE', names).$1, 'TH2C:Thermo[ECRIT]');
  });

  test('titre générique sans code de cours conservé', () {
    expect(transformTexts('Réunion', 'Act:théorie', names).$1, 'théorie');
  });

  test('noms de cours tirés des examens', () {
    expect(
      courseNamesOf(['TH2C:Thermo', 'CH1T:Chimie Th  ex & labo', '®-TH2C-T1-G3', '2BCD-H1-G3', 'OM1C:Outils[ECRIT]']),
      {'TH2C': 'Thermo', 'CH1T': 'Chimie Th ex & labo', 'OM1C': 'Outils'},
    );
  });

  test('examOf', () {
    expect(examOf('TH2C:Thermo', 'TH2C:Thermo[ECRIT]\\ \nEns:E'), (code: 'TH2C', name: 'Thermo', kind: 'écrit'));
    expect(examOf('OM1C:Outils', 'OM1C:Outils[ORAL]'), (code: 'OM1C', name: 'Outils', kind: 'oral'));
    expect(examOf('®-TH2C-T1-G3', 'Act:théorie'), isNull);
  });

  test('courseCodeOf', () {
    expect(courseCodeOf('®-TH2C-T1-G3'), 'TH2C');
    expect(courseCodeOf('TH2C:Thermo'), 'TH2C');
    expect(courseCodeOf('<a href="https://example.test/">Personnaliser</a>/-XX3B-G2'), isNull);
  });
}
