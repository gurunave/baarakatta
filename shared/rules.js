// Game rules for Baarakatta. Pure functions over a plain state object so the
// same code runs on the server (authoritative) and wherever it is previewed.
//
// The rules, in short:
//   - 2 or 4 teams with the same number of players each. A team shares six
//     coins and its players take turns to throw.
//   - Six cowrie shells: the number lying mouth up is the throw (1-6); none up
//     is 12. A 1, 5, 6 or 12 earns another throw. The same number three times
//     running cancels the turn, unless a coin was moved in between.
//   - Coins start outside the board. A player cannot move anything until they
//     have thrown a 1 themselves. A 1 brings one coin in to the team's home
//     square; a 5 brings in every coin that is outside.
//   - A plain square holds one coin. Landing on another team's coin kills it:
//     it goes back outside. Crossed squares are safe and hold any number.
//   - A kill must be played when one is possible, and earns another throw. A
//     team must kill once before any of its coins may leave the outer ring.
//   - The centre needs an exact throw. The first team with all six coins in
//     the centre wins.

import { ROUTES, FINAL, MIDDLE_ENTRY, isSafe, cellOf, sameCell } from './board.js';

export const SHELL_COUNT = 6;
export const COINS = 6;

// Where a coin is when it is not on the board.
export const WAITING = -1; // has never come in
export const KILLED = -2;  // was sent back out by a kill

// Throws that earn another throw.
export const BONUS_THROWS = Object.freeze([1, 5, 6, 12]);

// How long after a move its player may still take it back.
export const UNDO_WINDOW_MS = 10000;

export const MAX_TEAM_SIZE = 4;

export const DEFAULT_OPTIONS = Object.freeze({
  teams: 2,      // 2 or 4
  teamSize: 1,   // players in each team
  maxPlayers: 2, // teams x teamSize
});

export class GameError extends Error {}

export function normalizeOptions(raw = {}) {
  const teams = Number(raw.teams) === 4 ? 4 : 2;
  const size = Number(raw.teamSize);
  const teamSize = Number.isInteger(size) && size >= 1 && size <= MAX_TEAM_SIZE ? size : 1;
  return { teams, teamSize, maxPlayers: teams * teamSize };
}

// Two teams sit opposite each other.
export function seatsFor(teams) {
  return teams === 4 ? [0, 1, 2, 3] : [0, 2];
}

// Cowrie shells: 1 = mouth up, 0 = mouth down.
export function throwValue(shells) {
  const ups = shells.filter(Boolean).length;
  return ups === 0 ? 12 : ups;
}

export function isBonusValue(value) {
  return BONUS_THROWS.includes(value);
}

export function randomShells(random = Math.random) {
  return Array.from({ length: SHELL_COUNT }, () => (random() < 0.5 ? 1 : 0));
}

// players: [{ id, name }] in joining order. They are dealt round the teams in
// turn, so with two teams the 1st and 3rd to join play together.
export function createGame(options, players) {
  const teamCount = Number(options?.teams) === 4 ? 4 : 2;
  if (players.length < teamCount) throw new GameError('Need at least one player in each team');
  if (players.length % teamCount !== 0) throw new GameError('Each team needs the same number of players');
  const opts = { teams: teamCount, teamSize: players.length / teamCount, maxPlayers: players.length };
  const seats = seatsFor(teamCount);
  const teams = Object.fromEntries(seats.map((s) => [s, { members: [], next: 0 }]));
  players.forEach((p, i) => teams[seats[i % teamCount]].members.push({ id: p.id, name: p.name }));
  const state = {
    options: opts,
    seats,
    teams,
    pieces: Object.fromEntries(seats.map((s) => [s, Array(COINS).fill(WAITING)])),
    captures: Object.fromEntries(seats.map((s) => [s, 0])),
    opened: {},       // ids of players who have thrown their 1
    turn: seats[0],
    thrower: null,    // id of the player whose throw it is
    phase: 'throw',   // 'throw' | 'move' | 'over'
    pending: [],
    extraThrows: 0,
    run: { value: null, count: 0 }, // the same number thrown in a row, with no move in between
    lastThrow: null,
    lastMove: null,
    winner: null,
    turnNo: 1,
    throwNo: 0,
    moveNo: 0,
    undo: null, // { by, seat, at, prev } while the last move can still be taken back
    undoNo: 0,
    log: [],
  };
  beginTurn(state, seats[0]);
  log(state, null, 'Game started');
  return state;
}

