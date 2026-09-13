import test from 'node:test';
import assert from 'node:assert/strict';
import WebSocket from 'ws';
import { createServer } from '../server/index.js';

function client(port) {
  const ws = new WebSocket(`ws://127.0.0.1:${port}/ws`);
  const inbox = [];
  const waiters = [];
  ws.on('message', (d) => {
    const msg = JSON.parse(String(d));
    const i = waiters.findIndex((w) => w.pred(msg));
    if (i >= 0) waiters.splice(i, 1)[0].resolve(msg);
    else inbox.push(msg);
  });
  const next = (pred = () => true, ms = 2000) => {
    const i = inbox.findIndex(pred);
    if (i >= 0) return Promise.resolve(inbox.splice(i, 1)[0]);
    return new Promise((resolve, reject) => {
      const w = { pred, resolve };
      waiters.push(w);
      setTimeout(() => { waiters.splice(waiters.indexOf(w), 1); reject(new Error('timeout waiting for message')); }, ms);
    });
  };
  const send = (m) => ws.send(JSON.stringify(m));
  const open = new Promise((r) => ws.on('open', r));
  return { ws, send, next, open, inbox };
}

const isState = (m) => m.t === 'state';
const isRoom = (m) => m.t === 'room';

test('two players can create, join, start and play a game over websockets', async () => {
  const { server } = createServer();
  await new Promise((r) => server.listen(0, r));
  const port = server.address().port;
  const a = client(port);
  const b = client(port);
  await Promise.all([a.open, b.open]);
  a.send({ t: 'hello', token: null });
  assert.equal((await a.next((m) => m.t === 'welcome')).token, null);

  a.send({ t: 'create', name: '  Asha  ', options: { maxPlayers: 2, pieces: 2, requireCapture: false } });
  const welcomeA = await a.next((m) => m.t === 'welcome');
  assert.ok(welcomeA.token && welcomeA.code.length === 4);
  const roomA = await a.next(isRoom);
  assert.equal(roomA.room.players[0].name, 'Asha');
  assert.equal(roomA.room.options.pieces, 2);

  b.send({ t: 'join', name: 'Bala', code: welcomeA.code.toLowerCase() });
  await b.next((m) => m.t === 'welcome');
  const roomB = await b.next(isRoom);
  assert.equal(roomB.room.players.length, 2);

  // Only the host may start.
  b.send({ t: 'start' });
  assert.match((await b.next((m) => m.t === 'error')).message, /host/);

  a.send({ t: 'start' });
  const started = await b.next(isState);
  assert.equal(started.game.phase, 'throw');
  assert.deepEqual(started.game.seats, [0, 2]);

  // B cannot throw out of turn.
  b.send({ t: 'throw' });
  assert.match((await b.next((m) => m.t === 'error')).message, /turn/);

  // Play until the game ends, each side acting on its own turn.
  const seatOf = { a: 0, b: 2 };
  let game = started.game;
  let guard = 0;
  while (game.phase !== 'over' && guard++ < 5000) {
    const who = game.turn === seatOf.a ? a : b;
    if (game.phase === 'throw') who.send({ t: 'throw' });
    else {
      const { movesFor } = await import('../shared/rules.js');
      const value = game.pending.find((v) => movesFor(game, game.turn, v).length);
      const move = movesFor(game, game.turn, value)[0];
      who.send({ t: 'move', pieceId: move.pieceId, value });
    }
    game = (await who.next(isState)).game;
    // drain the other side's copy so inboxes do not grow
    const other = who === a ? b : a;
    await other.next(isState).catch(() => {});
  }
  assert.equal(game.phase, 'over');
  assert.ok(game.winner);

  // Reconnect with the token lands back in the same room with the finished game.
  const c = client(port);
  await c.open;
  c.send({ t: 'hello', token: welcomeA.token });
  const w2 = await c.next((m) => m.t === 'welcome');
  assert.equal(w2.code, welcomeA.code);
  const s2 = await c.next(isState);
  assert.equal(s2.game.phase, 'over');

  // The new connection now owns the seat; host can start a rematch from it.
  c.send({ t: 'rematch' });
  const re = await c.next(isState);
  assert.equal(re.game.phase, 'throw');

  for (const cl of [a, b, c]) cl.ws.close();
  await new Promise((r) => server.close(r));
});

test('bad room codes and full rooms are rejected', async () => {
  const { server } = createServer();
  await new Promise((r) => server.listen(0, r));
  const port = server.address().port;
  const a = client(port);
  await a.open;
  a.send({ t: 'join', name: 'X', code: 'ZZZZ' });
  assert.match((await a.next((m) => m.t === 'error')).message, /No room/);
  a.send({ t: 'create', name: 'Host', options: { maxPlayers: 2 } });
  const { code } = await a.next((m) => m.t === 'welcome');
  const b = client(port); await b.open;
  b.send({ t: 'join', name: 'B', code });
  await b.next((m) => m.t === 'welcome');
  const c = client(port); await c.open;
  c.send({ t: 'join', name: 'C', code });
  assert.match((await c.next((m) => m.t === 'error')).message, /full/);
  for (const cl of [a, b, c]) cl.ws.close();
  await new Promise((r) => server.close(r));
});
