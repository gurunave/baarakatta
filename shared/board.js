// Board geometry for Baarakatta (7x7).
//
// The board is a 7x7 grid made of three concentric rings plus the centre:
//   outer ring  : 24 cells (row/col 0 or 6)
//   middle ring : 16 cells (row/col 1 or 5)
//   inner ring  :  8 cells (row/col 2 or 4)
//   centre      :  1 cell  (3,3)
//
// Every seat has a "home" cell in the middle of its edge of the outer ring.
// A piece starts on home, runs one lap of the outer ring (anticlockwise),
// returns home, steps in to the middle ring, runs a lap of it (clockwise),
// steps in to the inner ring, runs a lap (anticlockwise) and finally steps
// into the centre. The full route is 52 positions long (index 0 = home,
// index 51 = centre). Rings alternate direction, as on the 5x5 board.
//
// Coordinates are [row, col] with row 0 at the top and col 0 at the left.

export const SIZE = 7;
export const LAST = SIZE - 1;
export const CENTRE = [3, 3];

export const FINAL = 51;          // route index of the centre
export const OUTER_LAP_END = 24;  // back on home after the outer lap
export const MIDDLE_ENTRY = 25;   // first cell of the middle ring
export const INNER_ENTRY = 42;    // first cell of the inner ring

export const SEAT_NAMES = ['South', 'East', 'North', 'West'];
export const SEAT_COLORS = ['#e63946', '#1d6fd8', '#2a9d5c', '#f4a300'];

export function cellKey(r, c) {
  return r * SIZE + c;
}

export function sameCell(a, b) {
  return a[0] === b[0] && a[1] === b[1];
}

// Cells of ring `m` (0 = outer, 1 = middle, 2 = inner) listed anticlockwise,
// starting from the bottom-middle cell of that ring.
function ringCells(m) {
  const lo = m;
  const hi = LAST - m;
  const cells = [];
  for (let c = 3; c <= hi; c++) cells.push([hi, c]);      // bottom row, heading right
  for (let r = hi - 1; r >= lo; r--) cells.push([r, hi]); // right column, heading up
  for (let c = hi - 1; c >= lo; c--) cells.push([lo, c]); // top row, heading left
  for (let r = lo + 1; r <= hi; r++) cells.push([r, lo]); // left column, heading down
  for (let c = lo + 1; c < 3; c++) cells.push([hi, c]);   // bottom row, back to the start
  return cells;
}

function clockwise(cells) {
  return [cells[0], ...cells.slice(1).reverse()];
}

function seat0Route() {
  const outer = ringCells(0);             // anticlockwise
  const middle = clockwise(ringCells(1)); // clockwise
  const inner = ringCells(2);             // anticlockwise
  return [
    ...outer, outer[0],
    ...middle, middle[0],
    ...inner, inner[0],
    CENTRE,
  ];
}

// Rotates a cell 90 degrees anticlockwise (as seen on screen): bottom edge -> right edge.
function rotate([r, c]) {
  return [LAST - c, r];
}

function rotateTimes(cell, n) {
  let out = cell;
  for (let i = 0; i < n; i++) out = rotate(out);
  return out;
}

// ROUTES[seat][index] -> [row, col]
export const ROUTES = [0, 1, 2, 3].map((seat) => seat0Route().map((cell) => rotateTimes(cell, seat)));

export function cellOf(seat, index) {
  return ROUTES[seat][index];
}

export function homeCell(seat) {
  return ROUTES[seat][0];
}

// Safe ("crossed") cells, 13 in all (columns A-G, rows 1-7):
//   A4, D1, D7, G4        the four outer-edge midpoints (the home squares)
//   B2, B6, F2, F6        the four corners of the middle ring
//   D4 + C4, E4, D3, D5   the centre and the four inner-ring midpoints
// Pieces on safe cells cannot be captured.
const SAFE = new Set([
  [0, 3], [3, 0], [3, 6], [6, 3],
  [1, 1], [1, 5], [5, 1], [5, 5],
  [3, 3], [2, 3], [4, 3], [3, 2], [3, 4],
].map(([r, c]) => cellKey(r, c)));

export function isSafe(r, c) {
  return SAFE.has(cellKey(r, c));
}

export function ringOf(index) {
  if (index >= FINAL) return 'centre';
  if (index >= INNER_ENTRY) return 'inner';
  if (index >= MIDDLE_ENTRY) return 'middle';
  return 'outer';
}
