// Game rules for Baarakatta. Pure functions over a plain state object so the
// same code runs on the server (authoritative) and in the browser (previews,
// highlights and local pass-and-play).

import { ROUTES, FINAL, MIDDLE_ENTRY, isSafe, cellOf, sameCell } from './board.js';

export const SHELL_COUNT = 6;

// How long after a move its player may still take it back.
export const UNDO_WINDOW_MS = 10000;

export const DEFAULT_OPTIONS = Object.freeze({
  maxPlayers: 2,        // 2, 3 or 4
  pieces: 6,            // pieces per player
  teams: false,         // 4 players only: South+North vs East+West
  requireCapture: true, // must capture before any piece may leave the outer ring
  captureBonus: true,   // a capture earns an extra throw
});

export class GameError extends Error {}

export function normalizeOptions(raw = {}) {
  const o = { ...DEFAULT_OPTIONS };
  const maxPlayers = Number(raw.maxPlayers);
  if ([2, 3, 4].includes(maxPlayers)) o.maxPlayers = maxPlayers;
  const pieces = Number(raw.pieces);
  if (Number.isInteger(pieces) && pieces >= 1 && pieces <= 6) o.pieces = pieces;
  o.teams = Boolean(raw.teams) && o.maxPlayers === 4;
  if (raw.requireCapture !== undefined) o.requireCapture = Boolean(raw.requireCapture);
  if (raw.captureBonus !== undefined) o.captureBonus = Boolean(raw.captureBonus);
  return o;
}

// Seats for n players: two players sit opposite each other.
export function seatsFor(n) {
  if (n === 2) return [0, 2];
  if (n === 3) return [0, 1, 2];
  return [0, 1, 2, 3];
}

// Cowrie shells: 1 = mouth up, 0 = mouth down.
export function throwValue(shells) {
  const ups = shells.filter(Boolean).length;
  return ups === 0 ? 12 : ups;
}

export function isBonusThrow(shells) {
  const ups = shells.filter(Boolean).length;
  return ups === 0 || ups === SHELL_COUNT;
}

export function randomShells(random = Math.random) {
  return Array.from({ length: SHELL_COUNT }, () => (random() < 0.5 ? 1 : 0));
}

// players: [{ seat, name, id }]
export function createGame(options, players) {
  const opts = normalizeOptions(options);
  const seats = players.map((p) => p.seat).sort((a, b) => a - b);
  if (seats.length < 2) throw new GameError('Need at least two players');
  if (opts.teams && seats.length !== 4) opts.teams = false;
  const state = {
    options: opts,
    seats,
    players: Object.fromEntries(players.map((p) => [p.seat, { id: p.id, name: p.name }])),
    pieces: Object.fromEntries(seats.map((s) => [s, Array(opts.pieces).fill(0)])),
    captures: Object.fromEntries(seats.map((s) => [s, 0])),
    turn: seats[0],
    phase: 'throw', // 'throw' | 'move' | 'over'
    pending: [],
    extraThrows: 0,
    lastThrow: null,
    lastMove: null,
    winner: null,
    turnNo: 1,
    throwNo: 0,
    moveNo: 0,
    undo: null, // { seat, at, prev } while the last move can still be taken back
    undoNo: 0,
    log: [],
  };
  log(state, null, 'Game started');
  return state;
}

function log(state, seat, text) {
  state.log.push({ seat, text, turnNo: state.turnNo });
  if (state.log.length > 40) state.log.splice(0, state.log.length - 40);
}

export function teamOf(state, seat) {
  return state.options.teams ? seat % 2 : seat;
}

export function sameSide(state, a, b) {
  return teamOf(state, a) === teamOf(state, b);
}

export function sideSeats(state, seat) {
  return state.seats.filter((s) => sameSide(state, s, seat));
}

export function sideCaptures(state, seat) {
  return sideSeats(state, seat).reduce((n, s) => n + state.captures[s], 0);
}

export function hasFinished(state, seat) {
  return state.pieces[seat].every((i) => i === FINAL);
}

export function sideFinished(state, seat) {
  return sideSeats(state, seat).every((s) => hasFinished(state, s));
}

export function finishedCount(state, seat) {
  return state.pieces[seat].filter((i) => i === FINAL).length;
}

// Every piece standing on [r, c].
export function occupants(state, r, c) {
  const out = [];
  for (const seat of state.seats) {
    state.pieces[seat].forEach((index, pieceId) => {
      const cell = cellOf(seat, index);
      if (cell[0] === r && cell[1] === c) out.push({ seat, pieceId, index });
    });
  }
  return out;
}

// All legal moves for `seat` using throw `value`.
export function movesFor(state, seat, value) {
  if (!state.seats.includes(seat)) return [];
  const out = [];
  state.pieces[seat].forEach((from, pieceId) => {
    if (from === FINAL) return;
    const to = from + value;
    if (to > FINAL) return;
    if (state.options.requireCapture && to >= MIDDLE_ENTRY && sideCaptures(state, seat) === 0) return;
    const cell = cellOf(seat, to);
    const enemies = occupants(state, cell[0], cell[1]).filter((o) => !sameSide(state, o.seat, seat));
    const capture = enemies.length > 0 && !isSafe(cell[0], cell[1]);
    out.push({ pieceId, from, to, cell, capture, captures: capture ? enemies : [] });
  });
  return out;
}

export function usableValues(state, seat) {
  return state.pending.filter((v) => movesFor(state, seat, v).length > 0);
}

function anyLegal(state, seat) {
  return usableValues(state, seat).length > 0;
}

