// Baarakatta game backend as a Supabase Edge Function.
//
// The whole room (players, options, game state) is one row in public.rooms;
// clients watch that row over Supabase Realtime and send actions here. Every
// throw and move is validated with the same shared rules module the browser
// uses, so the browser can never cheat. Deploy with the files under ./shared
// copied from the repository's top-level shared/ directory.

import { createClient } from 'npm:@supabase/supabase-js@2';
import {
  createGame, doThrow, applyMove, undoMove, skipTurn, seatsFor, normalizeOptions, randomShells, GameError,
} from './shared/rules.js';

const AWAY_MS = 40_000;        // no heartbeat for this long = shown as away
const AWAY_SKIP_MS = 45_000;   // an away player's turn is skipped after this long
const MAX_NAME = 16;
const CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

type Player = { id: string; name: string; seat: number | null; last_seen: number };
type Room = {
  code: string; status: string; host_id: string | null; options: any;
  players: Player[]; state: any; version: number;
};

class Conflict extends Error {}

const now = () => Date.now();
const rand = (n: number) => crypto.getRandomValues(new Uint32Array(1))[0] % n;
const hex = (bytes: number) => Array.from(crypto.getRandomValues(new Uint8Array(bytes)), (b) => b.toString(16).padStart(2, '0')).join('');

function cleanName(raw: unknown, fallback = 'Player') {
  const s = String(raw ?? '').replace(/\s+/g, ' ').trim().slice(0, MAX_NAME);
  return s || fallback;
}

function newCode() {
  let code = '';
  for (let i = 0; i < 4; i++) code += CODE_ALPHABET[rand(CODE_ALPHABET.length)];
  return code;
}

function view(room: Room) {
  const t = now();
  return {
    code: room.code,
    status: room.status,
    options: room.options,
    hostId: room.host_id,
    players: room.players.map((p) => ({ id: p.id, name: p.name, seat: p.seat, connected: t - p.last_seen < AWAY_MS })),
  };
}

function reply(room: Room | null, extra: Record<string, unknown> = {}) {
  return { ...extra, room: room ? view(room) : null, game: room?.state ?? null };
}

async function loadRoom(code: string): Promise<Room | null> {
  const { data, error } = await db.from('rooms').select('*').eq('code', code).maybeSingle();
  if (error) throw error;
  return data as Room | null;
}

async function saveRoom(room: Room) {
  const { data, error } = await db.from('rooms')
    .update({
      status: room.status, host_id: room.host_id, options: room.options,
      players: room.players, state: room.state, version: room.version + 1,
      updated_at: new Date().toISOString(),
    })
    .eq('code', room.code).eq('version', room.version).select('code');
  if (error) throw error;
  if (!data || !data.length) throw new Conflict();
  room.version += 1;
}

async function deleteRoom(code: string) {
  await db.from('rooms').delete().eq('code', code);
}

async function tokenFor(token: unknown) {
  if (!token) return null;
  const { data } = await db.from('players').select('code, player_id').eq('token', String(token)).maybeSingle();
  return data as { code: string; player_id: string } | null;
}

function startGame(room: Room) {
  const seats = seatsFor(room.players.length);
  room.players.forEach((p, i) => { p.seat = seats[i]; });
  room.state = createGame(room.options, room.players.map((p) => ({ seat: p.seat, id: p.id, name: p.name })));
  room.options = room.state.options;
  room.status = 'playing';
}

// Skip the turn of a player who has been away too long. Runs on every request.
function housekeeping(room: Room) {
  const g = room.state;
  if (room.status !== 'playing' || !g || g.phase === 'over') return;
  const current = room.players.find((p) => p.seat === g.turn);
  if (current && now() - current.last_seen > AWAY_SKIP_MS) {
    skipTurn(g);
    current.last_seen = now() - AWAY_MS; // still away, but gets another window before the next skip
  }
}

function afterGame(room: Room) {
  if (room.state && room.state.phase === 'over') room.status = 'over';
}

// ---- actions that do not need an existing membership ----

async function create(body: any) {
  const options = normalizeOptions(body.options);
  const player: Player = { id: hex(6), name: cleanName(body.name), seat: null, last_seen: now() };
  const token = hex(18);
  for (let attempt = 0; attempt < 5; attempt++) {
    const code = newCode();
    const { error } = await db.from('rooms').insert({
      code, status: 'lobby', host_id: player.id, options, players: [player], state: null, version: 0,
    });
    if (error && error.code === '23505') continue; // code already taken
    if (error) throw error;
    await db.from('players').insert({ token, code, player_id: player.id });
    const room = await loadRoom(code);
    return reply(room, { token, playerId: player.id, code });
  }
  throw new GameError('Could not create a room, please try again');
}

async function join(body: any) {
  const code = String(body.code || '').toUpperCase().trim();
  for (let attempt = 0; attempt < 3; attempt++) {
    const room = await loadRoom(code);
    if (!room) throw new GameError('No room with code ' + (code || '?'));
    if (room.status !== 'lobby') throw new GameError('That game has already started');
    if (room.players.length >= room.options.maxPlayers) throw new GameError('That room is full');
    const player: Player = { id: hex(6), name: cleanName(body.name), seat: null, last_seen: now() };
    room.players.push(player);
    try {
      await saveRoom(room);
    } catch (e) {
      if (e instanceof Conflict) continue;
      throw e;
    }
    const token = hex(18);
    await db.from('players').insert({ token, code, player_id: player.id });
    return reply(room, { token, playerId: player.id, code });
  }
  throw new GameError('The room is busy, please try again');
}

