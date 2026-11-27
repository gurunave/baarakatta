// The computer opponent. It looks one move ahead and scores each legal move;
// it is meant to be a pleasant, sensible opponent rather than a strong one.

import 'board.dart';
import 'rules.dart';

/// Whether an opponent of [seat] could land on [cell] with a single throw.
bool _threatened(GameState g, int seat, Cell cell) {
  if (isSafe(cell.r, cell.c)) return false;
  for (final other in g.seats) {
    if (sameSide(g, other, seat)) continue;
    final mayEnter = !g.options.requireCapture || sideCaptures(g, other) > 0;
    for (final index in g.pieces[other]!) {
      if (index == finalIndex) continue;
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
  var score = m.to.toDouble(); // getting further round is always worth a little
  if (m.to == finalIndex) score += 1000;
  if (m.capture) {
    // Sending home a piece that had travelled far hurts the opponent more.
    score += 400 + m.captures.fold<int>(0, (n, o) => n + o.index) * 4;
  }
  final fromCell = cellOf(seat, m.from);
  final wasThreatened = m.from > 0 && _threatened(g, seat, fromCell);
  final willBeThreatened = !m.capture && _threatened(g, seat, m.cell);
  // What is at stake is the distance the piece would have to walk again.
  if (wasThreatened) score += 20 + m.from * 2;
  if (willBeThreatened) score -= 20 + m.to * 2;
  if (isSafe(m.cell.r, m.cell.c)) score += 25;
  if (m.from == 0) score += 12; // bring pieces into play
  return score;
}

/// The throw value and move the computer would play, or null if it cannot move.
(int, Move)? chooseBotMove(GameState g, int seat) {
  (int, Move)? best;
  var bestScore = double.negativeInfinity;
  for (final value in usableValues(g, seat).toSet()) {
    for (final m in movesFor(g, seat, value)) {
      final s = _score(g, seat, m);
      if (s > bestScore) {
        bestScore = s;
        best = (value, m);
      }
    }
  }
  return best;
}