function advanceTurn(state) {
  const order = state.seats;
  const i = order.indexOf(state.turn);
  for (let k = 1; k <= order.length; k++) {
    const s = order[(i + k) % order.length];
    if (!hasFinished(state, s)) {
      state.turn = s;
      break;
    }
  }
  state.phase = 'throw';
  state.pending = [];
  state.extraThrows = 0;
  state.turnNo += 1;
}

// Everything a move can change, copied so the move can be taken back.
function snapshot(state) {
  return JSON.parse(JSON.stringify({
    pieces: state.pieces,
    captures: state.captures,
    turn: state.turn,
    phase: state.phase,
    pending: state.pending,
    extraThrows: state.extraThrows,
    turnNo: state.turnNo,
    moveNo: state.moveNo,
    lastMove: state.lastMove,
    log: state.log,
  }));
}

// Decide what happens next once we are in the move phase.
function settle(state) {
  const seat = state.turn;
  if (state.winner) {
    state.phase = 'over';
    return;
  }
  if (state.pending.length && anyLegal(state, seat)) {
    state.phase = 'move';
    return;
  }
  if (state.pending.length) {
    log(state, seat, `cannot use ${state.pending.join(', ')}`);
    state.pending = [];
  }
  if (state.extraThrows > 0) {
    state.extraThrows -= 1;
    state.phase = 'throw';
    log(state, seat, 'earns an extra throw');
    return;
  }
  advanceTurn(state);
}

export function doThrow(state, seat, shells) {
  if (state.phase === 'over') throw new GameError('The game is over');
  if (state.turn !== seat) throw new GameError('Not your turn');
  if (state.phase !== 'throw') throw new GameError('Move a piece first');
  if (!Array.isArray(shells) || shells.length !== SHELL_COUNT) throw new GameError('Bad throw');
  const value = throwValue(shells);
  const bonus = isBonusThrow(shells);
  state.undo = null; // a new throw settles the move before it
  state.throwNo += 1;
  state.lastThrow = { seat, shells: shells.map((s) => (s ? 1 : 0)), value, bonus, turnNo: state.turnNo, n: state.throwNo };
  state.pending.push(value);
  log(state, seat, bonus ? `threw ${value} — throws again!` : `threw ${value}`);
  if (bonus) return { value, bonus }; // stay in the throw phase
  state.phase = 'move';
  settle(state);
  return { value, bonus };
}

export function findMove(state, seat, pieceId, value) {
  return movesFor(state, seat, value).find((m) => m.pieceId === pieceId) || null;
}

export function applyMove(state, seat, pieceId, value, now = Date.now()) {
  if (state.phase === 'over') throw new GameError('The game is over');
  if (state.turn !== seat) throw new GameError('Not your turn');
  if (state.phase !== 'move') throw new GameError('Throw the shells first');
  const vi = state.pending.indexOf(value);
  if (vi < 0) throw new GameError('That throw is not available');
  const move = findMove(state, seat, pieceId, value);
  if (!move) throw new GameError('That piece cannot move ' + value);

  // A plain move can be taken back for a short while. A capture, or a piece
  // reaching the centre, cannot: other players have already seen and felt it.
  const undoable = move.captures.length === 0 && move.to !== FINAL;
  state.undo = undoable ? { seat, at: now, prev: snapshot(state) } : null;

  state.pending.splice(vi, 1);
  const captured = [];
  for (const o of move.captures) {
    state.pieces[o.seat][o.pieceId] = 0;
    state.captures[seat] += 1;
    captured.push(o);
  }
  state.pieces[seat][pieceId] = move.to;
  state.moveNo += 1;
  state.lastMove = { seat, pieceId, from: move.from, to: move.to, value, captured, turnNo: state.turnNo, n: state.moveNo };

  if (captured.length) {
    const victims = [...new Set(captured.map((c) => state.players[c.seat]?.name || `seat ${c.seat}`))];
    log(state, seat, `captured ${captured.length === 1 ? 'a piece' : captured.length + ' pieces'} of ${victims.join(' & ')}`);
    if (state.options.captureBonus) state.extraThrows += 1;
  } else {
    log(state, seat, `moved ${value}`);
  }

  if (move.to === FINAL) {
    log(state, seat, `brought a piece home (${finishedCount(state, seat)}/${state.options.pieces})`);
    if (sideFinished(state, seat)) {
      const seats = sideSeats(state, seat);
      state.winner = { team: teamOf(state, seat), seats, names: seats.map((s) => state.players[s].name) };
      log(state, seat, 'wins the game!');
      state.phase = 'over';
      state.pending = [];
      return { move, captured, finished: true };
    }
  }

  settle(state);
  return { move, captured, finished: move.to === FINAL };
}

export function canUndo(state, seat, now = Date.now()) {
  const u = state.undo;
  return Boolean(u) && state.phase !== 'over' && u.seat === seat && now - u.at <= UNDO_WINDOW_MS;
}

// Takes back the last move: the piece returns and its player chooses again
// with the same throw.
export function undoMove(state, seat, now = Date.now()) {
  const u = state.undo;
  if (!u || state.phase === 'over') throw new GameError('There is no move to take back');
  if (u.seat !== seat) throw new GameError('Only the player who moved can take it back');
  if (now - u.at > UNDO_WINDOW_MS) throw new GameError('It is too late to take that move back');
  Object.assign(state, u.prev);
  state.undo = null;
  state.undoNo = (state.undoNo || 0) + 1;
  log(state, seat, 'took back the move');
}

// Used when the player to move has gone away.
export function skipTurn(state) {
  if (state.phase === 'over') return;
  state.undo = null;
  log(state, state.turn, 'was away — turn skipped');
  advanceTurn(state);
}

export function describeCell(seat, index) {
  const cell = cellOf(seat, index);
  return { cell, safe: isSafe(cell[0], cell[1]), sameAsHome: sameCell(cell, ROUTES[seat][0]) };
}
