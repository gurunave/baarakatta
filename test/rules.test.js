import test from 'node:test';
import assert from 'node:assert/strict';
import { FINAL, MIDDLE_ENTRY, cellOf, isSafe } from '../shared/board.js';
import {
  createGame, doThrow, applyMove, movesFor, legalMoves, throwValue, isBonusValue, seatsFor,
  normalizeOptions, skipTurn, undoMove, canUndo, leaveGame, randomShells, finishedCount,
  WAITING, KILLED, COINS, UNDO_WINDOW_MS, GameError,
} from '../shared/rules.js';

// Shells for a given throw: n mouths up, or none up for 12.
const sh = (n) => (n === 12 ? [0, 0, 0, 0, 0, 0] : [...Array(n).fill(1), ...Array(6 - n).fill(0)]);

const people = (n) => ['Asha', 'Bala', 'Chitra', 'Dev', 'Esha', 'Farid', 'Gita', 'Hari'].slice(0, n)
  .map((name) => ({ id: name[0].toLowerCase(), name }));

// Asha (a) at the bottom against Bala (b) at the top.
function duel() {
  return createGame({ teams: 2 }, people(2));
}

// A game where both players have already thrown their 1 and `coins` are on the board.
function started(state = duel()) {
  for (const seat of state.seats) for (const m of state.teams[seat].members) state.opened[m.id] = true;
  return state;
}

function place(state, seat, positions) {
  positions.forEach((index, id) => { state.pieces[seat][id] = index; });
}

// The route index, for `seat`, of the square that is `index` on the route of `other`.
function sameSquare(seat, other, index) {
  const target = cellOf(other, index);
  return [...Array(FINAL).keys()].find((i) => cellOf(seat, i)[0] === target[0] && cellOf(seat, i)[1] === target[1]);
}

test('throws: mouths up count 1-6, none up is 12; 1, 5, 6 and 12 earn another throw', () => {
  assert.equal(throwValue(sh(3)), 3);
  assert.equal(throwValue(sh(6)), 6);
  assert.equal(throwValue(sh(12)), 12);
  assert.deepEqual([1, 2, 3, 4, 5, 6, 12].filter(isBonusValue), [1, 5, 6, 12]);
});

test('options: two or four teams of equal size', () => {
  assert.deepEqual(normalizeOptions({}), { teams: 2, teamSize: 1, maxPlayers: 2 });
  assert.deepEqual(normalizeOptions({ teams: 4, teamSize: 2 }), { teams: 4, teamSize: 2, maxPlayers: 8 });
  assert.deepEqual(normalizeOptions({ teams: 3, teamSize: 9 }), { teams: 2, teamSize: 1, maxPlayers: 2 });
  assert.deepEqual(seatsFor(2), [0, 2]);
  assert.deepEqual(seatsFor(4), [0, 1, 2, 3]);
  assert.throws(() => createGame({ teams: 2 }, people(3)), /same number/);
  assert.throws(() => createGame({ teams: 4 }, people(2)), /each team/);
});

test('players are dealt round the teams and take turns to throw for their team', () => {
  const g = createGame({ teams: 2 }, people(4));
  assert.deepEqual(g.teams[0].members.map((m) => m.id), ['a', 'c']);
  assert.deepEqual(g.teams[2].members.map((m) => m.id), ['b', 'd']);
  const order = [];
  for (let i = 0; i < 6; i++) {
    order.push(g.thrower);
    doThrow(g, g.thrower, sh(3));
  }
  assert.deepEqual(order, ['a', 'b', 'c', 'd', 'a', 'b']);
});

test('all six coins start outside and nothing moves until the player throws a 1', () => {
  const g = duel();
  assert.deepEqual(g.pieces[0], Array(COINS).fill(WAITING));
  doThrow(g, 'a', sh(6)); // a 6 earns another throw but cannot be played
  assert.equal(g.thrower, 'a');
  assert.deepEqual(g.pending, []);
  doThrow(g, 'a', sh(4));
  assert.equal(g.thrower, 'b', 'the turn passes with nothing moved');
  assert.deepEqual(g.pieces[0], Array(COINS).fill(WAITING));
});

