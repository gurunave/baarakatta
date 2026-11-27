import test from 'node:test';
import assert from 'node:assert/strict';
import { FINAL, OUTER_LAP_END, MIDDLE_ENTRY, cellOf } from '../shared/board.js';
import {
  createGame, doThrow, applyMove, movesFor, throwValue, isBonusThrow, seatsFor,
  normalizeOptions, skipTurn, undoMove, canUndo, UNDO_WINDOW_MS, GameError,
} from '../shared/rules.js';

const UP = [1, 1, 1, 1, 1, 1];
const DOWN = [0, 0, 0, 0, 0, 0];
const shellsOf = (n) => [...Array(n).fill(1), ...Array(6 - n).fill(0)];

function twoPlayer(opts = {}) {
  return createGame({ maxPlayers: 2, ...opts }, [
    { seat: 0, id: 'a', name: 'Asha' },
    { seat: 2, id: 'b', name: 'Bala' },
  ]);
}

test('throw values: 1-6 mouths up count, none up is bara (12)', () => {
  assert.equal(throwValue(shellsOf(3)), 3);
  assert.equal(throwValue(UP), 6);
  assert.equal(throwValue(DOWN), 12);
  assert.ok(isBonusThrow(UP) && isBonusThrow(DOWN) && !isBonusThrow(shellsOf(2)));
});

test('options are normalised', () => {
  const o = normalizeOptions({ maxPlayers: '4', pieces: 4, teams: true, requireCapture: false });
  assert.deepEqual(o, { maxPlayers: 4, pieces: 4, teams: true, requireCapture: false, captureBonus: true });
  assert.equal(normalizeOptions({ maxPlayers: 2, teams: true }).teams, false);
  assert.deepEqual(seatsFor(2), [0, 2]);
});

test('a plain throw moves to the move phase; a piece moves that many steps', () => {
  const g = twoPlayer();
  doThrow(g, 0, shellsOf(3));
  assert.equal(g.phase, 'move');
  assert.deepEqual(g.pending, [3]);
  assert.throws(() => doThrow(g, 0, shellsOf(2)), GameError);
  applyMove(g, 0, 0, 3);
  assert.equal(g.pieces[0][0], 3);
  assert.equal(g.turn, 2);
  assert.equal(g.phase, 'throw');
});

test('a bonus throw keeps the throw phase and stacks values', () => {
  const g = twoPlayer();
  doThrow(g, 0, UP);
  assert.equal(g.phase, 'throw');
  doThrow(g, 0, DOWN);
  assert.equal(g.phase, 'throw');
  doThrow(g, 0, shellsOf(2));
  assert.equal(g.phase, 'move');
  assert.deepEqual(g.pending, [6, 12, 2]);
  applyMove(g, 0, 0, 12);
  assert.equal(g.turn, 0);
  assert.deepEqual(g.pending, [6, 2]);
  applyMove(g, 0, 1, 6);
  applyMove(g, 0, 1, 2);
  assert.equal(g.pieces[0][1], 8);
  assert.equal(g.turn, 2);
});

test('it is not legal to throw out of turn or move an unavailable value', () => {
  const g = twoPlayer();
  assert.throws(() => doThrow(g, 2, shellsOf(1)), /Not your turn/);
  doThrow(g, 0, shellsOf(1));
  assert.throws(() => applyMove(g, 0, 0, 5), /not available/);
  assert.throws(() => applyMove(g, 2, 0, 1), /Not your turn/);
});

test('landing on an opponent on an open cell captures it and earns an extra throw', () => {
  const g = twoPlayer();
  // Put a Bala piece on seat 0's route index 4 (an open cell).
  const target = cellOf(0, 4);
  const balaIdx = [...Array(FINAL).keys()].find((i) => {
    const c = cellOf(2, i);
    return c[0] === target[0] && c[1] === target[1];
  });
  g.pieces[2][0] = balaIdx;
  doThrow(g, 0, shellsOf(4));
  const m = movesFor(g, 0, 4).find((x) => x.pieceId === 0);
  assert.ok(m.capture);
  applyMove(g, 0, 0, 4);
  assert.equal(g.pieces[2][0], 0, 'captured piece goes back to its home');
  assert.equal(g.captures[0], 1);
  assert.equal(g.turn, 0, 'capture grants another throw');
  assert.equal(g.phase, 'throw');
});

test('safe cells cannot be captured on', () => {
  const g = twoPlayer();
  // Seat 2's home (0,3) is on seat 0's outer lap at index 12.
  g.pieces[0][0] = 10;
  doThrow(g, 0, shellsOf(2));
  const m = movesFor(g, 0, 2).find((x) => x.pieceId === 0);
  assert.deepEqual(m.cell, [0, 3]);
  assert.equal(m.capture, false);
  applyMove(g, 0, 0, 2);
  assert.equal(g.pieces[2].filter((i) => i === 0).length, 6);
  assert.equal(g.captures[0], 0);
});

test('a player must capture before entering the middle ring', () => {
  const g = twoPlayer();
  g.pieces[0][0] = OUTER_LAP_END;
  g.pieces[0][1] = 19;
  doThrow(g, 0, shellsOf(5));
  const moves = movesFor(g, 0, 5);
  assert.deepEqual(moves.map((m) => m.pieceId).sort(), [1, 2, 3, 4, 5]);
  assert.ok(!moves.some((m) => m.to >= MIDDLE_ENTRY));
  g.captures[0] = 1;
  assert.ok(movesFor(g, 0, 5).some((m) => m.pieceId === 0 && m.to === 29));
});

