/// Un morceau d'un bloc de travail, limité à un seul jour local.
class DayPiece {
  final DateTime start;
  final DateTime end;
  final int seconds;
  const DayPiece(this.start, this.end, this.seconds);
}

/// Découpe `[start, end]` à chaque minuit local strictement à l'intérieur.
/// Les secondes sont réparties proportionnellement à la durée « murale » de
/// chaque morceau (arrondi vers le bas) ; le reste va au dernier morceau, si
/// bien que la somme vaut toujours [seconds]. Si `end <= start`, un seul morceau.
List<DayPiece> splitAtMidnight(DateTime start, DateTime end, int seconds) {
  if (!end.isAfter(start)) return [DayPiece(start, end, seconds)];
  final bounds = <DateTime>[start];
  var next = DateTime(start.year, start.month, start.day + 1);
  while (next.isBefore(end)) {
    bounds.add(next);
    next = DateTime(next.year, next.month, next.day + 1);
  }
  bounds.add(end);
  if (bounds.length == 2) return [DayPiece(start, end, seconds)];
  final total = end.difference(start).inMilliseconds;
  final pieces = <DayPiece>[];
  var allocated = 0;
  for (var i = 0; i < bounds.length - 1; i++) {
    final last = i == bounds.length - 2;
    final part = last
        ? seconds - allocated
        : (seconds * bounds[i + 1].difference(bounds[i]).inMilliseconds) ~/ total;
    allocated += part;
    pieces.add(DayPiece(bounds[i], bounds[i + 1], part));
  }
  return pieces;
}
