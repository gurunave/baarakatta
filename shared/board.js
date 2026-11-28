// Board geometry for Baarakatta (7x7).
//
// The board is a 7x7 grid made of three concentric rings plus the centre:
//   outer ring  : 24 cells (row/col 0 or 6)
//   middle ring : 16 cells (row/col 1 or 5)
//   inner ring  :  8 cells (row/col 2 or 4)
//   centre      :  1 cell  (3,3)
//
// Every team has a "home" cell in the middle of its edge of the outer ring.
// A coin comes in on home and runs the outer ring anticlockwise until the
// cell just before home. From there it steps diagonally onto the crossed
// corner of the middle ring, runs that ring clockwise, steps straight in to
// the inner ring, runs it clockwise and finally steps into the centre. The
// route is 49 positions long (index 0 = home, index 48 = centre).
//
// Coordinates are [row, col] with row 0 at the top and col 0 at the left.

export const SIZE = 7;
export const LAST = SIZE - 1;
export const CENTRE = [3, 3];

export const FINAL = 48;          // route index of the centre
export const MIDDLE_ENTRY = 24;   // first cell of the middle ring
export const INNER_ENTRY = 40;    // first cell of the inner ring

export const SEAT_NAMES = ['South', 'East', 'North', 'West'];
export const SEAT_COLORS = ['#e63946', '#1d6fd8', '#2a9d5c', '#f4a300'];

export function cellKey(r, c) {
  return r * SIZE + c;
}

export function sameCell(a, b) {
  return a[0] === b[0] && a[1] === b[1];
}

// The route of the team sitting at the bottom, cell by cell.
function seat0Route() {
  const r = [[6, 3], [6, 4], [6, 5], [6, 6]];              // home, then right along the bottom
  for (let i = 5; i >= 0; i--) r.push([i, 6]);             // up the right side
  for (let c = 5; c >= 0; c--) r.push([0, c]);             // left along the top
  for (let i = 1; i <= 6; i++) r.push([i, 0]);             // down the left side
  r.push([6, 1], [6, 2]);                                  // back along the bottom, stopping before home
  r.push([5, 1], [4, 1], [3, 1], [2, 1], [1, 1]);          // diagonally in, then up the middle ring
  r.push([1, 2], [1, 3], [1, 4], [1, 5]);
  r.push([2, 5], [3, 5], [4, 5], [5, 5]);
  r.push([5, 4], [5, 3], [5, 2]);
  r.push([4, 2], [3, 2], [2, 2], [2, 3], [2, 4], [3, 4], [4, 4], [4, 3]); // the inner ring
  r.push(CENTRE);
  return r;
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
// Coins on safe cells cannot be captured, and any number may share one.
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
