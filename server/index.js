// Baarakatta game server: serves the web client and runs authoritative game
// rooms over WebSockets.

import express from 'express';
import http from 'node:http';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { WebSocketServer } from 'ws';
import {
  createGame, doThrow, applyMove, undoMove, skipTurn, seatsFor, normalizeOptions,
  randomShells, GameError,
} from '../shared/rules.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.join(__dirname, '..');

const AWAY_SKIP_MS = Number(process.env.AWAY_SKIP_MS || 45_000);   // skip a disconnected player's turn after this long
const ROOM_TTL_MS = Number(process.env.ROOM_TTL_MS || 2 * 3600_000); // drop rooms idle for this long
const MAX_NAME = 16;

// ---------- rooms ----------

const rooms = new Map();   // code -> room
const tokens = new Map();  // player token -> { code, playerId }

const CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
function newCode() {
  for (;;) {
    let code = '';
    for (let i = 0; i < 4; i++) code += CODE_ALPHABET[crypto.randomInt(CODE_ALPHABET.length)];
    if (!rooms.has(code)) return code;
  }
}

function cleanName(raw, fallback = 'Player') {
  const s = String(raw ?? '').replace(/\s+/g, ' ').trim().slice(0, MAX_NAME);
  return s || fallback;
}

function roomView(room) {
  return {
    code: room.code,
    status: room.status,
    options: room.options,
    hostId: room.hostId,
    players: room.players.map((p) => ({ id: p.id, name: p.name, seat: p.seat, connected: p.connected })),
  };
}

function send(ws, msg) {
  if (ws && ws.readyState === ws.OPEN) ws.send(JSON.stringify(msg));
}

function broadcastRoom(room) {
  const view = roomView(room);
  for (const p of room.players) send(p.ws, { t: 'room', room: view, you: p.id });
  if (room.game) for (const p of room.players) send(p.ws, { t: 'state', game: room.game });
  room.updatedAt = Date.now();
}

function addPlayer(room, name, ws) {
  const player = {
    id: crypto.randomBytes(6).toString('hex'),
    token: crypto.randomBytes(18).toString('hex'),
    name,
    seat: null,
    ws,
    connected: true,
    lastSeen: Date.now(),
  };
  room.players.push(player);
  tokens.set(player.token, { code: room.code, playerId: player.id });
  ws.player = player;
  ws.room = room;
  return player;
}

function detach(ws) {
  const { player, room } = ws;
  if (!player || !room) return;
  if (player.ws === ws) {
    player.ws = null;
    player.connected = false;
    player.lastSeen = Date.now();
  }
  ws.player = null;
  ws.room = null;
  if (room.status === 'lobby') {
    // People who leave a lobby are simply removed.
    removePlayer(room, player);
  }
  broadcastRoom(room);
}

function removePlayer(room, player) {
  room.players = room.players.filter((p) => p !== player);
  tokens.delete(player.token);
  if (room.hostId === player.id && room.players.length) room.hostId = room.players[0].id;
  if (!room.players.length) rooms.delete(room.code);
}

function startGame(room) {
  const seats = seatsFor(room.players.length);
  room.players.forEach((p, i) => { p.seat = seats[i]; });
  room.game = createGame(room.options, room.players.map((p) => ({ seat: p.seat, id: p.id, name: p.name })));
  room.options = room.game.options;
  room.status = 'playing';
}

// ---------- message handling ----------

