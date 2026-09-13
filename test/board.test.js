import test from 'node:test';
import assert from 'node:assert/strict';
import { ROUTES, FINAL, OUTER_LAP_END, MIDDLE_ENTRY, INNER_ENTRY, isSafe, cellOf, homeCell, ringOf, CENTRE } from '../shared/board.js';

test('every route has 52 positions and ends at the centre', () => {
  for (const route of ROUTES) {
    assert.equal(route.length, FINAL + 1);
    assert.deepEqual(route[FINAL], CENTRE);
  }
});

test('home cells sit in the middle of each edge', () => {
  assert.deepEqual(homeCell(0), [6, 3]);
  assert.deepEqual(homeCell(1), [3, 6]);
  assert.deepEqual(homeCell(2), [0, 3]);
  assert.deepEqual(homeCell(3), [3, 0]);
});

test('seat 0 runs the outer ring anticlockwise, returns home, then enters the middle ring', () => {
  const r = ROUTES[0];
  assert.deepEqual(r.slice(0, 5), [[6, 3], [6, 4], [6, 5], [6, 6], [5, 6]]);
  assert.deepEqual(r[OUTER_LAP_END], [6, 3]);
  assert.deepEqual(r[MIDDLE_ENTRY], [5, 3]);
  assert.deepEqual(r[MIDDLE_ENTRY + 1], [5, 2]); // clockwise on the middle ring
  assert.deepEqual(r[INNER_ENTRY - 1], [5, 3]);
  assert.deepEqual(r[INNER_ENTRY], [4, 3]);
  assert.deepEqual(r[INNER_ENTRY + 1], [4, 4]); // anticlockwise on the inner ring
  assert.deepEqual(r[FINAL - 1], [4, 3]);
});

test('consecutive route cells are orthogonal neighbours', () => {
  for (const route of ROUTES) {
    for (let i = 1; i < route.length; i++) {
      const d = Math.abs(route[i][0] - route[i - 1][0]) + Math.abs(route[i][1] - route[i - 1][1]);
      assert.equal(d, 1, `step ${i} jumps`);
    }
  }
});

test('each ring lap visits every ring cell exactly once', () => {
  const r = ROUTES[0];
  const outer = new Set(r.slice(0, 24).map((c) => c.join(',')));
  const middle = new Set(r.slice(25, 41).map((c) => c.join(',')));
  const inner = new Set(r.slice(42, 50).map((c) => c.join(',')));
  assert.equal(outer.size, 24);
  assert.equal(middle.size, 16);
  assert.equal(inner.size, 8);
});

test('there are exactly thirteen safe cells in the traditional layout', () => {
  let n = 0;
  for (let r = 0; r < 7; r++) for (let c = 0; c < 7; c++) if (isSafe(r, c)) n++;
  assert.equal(n, 13);
  // A4 D1 D7 G4 (outer midpoints)
  assert.ok(isSafe(3, 0) && isSafe(0, 3) && isSafe(6, 3) && isSafe(3, 6));
  // B2 B6 F2 F6 (middle-ring corners)
  assert.ok(isSafe(1, 1) && isSafe(5, 1) && isSafe(1, 5) && isSafe(5, 5));
  // C4 D3 D4 D5 E4 (centre plus)
  assert.ok(isSafe(3, 3) && isSafe(2, 3) && isSafe(4, 3) && isSafe(3, 2) && isSafe(3, 4));
  // middle-ring midpoints and outer corners are open
  assert.ok(!isSafe(5, 3) && !isSafe(3, 5) && !isSafe(6, 6) && !isSafe(6, 4));
});

test('ringOf classifies indices', () => {
  assert.equal(ringOf(0), 'outer');
  assert.equal(ringOf(24), 'outer');
  assert.equal(ringOf(25), 'middle');
  assert.equal(ringOf(42), 'inner');
  assert.equal(ringOf(51), 'centre');
  assert.deepEqual(cellOf(2, 0), [0, 3]);
});