// ---- actions by a member of a room ----

type Ctx = { room: Room; me: Player; body: any };

const handlers: Record<string, (ctx: Ctx) => Record<string, unknown> | void> = {
  hello() {},
  ping() {},
  get() {},

  options({ room, me, body }) {
    if (room.host_id !== me.id) throw new GameError('Only the host can change settings');
    if (room.status !== 'lobby') throw new GameError('The game has already started');
    const opts = normalizeOptions({ ...room.options, ...body.options });
    if (opts.maxPlayers < room.players.length) throw new GameError('Too many players already joined');
    room.options = opts;
  },

  start({ room, me }) {
    if (room.host_id !== me.id) throw new GameError('Only the host can start');
    if (room.status !== 'lobby') throw new GameError('Already started');
    if (room.players.length < 2) throw new GameError('Need at least two players');
    startGame(room);
  },

  throw({ room, me }) {
    if (!room.state) throw new GameError('No game in progress');
    doThrow(room.state, me.seat, randomShells(() => rand(2) / 2 + 0.25));
    afterGame(room);
  },

  move({ room, me, body }) {
    if (!room.state) throw new GameError('No game in progress');
    applyMove(room.state, me.seat, Number(body.pieceId), Number(body.value));
    afterGame(room);
  },

  undo({ room, me }) {
    if (!room.state) throw new GameError('No game in progress');
    undoMove(room.state, me.seat);
  },

  rematch({ room, me }) {
    if (!room.state) throw new GameError('No game to replay');
    if (room.host_id !== me.id) throw new GameError('Only the host can start a rematch');
    if (room.state.phase !== 'over') throw new GameError('The game is still running');
    const t = now();
    room.players = room.players.filter((p) => t - p.last_seen < AWAY_MS);
    if (!room.players.some((p) => p.id === room.host_id)) room.host_id = room.players[0]?.id ?? null;
    if (room.players.length < 2) {
      room.status = 'lobby';
      room.state = null;
      room.players.forEach((p) => { p.seat = null; });
    } else {
      startGame(room);
    }
  },

  leave({ room, me }) {
    room.players = room.players.filter((p) => p.id !== me.id);
    if (room.host_id === me.id) room.host_id = room.players[0]?.id ?? null;
    const g = room.state;
    if (g) g.undo = null; // a saved position would bring the leaver's pieces back
    if (room.status === 'playing' && g && g.phase !== 'over') {
      if (room.players.length === 1) {
        const w = room.players[0];
        g.winner = { team: w.seat, seats: [w.seat], names: [w.name], byDefault: true };
        g.phase = 'over';
        g.log.push({ seat: w.seat, text: 'wins — everyone else left', turnNo: g.turnNo });
        room.status = 'over';
      } else if (room.players.length > 1) {
        g.log.push({ seat: me.seat, text: 'left the game', turnNo: g.turnNo });
        g.seats = g.seats.filter((s: number) => s !== me.seat);
        delete g.pieces[me.seat!];
        delete g.captures[me.seat!];
        if (g.turn === me.seat) skipTurn(g);
      }
    }
    return { left: true };
  },
};

async function handle(body: any) {
  const action = String(body.t || '');
  if (action === 'create') return create(body);
  if (action === 'join') return join(body);
  const membership = await tokenFor(body.token);
  if (!membership) {
    if (action === 'hello' || action === 'ping') return { token: null };
    throw new GameError('You are not in a room');
  }
  const handler = handlers[action];
  if (!handler) throw new GameError('Unknown action');

  for (let attempt = 0; attempt < 4; attempt++) {
    const room = await loadRoom(membership.code);
    if (!room) return { token: null, left: true };
    const me = room.players.find((p) => p.id === membership.player_id);
    if (!me) {
      await db.from('players').delete().eq('token', String(body.token));
      return { token: null, left: true };
    }
    me.last_seen = now();
    housekeeping(room);
    const extra = handler({ room, me, body }) || {};
    try {
      if (extra.left) {
        await db.from('players').delete().eq('token', String(body.token));
        if (room.players.length === 0) { await deleteRoom(room.code); return { left: true }; }
      }
      await saveRoom(room);
    } catch (e) {
      if (e instanceof Conflict) continue;
      throw e;
    }
    if (extra.left) return { left: true };
    return reply(room, { token: String(body.token), playerId: me.id, code: room.code, ...extra });
  }
  throw new GameError('The room is busy, please try again');
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  const headers = { ...CORS, 'Content-Type': 'application/json' };
  if (req.method !== 'POST') return new Response(JSON.stringify({ error: 'POST only' }), { status: 405, headers });
  let body: any;
  try { body = await req.json(); } catch { body = {}; }
  try {
    const result = await handle(body);
    return new Response(JSON.stringify(result), { headers });
  } catch (err) {
    if (err instanceof GameError) return new Response(JSON.stringify({ error: err.message }), { status: 400, headers });
    console.error(err);
    return new Response(JSON.stringify({ error: 'Something went wrong on the server' }), { status: 500, headers });
  }
});
