// The computer opponent. It looks one move ahead and scores each legal move;
// it is meant to be a pleasant, sensible opponent rather than a strong one.

import 'board.dart';
import 'rules.dart';

/// Whether another team could land on [cell] with a single throw.
bool _threatened(GameState g, int seat, Cell cell) {
  if (isSafe(cell.r, cell.c)) return false;
  for (final other in g.seats) {
    if (other == seat) continue;
    final mayEnter = (g.captures[other] ?? 0) > 0;
    for (final index in g.pieces[other]!) {
      if (index < 0 || index == finalIndex) continue;
      for (final step in const [1, 2, 3, 4, 5, 6, 12]) {
        final to = index + step;
        if (to >= finalIndex) break;
        if (to >= middleEntry && !mayEnter) break;
        if (cellOf(other, to) == cell) return true;
      }
    }
  }
  return false;
}

double _score(GameState g, int seat, Move m) {
  // More coins on the board means more choices later.
  if (m.entering) return 60.0 + 25 * m.enters.length;
  var score = m.to.toDouble(); // getting further round is always worth a little
  if (m.to == finalIndex) score += 1000;
  if (m.capture) {
    // Sending out a coin that had travelled far hurts the other team more.
    score += 400 + m.captures.fold<int>(0, (n, o) => n + o.index) * 4;
  }
  final wasThreatened = m.from > 0 && _threatened(g, seat, cellOf(seat, m.from));
  final willBeThreatened = !m.capture && m.to != finalIndex && _threatened(g, seat, m.cell);
  // What is at stake is the distance the coin would have to walk again.
  if (wasThreatened) score += 20 + m.from * 2;
  if (willBeThreatened) score -= 20 + m.to * 2;
  if (isSafe(m.cell.r, m.cell.c)) score += 25;
  return score;
}

/// The move the computer would play now, or null if it has none.
Move? chooseBotMove(GameState g, int seat) {
  Move? best;
  var bestScore = double.negativeInfinity;
  for (final m in legalMoves(g, seat)) {
    final s = _score(g, seat, m);
    if (s > bestScore) {
      bestScore = s;
      best = m;
    }
  }
  return best;
}

/// Whether the computer should throw now rather than move. It throws whenever
/// a throw is owed, except that it plays a coin first when a third equal throw
/// would cancel the turn.
bool botShouldThrow(GameState g, int seat) {
  if (g.phase != 'throw') return false;
  return !(g.runCount == 2 && legalMoves(g, seat).isNotEmpty);
}