test('a 1 brings one coin to the home square and earns another throw', () => {
  const g = duel();
  doThrow(g, 'a', sh(1));
  assert.ok(g.opened.a);
  assert.equal(g.phase, 'throw');
  assert.deepEqual(g.pending, [1]);
  const moves = movesFor(g, 0, 1);
  assert.ok(moves.length && moves.every((m) => m.kind === 'enter'));
  applyMove(g, 'a', moves[0].pieceId, 1);
  assert.equal(g.pieces[0].filter((i) => i === 0).length, 1);
  assert.equal(g.thrower, 'a', 'still owes the extra throw');
  assert.equal(g.phase, 'throw');
});

test('each player needs their own 1, even when a team-mate has already started', () => {
  const g = createGame({ teams: 2 }, people(4));
  doThrow(g, 'a', sh(1));
  applyMove(g, 'a', 0, 1);
  doThrow(g, 'a', sh(3));
  applyMove(g, 'a', 0, 3);
  doThrow(g, 'b', sh(2));
  assert.equal(g.thrower, 'c');
  doThrow(g, 'c', sh(4));
  assert.equal(g.pieces[0][0], 3, 'Chitra has not thrown a 1, so the team coin stays put');
  assert.equal(g.thrower, 'd');
});

test('a 5 brings in every coin that is outside', () => {
  const g = started();
  place(g, 0, [0, WAITING, WAITING, WAITING, WAITING, WAITING]);
  doThrow(g, 'a', sh(5));
  const moves = movesFor(g, 0, 5);
  assert.equal(moves.length, 1, 'while coins are waiting, bringing them in comes first');
  assert.equal(moves[0].kind, 'enterAll');
  applyMove(g, 'a', moves[0].pieceId, 5);
  assert.deepEqual(g.pieces[0], [0, 0, 0, 0, 0, 0]);
});

test('bringing a killed coin back in is a choice, not a duty', () => {
  const g = started();
  place(g, 0, [10, KILLED, 0, 0, 0, 0]);
  doThrow(g, 'a', sh(1));
  const kinds = new Set(movesFor(g, 0, 1).map((m) => m.kind));
  assert.deepEqual([...kinds].sort(), ['enter', 'move']);
});

test('a plain square holds one coin; crossed squares hold any number', () => {
  const g = started();
  place(g, 0, [2, 0, 0, 0, 0, 0]);
  doThrow(g, 'a', sh(2));
  assert.ok(!movesFor(g, 0, 2).some((m) => m.from === 0), 'cannot land on its own coin on a plain square');
  g.pending = [12];
  g.phase = 'move';
  const home2 = movesFor(g, 0, 12).find((m) => m.from === 0);
  assert.deepEqual(home2.cell, [0, 3]);
  place(g, 0, [12, 0, 0, 0, 0, 0]);
  assert.ok(movesFor(g, 0, 12).some((m) => m.from === 0), 'two coins may share a crossed square');
});

test('landing on another team coin on a plain square kills it and earns a throw', () => {
  const g = started();
  place(g, 0, [1, 0, 0, 0, 0, 0]);
  place(g, 2, [sameSquare(2, 0, 4), 0, 0, 0, 0, 0]);
  doThrow(g, 'a', sh(3));
  applyMove(g, 'a', 0, 3);
  assert.equal(g.pieces[2][0], KILLED, 'the killed coin goes back outside');
  assert.equal(g.captures[0], 1);
  assert.equal(g.thrower, 'a');
  assert.equal(g.phase, 'throw', 'a kill earns another throw');
  assert.equal(g.undo, null, 'a kill cannot be taken back');
});

test('no coin is killed on a crossed square', () => {
  const g = started();
  place(g, 0, [10, 0, 0, 0, 0, 0]);
  place(g, 2, [0, 0, 0, 0, 0, 0]); // on its home, which is index 12 for the bottom team
  doThrow(g, 'a', sh(2));
  const m = movesFor(g, 0, 2).find((x) => x.from === 10);
  assert.deepEqual(m.cell, [0, 3]);
  assert.equal(m.capture, false);
});