test('the rule can be switched off', () => {
  const g = twoPlayer({ requireCapture: false });
  g.pieces[0][0] = OUTER_LAP_END;
  doThrow(g, 0, shellsOf(1));
  assert.ok(movesFor(g, 0, 1).some((m) => m.pieceId === 0 && m.to === MIDDLE_ENTRY));
});

test('a throw with no legal move passes the turn', () => {
  const g = twoPlayer();
  g.captures[0] = 1;
  g.pieces[0] = Array(6).fill(FINAL - 1);
  doThrow(g, 0, shellsOf(4));
  assert.equal(g.turn, 2);
  assert.deepEqual(g.pending, []);
});

test('the centre needs an exact throw and the last piece home wins', () => {
  const g = twoPlayer({ pieces: 2 });
  g.captures[0] = 1;
  g.pieces[0] = [FINAL, FINAL - 2];
  doThrow(g, 0, shellsOf(3));
  assert.equal(g.turn, 2, 'overshoot is not allowed');
  doThrow(g, 2, shellsOf(1));
  applyMove(g, 2, 0, 1);
  doThrow(g, 0, shellsOf(2));
  applyMove(g, 0, 1, 2);
  assert.equal(g.phase, 'over');
  assert.deepEqual(g.winner.seats, [0]);
  assert.equal(g.winner.names[0], 'Asha');
  assert.throws(() => doThrow(g, 2, shellsOf(1)), /over/);
});

test('teams: partners are not captured and win together', () => {
  const g = createGame({ maxPlayers: 4, teams: true, pieces: 1 }, [
    { seat: 0, id: 'a', name: 'A' }, { seat: 1, id: 'b', name: 'B' },
    { seat: 2, id: 'c', name: 'C' }, { seat: 3, id: 'd', name: 'D' },
  ]);
  // Partner C sits on seat 0's route index 2.
  const target = cellOf(0, 2);
  const cIdx = [...Array(FINAL).keys()].find((i) => {
    const c = cellOf(2, i);
    return c[0] === target[0] && c[1] === target[1];
  });
  g.pieces[2][0] = cIdx;
  doThrow(g, 0, shellsOf(2));
  const m = movesFor(g, 0, 2)[0];
  assert.equal(m.capture, false);
  applyMove(g, 0, 0, 2);
  assert.equal(g.pieces[2][0], cIdx);
  assert.equal(g.turn, 1);
  // Seat 0 finishing alone does not win while C is out.
  g.pieces[0][0] = FINAL;
  g.captures[0] = 1;
  g.turn = 2; g.phase = 'throw';
  g.pieces[2][0] = FINAL - 1;
  doThrow(g, 2, shellsOf(1));
  applyMove(g, 2, 0, 1);
  assert.equal(g.phase, 'over');
  assert.deepEqual(g.winner.seats, [0, 2]);
});

test('a finished player is skipped in the turn order and skipTurn moves on', () => {
  const g = createGame({ maxPlayers: 3, pieces: 1 }, [
    { seat: 0, id: 'a', name: 'A' }, { seat: 1, id: 'b', name: 'B' }, { seat: 2, id: 'c', name: 'C' },
  ]);
  g.pieces[1][0] = FINAL;
  skipTurn(g);
  assert.equal(g.turn, 2);
  skipTurn(g);
  assert.equal(g.turn, 0);
});

test('a plain move can be taken back and played again with the same throw', () => {
  const g = twoPlayer();
  doThrow(g, 0, shellsOf(3), 1000);
  applyMove(g, 0, 0, 3, 1000);
  assert.equal(g.turn, 2, 'the turn had passed on');
  assert.ok(canUndo(g, 0, 2000));
  assert.ok(!canUndo(g, 2, 2000), 'only the mover may take it back');
  undoMove(g, 0, 2000);
  assert.equal(g.turn, 0);
  assert.equal(g.phase, 'move');
  assert.deepEqual(g.pending, [3]);
  assert.equal(g.pieces[0][0], 0);
  assert.equal(g.moveNo, 0);
  assert.equal(g.undoNo, 1);
  assert.equal(g.log.at(-1).text, 'took back the move');
  applyMove(g, 0, 1, 3, 2500);
  assert.equal(g.pieces[0][1], 3);
  assert.equal(g.turn, 2);
});

test('a move cannot be taken back after the window, after a throw, or by someone else', () => {
  const g = twoPlayer();
  doThrow(g, 0, shellsOf(3));
  applyMove(g, 0, 0, 3, 1000);
  assert.throws(() => undoMove(g, 2, 1500), /Only the player who moved/);
  assert.throws(() => undoMove(g, 0, 1000 + UNDO_WINDOW_MS + 1), /too late/);
  doThrow(g, 2, shellsOf(2));
  assert.equal(g.undo, null);
  assert.throws(() => undoMove(g, 0, 1500), /no move to take back/);
});

test('captures and pieces reaching the centre cannot be taken back', () => {
  const g = twoPlayer();
  const target = cellOf(0, 4);
  g.pieces[2][0] = [...Array(FINAL).keys()].find((i) => cellOf(2, i)[0] === target[0] && cellOf(2, i)[1] === target[1]);
  doThrow(g, 0, shellsOf(4));
  applyMove(g, 0, 0, 4);
  assert.equal(g.undo, null);

  const h = twoPlayer({ pieces: 2 });
  h.captures[0] = 1;
  h.pieces[0] = [FINAL - 2, 0];
  doThrow(h, 0, shellsOf(2));
  applyMove(h, 0, 0, 2);
  assert.equal(h.undo, null);
});