function log(state, seat, text) {
  const by = seat == null ? null : nameOfThrower(state);
  state.log.push({ seat, by, text, turnNo: state.turnNo });
  if (state.log.length > 40) state.log.splice(0, state.log.length - 40);
}

export function seatOfPlayer(state, playerId) {
  for (const seat of state.seats) {
    if (state.teams[seat].members.some((m) => m.id === playerId)) return seat;
  }
  return null;
}

export function nameOfThrower(state) {
  const team = state.teams[state.turn];
  return team?.members.find((m) => m.id === state.thrower)?.name ?? null;
}

export function teamNames(state, seat) {
  return state.teams[seat].members.map((m) => m.name);
}

export function hasFinished(state, seat) {
  return state.pieces[seat].every((i) => i === FINAL);
}

export function finishedCount(state, seat) {
  return state.pieces[seat].filter((i) => i === FINAL).length;
}

export function outsideCount(state, seat) {
  return state.pieces[seat].filter((i) => i < 0).length;
}

// Every coin standing on [r, c].
export function occupants(state, r, c) {
  const out = [];
  for (const seat of state.seats) {
    state.pieces[seat].forEach((index, pieceId) => {
      if (index < 0) return;
      const cell = cellOf(seat, index);
      if (cell[0] === r && cell[1] === c) out.push({ seat, pieceId, index });
    });
  }
  return out;
}

// A team's last coin may not be left one step from the centre, where only a 1
// could finish it. The exception is when every coin still playing is already
// there, so that the team is never stuck.
function strandsLastCoin(pieces, pieceId, to) {
  const before = pieces.filter((i) => i !== FINAL);
  if (before.every((i) => i === FINAL - 1)) return false;
  const after = pieces.map((i, id) => (id === pieceId ? to : i)).filter((i) => i !== FINAL);
  return after.length === 1 && after[0] === FINAL - 1;
}

// Everything `seat` could do with one throw of `value`, before the rules about
// what must be played first.
function candidateMoves(state, seat, value) {
  const pieces = state.pieces[seat];
  const out = [];
  const outside = pieces.map((i, id) => (i < 0 ? id : -1)).filter((id) => id >= 0);
  const home = cellOf(seat, 0);
  if (value === 1) {
    for (const pieceId of outside) {
      out.push({ kind: 'enter', pieceId, from: pieces[pieceId], to: 0, cell: home, capture: false, captures: [], enters: [pieceId] });
    }
  }
  if (value === 5 && outside.length) {
    out.push({ kind: 'enterAll', pieceId: outside[0], from: pieces[outside[0]], to: 0, cell: home, capture: false, captures: [], enters: outside });
  }
  pieces.forEach((from, pieceId) => {
    if (from < 0 || from === FINAL) return;
    const to = from + value;
    if (to > FINAL) return;
    if (to >= MIDDLE_ENTRY && state.captures[seat] === 0) return;
    if (strandsLastCoin(pieces, pieceId, to)) return;
    const cell = cellOf(seat, to);
    let captures = [];
    if (to !== FINAL && !isSafe(cell[0], cell[1])) {
      const there = occupants(state, cell[0], cell[1]);
      if (there.some((o) => o.seat === seat)) return; // one coin to a plain square
      captures = there;
    }
    out.push({ kind: 'move', pieceId, from, to, cell, capture: captures.length > 0, captures, enters: [] });
  });
  return out;
}

// Every move `seat` may make now, each tagged with the throw it uses.
//   1. If a kill is possible, a kill must be played.
//   2. Otherwise, while coins that have never come in are waiting and a 1 or 5
//      is in hand, bringing them in comes first.
export function legalMoves(state, seat) {
  if (!state.seats.includes(seat)) return [];
  const all = [];
  for (const value of new Set(state.pending)) {
    for (const m of candidateMoves(state, seat, value)) all.push({ ...m, value });
  }
  const kills = all.filter((m) => m.capture);
  if (kills.length) return kills;
  if (state.pieces[seat].includes(WAITING)) {
    const entering = all.filter((m) => m.kind !== 'move' && m.enters.some((id) => state.pieces[seat][id] === WAITING));
    if (entering.length) return entering;
  }
  return all;
}