test('when a kill is possible it must be played', () => {
  const g = started();
  place(g, 0, [1, 8, 0, 0, 0, 0]);
  place(g, 2, [sameSquare(2, 0, 4), 0, 0, 0, 0, 0]);
  doThrow(g, 'a', sh(3));
  const moves = legalMoves(g, 0);
  assert.equal(moves.length, 1);
  assert.ok(moves[0].capture && moves[0].pieceId === 0);
  assert.throws(() => applyMove(g, 'a', 1, 3), GameError);
});

test('a team must kill once before any coin leaves the outer ring', () => {
  const g = started();
  place(g, 0, [22, 5, 0, 0, 0, 0]);
  doThrow(g, 'a', sh(2));
  assert.ok(!movesFor(g, 0, 2).some((m) => m.to >= MIDDLE_ENTRY));
  g.captures[0] = 1;
  assert.ok(movesFor(g, 0, 2).some((m) => m.pieceId === 0 && m.to === MIDDLE_ENTRY));
});

test('a throw may be played before throwing again, or kept for later', () => {
  const g = started();
  place(g, 0, [0, 0, 0, 0, 0, 0]);
  doThrow(g, 'a', sh(6));
  doThrow(g, 'a', sh(12));
  assert.deepEqual(g.pending, [6, 12]);
  applyMove(g, 'a', 0, 12);
  assert.equal(g.phase, 'throw');
  doThrow(g, 'a', sh(2));
  assert.equal(g.phase, 'move');
  assert.deepEqual(g.pending, [6, 2]);
  applyMove(g, 'a', 1, 6);
  applyMove(g, 'a', 1, 2);
  assert.equal(g.pieces[0][1], 8);
  assert.equal(g.thrower, 'b');
});

test('the same number three times running cancels the whole turn', () => {
  for (const v of [1, 5, 6, 12]) {
    const g = started();
    place(g, 0, [0, 0, 0, 0, 0, 0]);
    doThrow(g, 'a', sh(v));
    doThrow(g, 'a', sh(v));
    const r = doThrow(g, 'a', sh(v));
    assert.ok(r.cancelled, `${v} three times`);
    assert.equal(g.thrower, 'b');
    assert.deepEqual(g.pending, []);
    assert.deepEqual(g.pieces[0], [0, 0, 0, 0, 0, 0], 'nothing was moved');
  }
});

test('moving a coin in between, or a mixed run, does not cancel the turn', () => {
  const g = started();
  place(g, 0, [0, 0, 0, 0, 0, 0]);
  doThrow(g, 'a', sh(6));
  doThrow(g, 'a', sh(6));
  applyMove(g, 'a', 0, 6);
  doThrow(g, 'a', sh(6));
  assert.equal(g.thrower, 'a');
  assert.deepEqual(g.pending, [6, 6]);

  const h = started();
  place(h, 0, [0, 0, 0, 0, 0, 0]);
  for (const v of [5, 6, 12, 1, 5]) doThrow(h, 'a', sh(v));
  assert.equal(h.thrower, 'a');
  assert.deepEqual(h.pending, [5, 6, 12, 1, 5]);
});

test('the centre needs an exact throw, and six coins home win the game', () => {
  const g = started();
  g.captures[0] = 1;
  place(g, 0, [FINAL, FINAL, FINAL, FINAL, FINAL, FINAL - 3]);
  doThrow(g, 'a', sh(4));
  assert.equal(g.thrower, 'b', 'a 4 overshoots');
  doThrow(g, 'b', sh(2));
  doThrow(g, 'a', sh(3));
  applyMove(g, 'a', 5, 3);
  assert.equal(g.phase, 'over');
  assert.deepEqual(g.winner.seats, [0]);
  assert.deepEqual(g.winner.names, ['Asha']);
  assert.equal(finishedCount(g, 0), 6);
  assert.throws(() => doThrow(g, 'b', sh(1)), /over/);
});

