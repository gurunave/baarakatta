// Board geometry for Baarakatta (7x7). A Dart port of shared/board.js; the two
// must stay in step because the server validates moves with the JS version.
//
// The board is three concentric rings plus the centre. A coin comes in on its
// team's home cell and runs the outer ring anticlockwise until the cell just
// before home. From there it steps diagonally onto the crossed corner of the
// middle ring, runs that ring clockwise, steps straight in to the inner ring,
// runs it clockwise and finally steps into the centre: 49 positions, index 0 =
// home, index 48 = centre.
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

const int finalIndex = 48; // route index of the centre
const int middleEntry = 24; // first cell of the middle ring
const int innerEntry = 40; // first cell of the inner ring

const List<String> seatNames = ['South', 'East', 'North', 'West'];
const List<Color> seatColors = [Color(0xFFE63946), Color(0xFF1D6FD8), Color(0xFF2A9D5C), Color(0xFFF4A300)];

// The route of the team sitting at the bottom, cell by cell.
List<Cell> _seat0Route() => [
  const Cell(6, 3), const Cell(6, 4), const Cell(6, 5), const Cell(6, 6), // home, then right along the bottom
  for (var r = 5; r >= 0; r--) Cell(r, 6), // up the right side
  for (var c = 5; c >= 0; c--) Cell(0, c), // left along the top
  for (var r = 1; r <= 6; r++) Cell(r, 0), // down the left side
  const Cell(6, 1), const Cell(6, 2), // back along the bottom, stopping before home
  const Cell(5, 1), const Cell(4, 1), const Cell(3, 1), const Cell(2, 1), const Cell(1, 1), // diagonally in, then up
  const Cell(1, 2), const Cell(1, 3), const Cell(1, 4), const Cell(1, 5),
  const Cell(2, 5), const Cell(3, 5), const Cell(4, 5), const Cell(5, 5),
  const Cell(5, 4), const Cell(5, 3), const Cell(5, 2),
  const Cell(4, 2), const Cell(3, 2), const Cell(2, 2), const Cell(2, 3), // the inner ring
  const Cell(2, 4), const Cell(3, 4), const Cell(4, 4), const Cell(4, 3),
  centreCell,
];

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

// The thirteen crossed cells. Coins on them cannot be killed, and any number may share one.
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
