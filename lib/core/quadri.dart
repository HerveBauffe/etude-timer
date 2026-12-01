/// Quadrimestres. Un **cours** (et son examen) appartient à un seul quadrimestre (1 ou 2) ;
/// une **UE** peut donc s'étendre sur les deux (elle contient des cours des deux quadrimestres).

/// Filtre global affiché dans la barre latérale : Q1, Q2 ou Q1+Q2.
enum QuadriFilter {
  q1,
  q2,
  both;

  String get label => switch (this) {
        QuadriFilter.q1 => 'Q1',
        QuadriFilter.q2 => 'Q2',
        QuadriFilter.both => 'Q1+Q2',
      };

  bool matches(int quadri) => switch (this) {
        QuadriFilter.q1 => quadri == 1,
        QuadriFilter.q2 => quadri == 2,
        QuadriFilter.both => true,
      };

  /// Quadrimestre proposé par défaut à la création d'un cours.
  int get defaultQuadri => this == QuadriFilter.q2 ? 2 : 1;

  static QuadriFilter parse(String? s) => switch (s) {
        'q2' => QuadriFilter.q2,
        'both' => QuadriFilter.both,
        _ => QuadriFilter.q1,
      };
}