test('the last coin may not be left one step from the centre', () => {
  const g = started();
  g.captures[0] = 1;
  place(g, 0, [FINAL, FINAL, FINAL, FINAL, FINAL, FINAL - 3]);
  doThrow(g, 'a', sh(2));
  assert.equal(g.thrower, 'b', 'moving 2 would leave it needing a 1');

  const h = started();
  h.captures[0] = 1;
  place(h, 0, [FINAL, FINAL, FINAL, FINAL, FINAL - 1, FINAL - 4]);
  h.pending = [4];
  h.phase = 'move';
  assert.equal(legalMoves(h, 0).length, 0, 'nor may another coin finish and leave one stranded there');
  h.pending = [1];
  assert.ok(legalMoves(h, 0).some((m) => m.to === FINAL), 'the coin one step away can still finish while it is not the last');

  // If every coin still playing is already there, they may finish: a team is never stuck.
  const k = started();
  k.captures[0] = 1;
  place(k, 0, [FINAL, FINAL, FINAL, FINAL, FINAL - 1, FINAL - 1]);
  k.pending = [1];
  k.phase = 'move';
  assert.equal(legalMoves(k, 0).length, 2);
});

test('a plain move can be taken back and played again; a throw settles it', () => {
  const g = started();
  place(g, 0, [0, 0, 0, 0, 0, 0]);
  doThrow(g, 'a', sh(3));
  applyMove(g, 'a', 0, 3, 1000);
  assert.equal(g.thrower, 'b');
  assert.ok(canUndo(g, 'a', 2000) && !canUndo(g, 'b', 2000));
  assert.throws(() => undoMove(g, 'b', 1500), /Only the player who moved/);
  undoMove(g, 'a', 2000);
  assert.equal(g.thrower, 'a');
  assert.equal(g.phase, 'move');
  assert.deepEqual(g.pending, [3]);
  assert.equal(g.pieces[0][0], 0);
  assert.equal(g.log.at(-1).text, 'took back the move');
  applyMove(g, 'a', 1, 3, 3000);
  assert.throws(() => undoMove(g, 'a', 3000 + UNDO_WINDOW_MS + 1), /too late/);
  doThrow(g, 'b', sh(2));
  assert.equal(g.undo, null);
});

test('an absent player is skipped, and a team with nobody left leaves the board', () => {
  const g = createGame({ teams: 4 }, people(4));
  skipTurn(g);
  assert.equal(g.thrower, 'b');
  leaveGame(g, 'b');
  assert.deepEqual(g.seats, [0, 2, 3]);
  assert.equal(g.thrower, 'c');
  assert.equal(g.pieces[1], undefined);

  const d = createGame({ teams: 2 }, people(4));
  leaveGame(d, 'a');
  assert.equal(d.thrower, 'b', 'the leaver was to throw, so the turn passes');
  assert.deepEqual(d.teams[0].members.map((m) => m.id), ['c']);
  leaveGame(d, 'c');
  assert.equal(d.phase, 'over');
  assert.ok(d.winner.byDefault);
  assert.deepEqual(d.winner.names, ['Bala', 'Dev']);
});

test('whole games play out to a winner by legal moves alone', () => {
  for (const teams of [2, 4]) {
    for (let round = 0; round < 5; round++) {
      const g = createGame({ teams }, people(teams * 2));
      let steps = 0;
      while (g.phase !== 'over' && steps++ < 200000) {
        const moves = legalMoves(g, g.turn);
        // Throw whenever a throw is owed, except when a third equal throw would risk the turn.
        if (g.phase === 'throw' && !(g.run.count === 2 && moves.length)) {
          doThrow(g, g.thrower, randomShells());
        } else {
          assert.ok(moves.length, 'in the move phase there is always a legal move');
          const m = moves[Math.floor(Math.random() * moves.length)];
          applyMove(g, g.thrower, m.pieceId, m.value);
        }
        // No plain square ever holds two coins.
        const seen = new Set();
        for (const seat of g.seats) {
          for (const i of g.pieces[seat]) {
            if (i < 0 || i === FINAL) continue;
            const [r, c] = cellOf(seat, i);
            if (isSafe(r, c)) continue;
            assert.ok(!seen.has(`${r},${c}`), 'two coins on a plain square');
            seen.add(`${r},${c}`);
          }
        }
      }
      assert.equal(g.phase, 'over', `${teams} teams, round ${round}: no winner after ${steps} steps`);
      assert.equal(finishedCount(g, g.winner.seats[0]), COINS);
    }
  }
});