export function movesFor(state, seat, value) {
  return legalMoves(state, seat).filter((m) => m.value === value);
}

export function usableValues(state, seat) {
  const usable = new Set(legalMoves(state, seat).map((m) => m.value));
  return state.pending.filter((v) => usable.has(v));
}

// Hands the turn to `seat`; its players throw in rotation.
function beginTurn(state, seat) {
  const team = state.teams[seat];
  state.turn = seat;
  state.thrower = team.members[team.next % team.members.length].id;
  team.next = (team.next + 1) % team.members.length;
  state.phase = 'throw';
  state.pending = [];
  state.extraThrows = 0;
  state.run = { value: null, count: 0 };
}

function advanceTurn(state) {
  const order = state.seats;
  const i = order.indexOf(state.turn);
  let next = state.turn;
  for (let k = 1; k <= order.length; k++) {
    const s = order[(i + k) % order.length];
    if (!hasFinished(state, s)) {
      next = s;
      break;
    }
  }
  beginTurn(state, next);
  state.turnNo += 1;
}

// Everything a move can change, copied so the move can be taken back.
function snapshot(state) {
  return JSON.parse(JSON.stringify({
    pieces: state.pieces,
    captures: state.captures,
    teams: state.teams,
    turn: state.turn,
    thrower: state.thrower,
    phase: state.phase,
    pending: state.pending,
    extraThrows: state.extraThrows,
    run: state.run,
    turnNo: state.turnNo,
    moveNo: state.moveNo,
    lastMove: state.lastMove,
    log: state.log,
  }));
}