const handlers = {
  hello(ws, msg) {
    const known = msg.token && tokens.get(String(msg.token));
    const room = known && rooms.get(known.code);
    const player = room && room.players.find((p) => p.id === known.playerId);
    if (!player) {
      send(ws, { t: 'welcome', token: null });
      return;
    }
    if (player.ws && player.ws !== ws) {
      // Same player opened another tab: the newest connection wins.
      const old = player.ws;
      old.player = null; old.room = null;
      send(old, { t: 'error', message: 'You joined from another tab.' });
      old.close();
    }
    player.ws = ws; player.connected = true; player.lastSeen = Date.now();
    ws.player = player; ws.room = room;
    send(ws, { t: 'welcome', token: player.token, playerId: player.id, code: room.code });
    broadcastRoom(room);
  },

  create(ws, msg) {
    if (ws.room) throw new GameError('Leave your current room first');
    const room = {
      code: newCode(),
      status: 'lobby',
      options: normalizeOptions(msg.options),
      players: [],
      hostId: null,
      game: null,
      createdAt: Date.now(),
      updatedAt: Date.now(),
    };
    rooms.set(room.code, room);
    const player = addPlayer(room, cleanName(msg.name), ws);
    room.hostId = player.id;
    send(ws, { t: 'welcome', token: player.token, playerId: player.id, code: room.code });
    broadcastRoom(room);
  },

  join(ws, msg) {
    if (ws.room) throw new GameError('Leave your current room first');
    const code = String(msg.code || '').toUpperCase().trim();
    const room = rooms.get(code);
    if (!room) throw new GameError('No room with code ' + (code || '?'));
    if (room.status !== 'lobby') throw new GameError('That game has already started');
    if (room.players.length >= room.options.maxPlayers) throw new GameError('That room is full');
    const player = addPlayer(room, cleanName(msg.name), ws);
    send(ws, { t: 'welcome', token: player.token, playerId: player.id, code: room.code });
    broadcastRoom(room);
  },

  options(ws, msg) {
    const room = ws.room;
    if (!room || room.hostId !== ws.player.id) throw new GameError('Only the host can change settings');
    if (room.status !== 'lobby') throw new GameError('The game has already started');
    const opts = normalizeOptions({ ...room.options, ...msg.options });
    if (opts.maxPlayers < room.players.length) throw new GameError('Too many players already joined');
    room.options = opts;
    broadcastRoom(room);
  },

  start(ws) {
    const room = ws.room;
    if (!room) throw new GameError('You are not in a room');
    if (room.hostId !== ws.player.id) throw new GameError('Only the host can start');
    if (room.status !== 'lobby') throw new GameError('Already started');
    if (room.players.length < 2) throw new GameError('Need at least two players');
    startGame(room);
    broadcastRoom(room);
  },

  throw(ws) {
    const room = ws.room;
    if (!room || !room.game) throw new GameError('No game in progress');
    doThrow(room.game, ws.player.seat, randomShells(() => crypto.randomInt(2)));
    finishTurnBookkeeping(room);
    broadcastRoom(room);
  },

  move(ws, msg) {
    const room = ws.room;
    if (!room || !room.game) throw new GameError('No game in progress');
    applyMove(room.game, ws.player.seat, Number(msg.pieceId), Number(msg.value));
    finishTurnBookkeeping(room);
    broadcastRoom(room);
  },

  undo(ws) {
    const room = ws.room;
    if (!room || !room.game) throw new GameError('No game in progress');
    undoMove(room.game, ws.player.seat);
    broadcastRoom(room);
  },

  rematch(ws) {
    const room = ws.room;
    if (!room || !room.game) throw new GameError('No game to replay');
    if (room.hostId !== ws.player.id) throw new GameError('Only the host can start a rematch');
    if (room.game.phase !== 'over') throw new GameError('The game is still running');
    // Players who left for good are dropped; everyone else keeps their seat.
    room.players = room.players.filter((p) => p.connected);
    if (room.players.length < 2) {
      room.status = 'lobby';
      room.game = null;
      room.players.forEach((p) => { p.seat = null; });
    } else {
      startGame(room);
    }
    broadcastRoom(room);
  },

  leave(ws) {
    const room = ws.room;
    const player = ws.player;
    if (!room) return;
    ws.player = null; ws.room = null;
    removePlayer(room, player);
    if (room.game) room.game.undo = null; // a saved position would bring the leaver's pieces back
    if (rooms.has(room.code)) {
      if (room.status === 'playing' && room.players.length === 1) {
        // The last one standing wins by default.
        const g = room.game;
        if (g.phase !== 'over') {
          const s = room.players[0].seat;
          g.winner = { team: s, seats: [s], names: [room.players[0].name], byDefault: true };
          g.phase = 'over';
          g.log.push({ seat: s, text: 'wins — everyone else left', turnNo: g.turnNo });
        }
      } else if (room.status === 'playing' && room.game.phase !== 'over') {
        const g = room.game;
        g.log.push({ seat: player.seat, text: 'left the game', turnNo: g.turnNo });
        // Their pieces stay as obstacles; their turn is skipped.
        g.seats = g.seats.filter((s) => s !== player.seat);
        delete g.pieces[player.seat];
        delete g.captures[player.seat];
        if (g.turn === player.seat) skipTurn(g);
      }
      broadcastRoom(room);
    }
    send(ws, { t: 'left' });
  },

  ping(ws) {
    send(ws, { t: 'pong' });
  },
};

