/// Teinte déterministe d'un cours à partir de son identifiant.
///
/// FNV-1a 32 bits sur les unités de code UTF-16 : le résultat doit rester identique sur tous
/// les appareils synchronisés, donc ne jamais modifier cet algorithme.
int courseColorIndex(String courseId) {
  var h = 0x811C9DC5;
  for (final c in courseId.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h % 8;
}
