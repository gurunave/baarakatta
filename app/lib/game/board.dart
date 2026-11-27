// Board geometry for Baarakatta (7x7). A Dart port of shared/board.js; the two
// must stay in step because the server validates moves with the JS version.
//
// The board is three concentric rings plus the centre. A piece starts on its
// home cell, laps the outer ring anticlockwise, returns home, steps in to the
// middle ring and laps it clockwise, steps in to the inner ring and laps it
// anticlockwise, then steps into the centre: 52 positions, index 51 = centre.
//
// Cells are (row, col) with row 0 at the top and col 0 at the left.

import 'dart:ui' show Color;

class Cell {
  final int r;
  final int c;
  const Cell(this.r, this.c);

  @override
  bool operator ==(Object other) => other is Cell && other.r == r && other.c == c;

  @override
  int get hashCode => r * boardSize + c;

  @override
  String toString() => '[$r, $c]';
}

const int boardSize = 7;
const int _last = boardSize - 1;
const Cell centreCell = Cell(3, 3);

const int finalIndex = 51; // route index of the centre
const int outerLapEnd = 24; // back on home after the outer lap
const int middleEntry = 25; // first cell of the middle ring
const int innerEntry = 42; // first cell of the inner ring

const List<String> seatNames = ['South', 'East', 'North', 'West'];
const List<Color> seatColors = [Color(0xFFE63946), Color(0xFF1D6FD8), Color(0xFF2A9D5C), Color(0xFFF4A300)];

// Cells of ring m (0 = outer, 1 = middle, 2 = inner) listed anticlockwise,
// starting from the bottom-middle cell of that ring.
List<Cell> _ringCells(int m) {
  final lo = m;
  final hi = _last - m;
  final cells = <Cell>[];
  for (var c = 3; c <= hi; c++) {
    cells.add(Cell(hi, c));
  }
  for (var r = hi - 1; r >= lo; r--) {
    cells.add(Cell(r, hi));
  }
  for (var c = hi - 1; c >= lo; c--) {
    cells.add(Cell(lo, c));
  }
  for (var r = lo + 1; r <= hi; r++) {
    cells.add(Cell(r, lo));
  }
  for (var c = lo + 1; c < 3; c++) {
    cells.add(Cell(hi, c));
  }
  return cells;
}

List<Cell> _clockwise(List<Cell> cells) => [cells.first, ...cells.skip(1).toList().reversed];

List<Cell> _seat0Route() {
  final outer = _ringCells(0);
  final middle = _clockwise(_ringCells(1));
  final inner = _ringCells(2);
  return [...outer, outer.first, ...middle, middle.first, ...inner, inner.first, centreCell];
}

// Rotates a cell 90 degrees anticlockwise on screen: bottom edge -> right edge.
Cell _rotate(Cell cell, int times) {
  var out = cell;
  for (var i = 0; i < times; i++) {
    out = Cell(_last - out.c, out.r);
  }
  return out;
}

/// routes[seat][index] is the cell a piece of that seat stands on.
final List<List<Cell>> routes = [
  for (var seat = 0; seat < 4; seat++) [for (final cell in _seat0Route()) _rotate(cell, seat)],
];

Cell cellOf(int seat, int index) => routes[seat][index];

Cell homeCell(int seat) => routes[seat][0];

// The thirteen crossed cells. Pieces standing on them cannot be captured.
final Set<Cell> _safe = {
  const Cell(0, 3),
  const Cell(3, 0),
  const Cell(3, 6),
  const Cell(6, 3), // outer-edge midpoints (homes)
  const Cell(1, 1),
  const Cell(1, 5),
  const Cell(5, 1),
  const Cell(5, 5), // middle-ring corners
  const Cell(3, 3),
  const Cell(2, 3),
  const Cell(4, 3),
  const Cell(3, 2),
  const Cell(3, 4), // centre plus
};

bool isSafe(int r, int c) => _safe.contains(Cell(r, c));

String ringOf(int index) {
  if (index >= finalIndex) return 'centre';
  if (index >= innerEntry) return 'inner';
  if (index >= middleEntry) return 'middle';
  return 'outer';
}
