import test from 'node:test';
import assert from 'node:assert/strict';
import { ROUTES, FINAL, MIDDLE_ENTRY, INNER_ENTRY, isSafe, cellOf, homeCell, ringOf, CENTRE } from '../shared/board.js';

test('every route has 49 positions, visits no square twice and ends at the centre', () => {
  for (const route of ROUTES) {
    assert.equal(route.length, FINAL + 1);
    assert.equal(new Set(route.map(String)).size, route.length);
    assert.deepEqual(route[FINAL], CENTRE);
  }
});

test('home cells sit in the middle of each edge', () => {
  assert.deepEqual(homeCell(0), [6, 3]);
  assert.deepEqual(homeCell(1), [3, 6]);
  assert.deepEqual(homeCell(2), [0, 3]);
  assert.deepEqual(homeCell(3), [3, 0]);
});

test('the bottom team follows the path as drawn', () => {
  const r = ROUTES[0];
  assert.deepEqual(r.slice(0, 5), [[6, 3], [6, 4], [6, 5], [6, 6], [5, 6]]);
  assert.deepEqual(r[12], [0, 3]);
  assert.deepEqual(r[23], [6, 2], 'the outer ring stops on the square before home');
  assert.deepEqual(r[MIDDLE_ENTRY], [5, 1], 'then steps diagonally onto the crossed corner');
  assert.deepEqual(r[MIDDLE_ENTRY + 1], [4, 1]);
  assert.deepEqual(r[32], [1, 5]);
  assert.deepEqual(r[INNER_ENTRY - 1], [5, 2]);
  assert.deepEqual(r[INNER_ENTRY], [4, 2], 'and straight in to the inner ring');
  assert.deepEqual(r[43], [2, 3]);
  assert.deepEqual(r[FINAL - 1], [4, 3]);
});

test('the top team follows the same path turned round', () => {
  const r = ROUTES[2];
  assert.deepEqual(r[0], [0, 3]);
  assert.deepEqual(r[1], [0, 2]);
  assert.deepEqual(r[MIDDLE_ENTRY], [1, 5]);
  assert.deepEqual(r[INNER_ENTRY], [2, 4]);
  assert.deepEqual(r[FINAL - 1], [2, 3]);
});

test('each step goes to a neighbouring square; only the step into the middle ring is diagonal', () => {
  for (const route of ROUTES) {
    for (let i = 1; i < route.length; i++) {
      const dr = Math.abs(route[i][0] - route[i - 1][0]);
      const dc = Math.abs(route[i][1] - route[i - 1][1]);
      if (i === MIDDLE_ENTRY) assert.deepEqual([dr, dc], [1, 1]);
      else assert.equal(dr + dc, 1, `step ${i} jumps`);
    }
  }
});

test('there are exactly thirteen safe cells in the traditional layout', () => {
  let n = 0;
  for (let r = 0; r < 7; r++) for (let c = 0; c < 7; c++) if (isSafe(r, c)) n++;
  assert.equal(n, 13);
  assert.ok(isSafe(3, 0) && isSafe(0, 3) && isSafe(6, 3) && isSafe(3, 6));
  assert.ok(isSafe(1, 1) && isSafe(5, 1) && isSafe(1, 5) && isSafe(5, 5));
  assert.ok(isSafe(3, 3) && isSafe(2, 3) && isSafe(4, 3) && isSafe(3, 2) && isSafe(3, 4));
  assert.ok(!isSafe(5, 3) && !isSafe(3, 5) && !isSafe(6, 6) && !isSafe(6, 4));
});

test('ringOf classifies indices', () => {
  assert.equal(ringOf(0), 'outer');
  assert.equal(ringOf(23), 'outer');
  assert.equal(ringOf(24), 'middle');
  assert.equal(ringOf(40), 'inner');
  assert.equal(ringOf(48), 'centre');
  assert.deepEqual(cellOf(2, 0), [0, 3]);
});