function finishTurnBookkeeping(room) {
  const g = room.game;
  if (g.phase === 'over') room.status = 'over';
}

// ---------- housekeeping ----------

function tick() {
  const now = Date.now();
  for (const room of rooms.values()) {
    if (room.status === 'playing' && room.game && room.game.phase !== 'over') {
      const g = room.game;
      const current = room.players.find((p) => p.seat === g.turn);
      if (current && !current.connected && now - current.lastSeen > AWAY_SKIP_MS) {
        skipTurn(g);
        current.lastSeen = now; // give them another window before skipping again
        broadcastRoom(room);
      }
    }
    const anyoneHere = room.players.some((p) => p.connected);
    if (!anyoneHere && now - room.updatedAt > ROOM_TTL_MS) {
      for (const p of room.players) tokens.delete(p.token);
      rooms.delete(room.code);
    }
  }
}

// ---------- http + ws ----------

export function createServer() {
  const app = express();
  app.disable('x-powered-by');
  app.get('/health', (_req, res) => res.json({ ok: true, rooms: rooms.size }));
  // The self-hosted client always talks to this server's own WebSocket.
  app.get('/config.js', (_req, res) => {
    res.type('application/javascript').send("window.BK_CONFIG = { backend: 'ws' };\n");
  });
  app.use('/shared', express.static(path.join(ROOT, 'shared'), { maxAge: 0 }));
  app.use(express.static(path.join(ROOT, 'public'), { maxAge: 0 }));

  const server = http.createServer(app);
  const wss = new WebSocketServer({ server, path: '/ws', maxPayload: 4096 });

  wss.on('connection', (ws) => {
    ws.isAlive = true;
    ws.on('pong', () => { ws.isAlive = true; });
    ws.on('message', (data) => {
      let msg;
      try { msg = JSON.parse(String(data)); } catch { return; }
      const handler = msg && handlers[msg.t];
      if (!handler) return send(ws, { t: 'error', message: 'Unknown message' });
      try {
        handler(ws, msg);
      } catch (err) {
        if (err instanceof GameError) send(ws, { t: 'error', message: err.message });
        else {
          console.error(err);
          send(ws, { t: 'error', message: 'Something went wrong on the server' });
        }
      }
    });
    ws.on('close', () => detach(ws));
    ws.on('error', () => detach(ws));
  });

  const heartbeat = setInterval(() => {
    for (const ws of wss.clients) {
      if (!ws.isAlive) { ws.terminate(); continue; }
      ws.isAlive = false;
      ws.ping();
    }
  }, 25_000);
  const housekeeping = setInterval(tick, 5_000);
  server.on('close', () => { clearInterval(heartbeat); clearInterval(housekeeping); });

  return { app, server, wss, rooms };
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const port = Number(process.env.PORT || 3000);
  const { server } = createServer();
  server.listen(port, () => console.log(`Baarakatta listening on http://localhost:${port}`));
}