// Decide what happens next once every throw of the turn has been made.
function settle(state) {
  const seat = state.turn;
  if (state.winner) {
    state.phase = 'over';
    return;
  }
  if (state.pending.length && legalMoves(state, seat).length) {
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

export function doThrow(state, playerId, shells) {
  if (state.phase === 'over') throw new GameError('The game is over');
  if (state.thrower !== playerId) throw new GameError('Not your turn');
  if (state.phase !== 'throw') throw new GameError('Move a coin first');
  if (!Array.isArray(shells) || shells.length !== SHELL_COUNT) throw new GameError('Bad throw');
  const seat = state.turn;
  const value = throwValue(shells);
  const bonus = isBonusValue(value);
  state.undo = null; // a new throw settles the move before it
  state.throwNo += 1;
  state.lastThrow = { seat, by: playerId, shells: shells.map((s) => (s ? 1 : 0)), value, bonus, turnNo: state.turnNo, n: state.throwNo };
  state.run = state.run.value === value ? { value, count: state.run.count + 1 } : { value, count: 1 };

  if (state.run.count >= 3) {
    log(state, seat, `threw ${value} three times — turn cancelled`);
    advanceTurn(state);
    return { value, bonus, cancelled: true };
  }

  if (!state.opened[playerId]) {
    if (value !== 1) {
      log(state, seat, `threw ${value} — needs a 1 to start`);
      if (!bonus) settle(state);
      return { value, bonus };
    }
    state.opened[playerId] = true;
  }

  state.pending.push(value);
  log(state, seat, bonus ? `threw ${value} — throws again!` : `threw ${value}`);
  if (bonus) return { value, bonus }; // may move a coin now, or throw first
  state.phase = 'move';
  settle(state);
  return { value, bonus };
}

export function findMove(state, seat, pieceId, value) {
  return movesFor(state, seat, value).find((m) => m.pieceId === pieceId || m.enters.includes(pieceId)) || null;
}

export function applyMove(state, playerId, pieceId, value, now = Date.now()) {
  if (state.phase === 'over') throw new GameError('The game is over');
  if (state.thrower !== playerId) throw new GameError('Not your turn');
  const seat = state.turn;
  const vi = state.pending.indexOf(value);
  if (vi < 0) throw new GameError(state.pending.length ? 'That throw is not available' : 'Throw the shells first');
  const move = findMove(state, seat, pieceId, value);
  if (!move) throw new GameError('That coin cannot move ' + value);
  const owesThrow = state.phase === 'throw';

  // A plain move can be taken back for a short while. A kill, or a coin
  // reaching the centre, cannot: other players have already seen and felt it.
  const undoable = !move.capture && move.to !== FINAL;
  state.undo = undoable ? { by: playerId, seat, at: now, prev: snapshot(state) } : null;

  state.pending.splice(vi, 1);
  state.run = { value: null, count: 0 }; // a coin was moved: the run of equal throws starts again
  const captured = [];
  for (const o of move.captures) {
    state.pieces[o.seat][o.pieceId] = KILLED;
    state.captures[seat] += 1;
    captured.push(o);
  }
  if (move.kind === 'move') state.pieces[seat][move.pieceId] = move.to;
  else for (const id of move.enters) state.pieces[seat][id] = 0;
  state.moveNo += 1;
  state.lastMove = {
    seat, by: playerId, kind: move.kind, pieceId: move.pieceId, from: move.from, to: move.to, value,
    captured, entered: move.enters, turnNo: state.turnNo, n: state.moveNo,
  };

  if (move.kind !== 'move') {
    log(state, seat, move.enters.length === 1 ? 'brought a coin in' : `brought ${move.enters.length} coins in`);
  } else if (captured.length) {
    log(state, seat, 'killed a coin');
    state.extraThrows += 1;
  } else {
    log(state, seat, `moved ${value}`);
  }

  if (move.to === FINAL) {
    log(state, seat, `brought a coin home (${finishedCount(state, seat)}/${COINS})`);
    if (hasFinished(state, seat)) {
      state.winner = { team: seat, seats: [seat], names: teamNames(state, seat) };
      log(state, seat, 'wins the game!');
      state.phase = 'over';
      state.pending = [];
      return { move, captured, finished: true };
    }
  }

  if (!owesThrow) settle(state); // otherwise the player still has a throw to make
  return { move, captured, finished: move.to === FINAL };
}

export function canUndo(state, playerId, now = Date.now()) {
  const u = state.undo;
  return Boolean(u) && state.phase !== 'over' && u.by === playerId && now - u.at <= UNDO_WINDOW_MS;
}

// Takes back the last move: the coin returns and its player chooses again
// with the same throw.
export function undoMove(state, playerId, now = Date.now()) {
  const u = state.undo;
  if (!u || state.phase === 'over') throw new GameError('There is no move to take back');
  if (u.by !== playerId) throw new GameError('Only the player who moved can take it back');
  if (now - u.at > UNDO_WINDOW_MS) throw new GameError('It is too late to take that move back');
  Object.assign(state, u.prev);
  state.undo = null;
  state.undoNo = (state.undoNo || 0) + 1;
  log(state, u.seat, 'took back the move');
}

// Used when the player to throw has gone away.
export function skipTurn(state) {
  if (state.phase === 'over') return;
  state.undo = null;
  log(state, state.turn, 'was away — turn skipped');
  advanceTurn(state);
}

// A player leaves a game in progress. Their team plays on without them; a
// team with nobody left is taken off the board, and the last team standing wins.
export function leaveGame(state, playerId) {
  const seat = seatOfPlayer(state, playerId);
  if (seat == null || state.phase === 'over') return;
  state.undo = null; // a saved position would bring the leaver back
  const team = state.teams[seat];
  const wasThrower = state.thrower === playerId;
  const name = team.members.find((m) => m.id === playerId).name;
  team.members = team.members.filter((m) => m.id !== playerId);
  team.next = team.members.length ? team.next % team.members.length : 0;
  state.log.push({ seat, by: name, text: 'left the game', turnNo: state.turnNo });
  if (team.members.length) {
    if (wasThrower) advanceTurn(state);
    return;
  }
  const remaining = state.seats.filter((s) => s !== seat);
  if (remaining.length === 1) {
    const w = remaining[0];
    state.winner = { team: w, seats: [w], names: teamNames(state, w), byDefault: true };
    state.phase = 'over';
    state.pending = [];
    state.log.push({ seat: w, by: null, text: 'wins — everyone else left', turnNo: state.turnNo });
    return;
  }
  if (state.turn === seat) advanceTurn(state);
  state.seats = remaining;
  delete state.teams[seat];
  delete state.pieces[seat];
  delete state.captures[seat];
}

export function describeCell(seat, index) {
  const cell = cellOf(seat, index);
  return { cell, safe: isSafe(cell[0], cell[1]), sameAsHome: sameCell(cell, ROUTES[seat][0]) };
}
