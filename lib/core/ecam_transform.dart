/// Règles de titre de l'horaire ECAM, reprises de `ecam-sync` (src/ecam_sync/transform.py).
///
/// * la 1re ligne de DESCRIPTION devient le titre, sans le préfixe « Act: » ;
/// * les lignes suivantes forment la description ;
/// * un titre trop vague (« théorie », « exercices »…) est préfixé du nom du cours, retrouvé
///   grâce au code de l'ancien SUMMARY (`®-TH2C-…`) dans les examens du fichier (`TH2C:Thermo`).
///
/// Deux formats existent dans la source :
///   "Act:Signals and systems\nGroupe:G1\nEns:AAA"
///   "PM1C:Pont Math[ECRIT]\ \nEns:BBB CCC"      (examens ; « \ » parasite en fin de ligne)
library;

final RegExp _labelPrefix = RegExp(r'^\s*Act\s*:\s*', caseSensitive: false);
final RegExp _trailingJunk = RegExp(r'[\\\s]+$');
final RegExp _spaces = RegExp(r'\s+');

/// Code de cours en tête de l'ancien SUMMARY : « ®-TH2C-T1-2BA », « TH2C:Thermo ».
final RegExp _courseCode = RegExp(r'^\s*(?:®-)?([A-Z0-9]{4})[-:]');

/// Examen : « TH2C:Thermo » (éventuel « [ECRIT] » retiré).
final RegExp _examSummary = RegExp(r'^\s*([A-Z0-9]{4}):(.+?)(?:\[[^\]]*\])?\s*$');

const String fallbackTitle = '(sans titre)';

/// Titres trop vagues pour être compris seuls (comparaison sans tenir compte de la casse).
const Set<String> genericTitles = {
  'théorie', 'theorie', 'exercices', 'exercice', 'labo', 'laboratoire', 'tp', 'td', 'travaux pratiques',
};

String cleanTitle(String line) {
  final t = line.replaceFirst(_labelPrefix, '').replaceFirst(_trailingJunk, '');
  return t.replaceAll(_spaces, ' ').trim();
}

/// Code de cours (4 caractères) de l'ancien SUMMARY, ou null.
String? courseCodeOf(String summary) => _courseCode.firstMatch(summary)?.group(1);

/// Examen si le SUMMARY est de la forme `CODE:Nom` ; `kind` vient de la 1re ligne de la description
/// (« [ECRIT] » → écrit, « [ORAL] » → oral).
({String code, String name, String? kind})? examOf(String summary, String description) {
  final m = _examSummary.firstMatch(summary);
  if (m == null) return null;
  final name = cleanTitle(m.group(2)!);
  if (name.isEmpty) return null;
  final first = description.split(RegExp(r'\r\n|\r|\n')).first.toUpperCase();
  final kind = first.contains('[ECRIT]')
      ? 'écrit'
      : first.contains('[ORAL]')
          ? 'oral'
          : null;
  return (code: m.group(1)!, name: name, kind: kind);
}

/// Table code → nom de cours, déduite des examens (`TH2C:Thermo`). Le 1er nom (ordre trié) l'emporte.
Map<String, String> courseNamesOf(Iterable<String> summaries) {
  final names = <String, String>{};
  for (final s in summaries.toList()..sort()) {
    final m = _examSummary.firstMatch(s);
    if (m == null) continue;
    final name = cleanTitle(m.group(2)!);
    if (name.isNotEmpty) names.putIfAbsent(m.group(1)!, () => name);
  }
  return names;
}

/// (titre, description) d'un événement. `names` : table code → nom (voir [courseNamesOf]).
(String, String) transformTexts(String summary, String description, [Map<String, String> names = const {}]) {
  final lines = description.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
  var title = cleanTitle(lines.first);
  var rest = lines.skip(1).map((l) => l.trim()).where((l) => l.isNotEmpty).join('\n');
  if (title.isEmpty) {
    // description vide : on garde l'ancien titre plutôt que rien
    final s = cleanTitle(summary);
    title = s.isEmpty ? fallbackTitle : s;
    rest = lines.map((l) => l.trim()).where((l) => l.isNotEmpty).join('\n');
  }
  final code = courseCodeOf(summary);
  if (code != null && genericTitles.contains(title.toLowerCase())) {
    title = '${names[code] ?? code} – $title';
  }
  return (title, rest);
}
