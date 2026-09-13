// Baarakatta web client.
import { SIZE, ROUTES, FINAL, SEAT_COLORS, SEAT_NAMES, isSafe, cellOf, homeCell, MIDDLE_ENTRY, INNER_ENTRY } from '/shared/board.js';
import {
  createGame, doThrow, applyMove, movesFor, usableValues, randomShells, seatsFor,
  normalizeOptions, finishedCount, GameError,
} from '/shared/rules.js';

const $ = (id) => document.getElementById(id);
const SVG_NS = 'http://www.w3.org/2000/svg';
const STORAGE = { token: 'bk.token', name: 'bk.name' };

// ---------------------------------------------------------------- state

const app = {
  screen: 'lobby',
  transport: null,
  local: false,
  token: safeGet(STORAGE.token),
  you: null,          // my player id (online)
  room: null,
  game: null,
  selectedValue: null,
  selectedFrom: null, // [r, c]
  lastThrowNo: 0,
  lastMoveNo: 0,
  boardSeats: null,   // seats the board was built for
  rotation: 0,
  pieceEls: new Map(),
  layers: {},
  connected: false,
};

function safeGet(k) { try { return localStorage.getItem(k); } catch { return null; } }
function safeSet(k, v) { try { v == null ? localStorage.removeItem(k) : localStorage.setItem(k, v); } catch { /* ignore */ } }

// ---------------------------------------------------------------- transports

class OnlineTransport {
  constructor(onMessage) {
    this.onMessage = onMessage;
    this.ws = null;
    this.queue = [];
    this.attempt = 0;
    this.closed = false;
    this.connect();
  }
  url() {
    const proto = location.protocol === 'https:' ? 'wss' : 'ws';
    return `${proto}://${location.host}/ws`;
  }
  connect() {
    if (this.closed) return;
    const ws = new WebSocket(this.url());
    this.ws = ws;
    ws.onopen = () => {
      this.attempt = 0;
      setConnected(true);
      ws.send(JSON.stringify({ t: 'hello', token: app.token }));
      for (const m of this.queue.splice(0)) ws.send(JSON.stringify(m));
    };
    ws.onmessage = (ev) => {
      let msg;
      try { msg = JSON.parse(ev.data); } catch { return; }
      this.onMessage(msg);
    };
    ws.onclose = () => {
      setConnected(false);
      if (this.closed) return;
      const delay = Math.min(15000, 500 * 2 ** this.attempt++);
      setTimeout(() => this.connect(), delay);
    };
    ws.onerror = () => { /* onclose follows */ };
  }
  send(msg) {
    if (this.ws && this.ws.readyState === WebSocket.OPEN) this.ws.send(JSON.stringify(msg));
    else this.queue.push(msg);
  }
  close() {
    this.closed = true;
    if (this.ws) this.ws.close();
  }
}

// Runs a whole game inside the browser for pass-and-play.
class LocalTransport {
  constructor(onMessage, { players, options }) {
    this.onMessage = onMessage;
    this.options = normalizeOptions(options);
    this.players = seatsFor(players).map((seat, i) => ({ seat, id: 'p' + i, name: `Player ${i + 1}` }));
    this.start();
  }
  start() {
    this.game = createGame(this.options, this.players);
    this.emit();
  }
  emit() {
    const room = {
      code: 'LOCAL', status: this.game.phase === 'over' ? 'over' : 'playing', options: this.options, hostId: 'p0',
      players: this.players.map((p) => ({ ...p, connected: true })),
    };
    this.onMessage({ t: 'room', room, you: 'p0' });
    this.onMessage({ t: 'state', game: JSON.parse(JSON.stringify(this.game)) });
  }
  send(msg) {
    try {
      const g = this.game;
      if (msg.t === 'throw') doThrow(g, g.turn, randomShells());
      else if (msg.t === 'move') applyMove(g, g.turn, msg.pieceId, msg.value);
      else if (msg.t === 'rematch') return this.start();
      else if (msg.t === 'leave') return this.onMessage({ t: 'left' });
      else return;
      this.emit();
    } catch (err) {
      if (err instanceof GameError) this.onMessage({ t: 'error', message: err.message });
      else throw err;
    }
  }
  close() {}
}

// Talks to the Supabase Edge Function and watches the room row over Realtime.
class SupabaseTransport {
  constructor(onMessage, cfg) {
    this.onMessage = onMessage;
    this.cfg = cfg;
    this.closed = false;
    this.channel = null;
    this.code = null;
    this.playerId = null;
    this.busy = Promise.resolve();
    this.ready = import('https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm')
      .then(({ createClient }) => {
        this.sb = createClient(cfg.supabaseUrl, cfg.supabaseKey, { realtime: { params: { eventsPerSecond: 20 } } });
      })
      .catch(() => { toast('Could not load the multiplayer library', true); });
    if (app.token) this.send({ t: 'hello' });
    this.heartbeat = setInterval(() => { if (this.code) this.send({ t: 'ping' }); }, 15000);
  }
  send(msg) {
    // Requests are serialised so a fast double-tap cannot race the server.
    this.busy = this.busy.then(() => this.request(msg)).catch(() => {});
    return this.busy;
  }
  async request(msg) {
    await this.ready;
    if (this.closed) return;
    const silent = msg.t === 'ping';
    let res;
    try {
      const r = await fetch(this.cfg.functionUrl, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', apikey: this.cfg.supabaseKey, Authorization: `Bearer ${this.cfg.supabaseKey}` },
        body: JSON.stringify({ ...msg, token: app.token }),
      });
      res = await r.json();
    } catch {
      if (!silent) toast('Network error, please try again', true);
      setConnected(false);
      return;
    }
    setConnected(true);
    this.handle(res, msg);
  }
  handle(res, msg) {
    if (res.error) { this.onMessage({ t: 'error', message: res.error }); if (msg.t !== 'ping') this.refresh(); return; }
    if (res.left) { this.unsubscribe(); this.onMessage({ t: 'left' }); return; }
    if ('token' in res) {
      this.playerId = res.playerId || null;
      this.onMessage({ t: 'welcome', token: res.token, playerId: res.playerId, code: res.code });
      if (!res.token) return;
    }
    if (res.room) {
      if (res.room.code !== this.code) this.subscribe(res.room.code);
      this.onMessage({ t: 'room', room: res.room, you: this.playerId });
    }
    if (res.game) this.onMessage({ t: 'state', game: res.game });
  }
  refresh() { this.send({ t: 'get' }); }
  subscribe(code) {
    this.unsubscribe();
    this.code = code;
    if (!this.sb) return;
    this.channel = this.sb.channel('room:' + code)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'rooms', filter: 'code=eq.' + code }, (payload) => {
        if (payload.eventType === 'DELETE') { this.unsubscribe(); this.onMessage({ t: 'left' }); return; }
        this.onRow(payload.new);
      })
      .subscribe((status) => {
        setConnected(status === 'SUBSCRIBED');
        if (status === 'SUBSCRIBED') this.refresh();
      });
  }
  onRow(row) {
    const t = Date.now();
    const room = {
      code: row.code, status: row.status, options: row.options, hostId: row.host_id,
      players: (row.players || []).map((p) => ({ id: p.id, name: p.name, seat: p.seat, connected: t - p.last_seen < 40000 })),
    };
    if (!room.players.some((p) => p.id === this.playerId)) return; // we are no longer in this room
    this.onMessage({ t: 'room', room, you: this.playerId });
    if (row.state) this.onMessage({ t: 'state', game: row.state });
  }
  unsubscribe() {
    if (this.channel && this.sb) this.sb.removeChannel(this.channel);
    this.channel = null;
    this.code = null;
  }
  close() {
    this.closed = true;
    clearInterval(this.heartbeat);
    this.unsubscribe();
  }
}

function setConnected(on) {
  app.connected = on;
  const el = $('conn');
  el.className = 'conn ' + (app.local ? 'on' : on ? 'on' : 'off');
  el.title = on ? 'Connected' : 'Reconnecting…';
}

const CONFIG = window.BK_CONFIG || { backend: 'ws' };

function ensureOnline() {
  if (app.transport && !app.local) return app.transport;
  if (app.transport) app.transport.close();
  app.local = false;
  app.transport = CONFIG.backend === 'supabase'
    ? new SupabaseTransport(onMessage, CONFIG)
    : new OnlineTransport(onMessage);
  return app.transport;
}

// ---------------------------------------------------------------- messages

function onMessage(msg) {
  switch (msg.t) {
    case 'welcome':
      if (msg.token) {
        app.token = msg.token;
        app.you = msg.playerId;
        safeSet(STORAGE.token, msg.token);
      } else if (app.token) {
        // Our old token is no longer valid.
        app.token = null;
        app.you = null;
        safeSet(STORAGE.token, null);
        if (app.screen !== 'lobby') showScreen('lobby');
      }
      break;
    case 'room':
      app.room = msg.room;
      if (msg.you) app.you = msg.you;
      if (app.room.status === 'lobby') showScreen('room');
      else showScreen('game');
      render();
      break;
    case 'state':
      onState(msg.game);
      break;
    case 'left':
      leaveToLobby();
      break;
    case 'error':
      toast(msg.message, true);
      break;
    default:
      break;
  }
}

function onState(game) {
  const prev = app.game;
  app.game = game;
  if (!prev || prev.seats.join() !== game.seats.join() || prev.options.pieces !== game.options.pieces || app.rotation !== rotationFor()) {
    buildBoard();
  }
  // Animate a new throw.
  if (game.lastThrow && game.lastThrow.n !== app.lastThrowNo) {
    app.lastThrowNo = game.lastThrow.n;
    if (prev) {
      const shells = $('shells');
      shells.classList.remove('rolling');
      void shells.offsetWidth;
      shells.classList.add('rolling');
    }
  }
  // React to a new move.
  if (game.lastMove && game.lastMove.n !== app.lastMoveNo) {
    app.lastMoveNo = game.lastMove.n;
    const m = game.lastMove;
    if (prev && m.captured.length) {
      const mine = m.captured.some((c) => c.seat === mySeat());
      const who = game.players[m.seat]?.name || 'Someone';
      if (mine) toast(`${who} captured your piece!`, true);
      else if (m.seat === mySeat()) toast('Captured!');
      else toast(`${who} captured a piece`);
      if (navigator.vibrate) navigator.vibrate(mine ? [60, 40, 60] : 40);
    }
  }
  if (!game.pending.includes(app.selectedValue)) app.selectedValue = null;
  ensureSelection();
  if (app.screen !== 'game') showScreen('game');
  render();
}

// ---------------------------------------------------------------- helpers

function isOnline() { return !app.local; }
function me() { return app.room?.players.find((p) => p.id === app.you) || null; }
function isHost() { return app.local || (app.room && app.room.hostId === app.you); }
function mySeat() {
  if (!app.game) return null;
  if (app.local) return app.game.turn;
  const p = me();
  return p ? p.seat : null;
}
function isMyTurn() {
  const g = app.game;
  if (!g || g.phase === 'over') return false;
  if (app.local) return true;
  return g.turn === mySeat();
}
function rotationFor() {
  if (app.local) return 0;
  const s = mySeat();
  return s == null ? 0 : s * 90;
}
function nameOf(seat) {
  return app.game?.players?.[seat]?.name || SEAT_NAMES[seat];
}
function ensureSelection() {
  const g = app.game;
  if (!g || !isMyTurn() || g.phase !== 'move') { app.selectedValue = null; app.selectedFrom = null; return; }
  const usable = usableValues(g, mySeat());
  if (!usable.includes(app.selectedValue)) { app.selectedValue = usable[0] ?? null; app.selectedFrom = null; }
  if (app.selectedFrom) {
    const still = movesFor(g, mySeat(), app.selectedValue).some((m) => sameCell(cellOf(mySeat(), m.from), app.selectedFrom));
    if (!still) app.selectedFrom = null;
  }
}
function sameCell(a, b) { return a && b && a[0] === b[0] && a[1] === b[1]; }

let toastTimer = null;
function toast(text, bad = false) {
  const el = $('toast');
  el.textContent = text;
  el.className = 'toast' + (bad ? ' bad' : '');
  el.hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { el.hidden = true; }, 2600);
}

function showScreen(name) {
  app.screen = name;
  for (const s of ['lobby', 'room', 'game']) $('screen-' + s).hidden = s !== name;
  $('backBtn').hidden = name === 'lobby';
  if (name === 'lobby') $('over').hidden = true;
}

function leaveToLobby() {
  if (app.transport) app.transport.close();
  app.transport = null;
  app.local = false;
  app.room = null;
  app.game = null;
  app.you = null;
  app.token = null;
  safeSet(STORAGE.token, null);
  app.boardSeats = null;
  app.pieceEls.clear();
  showScreen('lobby');
  setConnected(false);
  $('conn').className = 'conn';
  history.replaceState(null, '', location.pathname);
}

// ---------------------------------------------------------------- lobby UI

function segValue(id) { return Number($(id).querySelector('.on').dataset.v); }
function setupSeg(id, onChange) {
  $(id).addEventListener('click', (ev) => {
    const b = ev.target.closest('button');
    if (!b) return;
    for (const x of $(id).querySelectorAll('button')) x.classList.toggle('on', x === b);
    if (onChange) onChange(Number(b.dataset.v));
  });
}
setupSeg('optPlayers', (n) => { $('optTeamsRow').hidden = n !== 4; });
setupSeg('optPieces');
setupSeg('optLocalPlayers');

$('nameInput').value = safeGet(STORAGE.name) || '';
$('nameInput').addEventListener('change', () => safeSet(STORAGE.name, $('nameInput').value.trim()));

function playerName() {
  const n = $('nameInput').value.trim();
  if (!n) { toast('Enter your name first', true); $('nameInput').focus(); return null; }
  safeSet(STORAGE.name, n);
  return n;
}
function lobbyOptions() {
  return {
    maxPlayers: segValue('optPlayers'),
    pieces: segValue('optPieces'),
    teams: $('optTeams').checked,
    requireCapture: $('optRequireCapture').checked,
    captureBonus: $('optCaptureBonus').checked,
  };
}

$('createBtn').addEventListener('click', () => {
  const name = playerName();
  if (!name) return;
  ensureOnline().send({ t: 'create', name, options: lobbyOptions() });
});
$('joinBtn').addEventListener('click', () => {
  const name = playerName();
  if (!name) return;
  const code = $('codeInput').value.trim().toUpperCase();
  if (code.length !== 4) { toast('Enter the 4-letter room code', true); $('codeInput').focus(); return; }
  ensureOnline().send({ t: 'join', name, code });
});
$('codeInput').addEventListener('keydown', (ev) => { if (ev.key === 'Enter') $('joinBtn').click(); });
$('localBtn').addEventListener('click', () => {
  if (app.transport) app.transport.close();
  app.local = true;
  app.game = null;
  app.boardSeats = null;
  app.transport = new LocalTransport(onMessage, { players: segValue('optLocalPlayers'), options: { ...lobbyOptions(), maxPlayers: segValue('optLocalPlayers') } });
  setConnected(true);
});

// ---------------------------------------------------------------- room UI

$('startBtn').addEventListener('click', () => app.transport.send({ t: 'start' }));
$('leaveRoomBtn').addEventListener('click', () => app.transport.send({ t: 'leave' }));
$('shareBtn').addEventListener('click', async () => {
  const url = `${location.origin}${location.pathname}?room=${app.room.code}`;
  const text = `Join my Baarakatta game! Room code ${app.room.code}`;
  try {
    if (navigator.share) await navigator.share({ title: 'Baarakatta', text, url });
    else { await navigator.clipboard.writeText(url); toast('Invite link copied'); }
  } catch { /* cancelled */ }
});

function renderRoom() {
  const r = app.room;
  if (!r) return;
  $('roomCode').textContent = r.code;
  $('roomCount').textContent = `${r.players.length} / ${r.options.maxPlayers}`;
  const list = $('roomPlayers');
  list.innerHTML = '';
  const seats = seatsFor(Math.max(2, r.players.length));
  r.players.forEach((p, i) => {
    const li = document.createElement('li');
    const dot = document.createElement('span');
    dot.className = 'dot';
    dot.style.background = SEAT_COLORS[seats[i] ?? i];
    li.appendChild(dot);
    const nm = document.createElement('span');
    nm.textContent = p.name;
    li.appendChild(nm);
    if (p.id === r.hostId) li.insertAdjacentHTML('beforeend', '<span class="tag host">host</span>');
    if (p.id === app.you) li.insertAdjacentHTML('beforeend', '<span class="tag">you</span>');
    list.appendChild(li);
  });
  for (let i = r.players.length; i < r.options.maxPlayers; i++) {
    const li = document.createElement('li');
    li.className = 'empty';
    li.textContent = 'Waiting for a player…';
    list.appendChild(li);
  }
  const o = r.options;
  $('roomOptions').textContent =
    `${o.pieces} pieces each · ${o.teams ? 'partners' : 'everyone for themselves'} · ` +
    `${o.requireCapture ? 'capture before entering' : 'free entry'} · ${o.captureBonus ? 'extra throw on capture' : 'no capture bonus'}`;
  const host = isHost();
  $('startBtn').hidden = !host;
  $('startBtn').disabled = r.players.length < 2;
  $('roomWait').textContent = host
    ? (r.players.length < 2 ? 'Share the code and wait for at least one more player.' : 'Everyone in? Start whenever you like.')
    : 'Waiting for the host to start…';
}

// ---------------------------------------------------------------- board

function svgEl(tag, attrs = {}, parent = null) {
  const el = document.createElementNS(SVG_NS, tag);
  for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, v);
  if (parent) parent.appendChild(el);
  return el;
}

function buildBoard() {
  const g = app.game;
  const svg = $('board');
  svg.innerHTML = '';
  app.pieceEls.clear();
  app.rotation = rotationFor();
  app.boardSeats = g.seats.slice();

  const rot = svgEl('g', { transform: `rotate(${app.rotation} 3.5 3.5)` }, svg);
  const base = svgEl('g', {}, rot);
  svgEl('rect', { x: 0, y: 0, width: SIZE, height: SIZE, class: 'board-bg' }, base);
  for (const seat of g.seats) {
    const [r, c] = homeCell(seat);
    svgEl('rect', { x: c, y: r, width: 1, height: 1, fill: SEAT_COLORS[seat], class: 'home-tint' }, base);
  }
  for (let r = 0; r < SIZE; r++) {
    for (let c = 0; c < SIZE; c++) {
      const safe = isSafe(r, c);
      svgEl('rect', { x: c, y: r, width: 1, height: 1, class: 'cell' + (safe ? ' safe' : '') }, base);
      if (safe) {
        svgEl('line', { x1: c + 0.15, y1: r + 0.15, x2: c + 0.85, y2: r + 0.85, class: 'xmark' }, base);
        svgEl('line', { x1: c + 0.85, y1: r + 0.15, x2: c + 0.15, y2: r + 0.85, class: 'xmark' }, base);
      }
    }
  }
  svgEl('circle', { cx: 3.5, cy: 3.5, r: 0.12, class: 'centre-dot' }, base);
  // Direction arrows on each active seat's edge, just beside home.
  for (const seat of g.seats) {
    const from = cellOf(seat, 1);
    const to = cellOf(seat, 2);
    const mx = (from[1] + to[1]) / 2 + 0.5, my = (from[0] + to[0]) / 2 + 0.5;
    const dx = Math.sign(to[1] - from[1]), dy = Math.sign(to[0] - from[0]);
    const px = -dy, py = dx; // perpendicular
    const d = `M${mx - dx * 0.25 + px * 0.18},${my - dy * 0.25 + py * 0.18} L${mx + dx * 0.25},${my + dy * 0.25} L${mx - dx * 0.25 - px * 0.18},${my - dy * 0.25 - py * 0.18}`;
    svgEl('path', { d, class: 'seat-arrow' }, base);
  }

  app.layers.hl = svgEl('g', { class: 'hl' }, rot);
  app.layers.pieces = svgEl('g', { class: 'pieces' }, rot);
  app.layers.badges = svgEl('g', { class: 'badges' }, rot);
  const hits = svgEl('g', { class: 'hits' }, rot);
  for (let r = 0; r < SIZE; r++) {
    for (let c = 0; c < SIZE; c++) {
      svgEl('rect', { x: c, y: r, width: 1, height: 1, class: 'hit', 'data-r': r, 'data-c': c }, hits);
    }
  }
  hits.addEventListener('click', (ev) => {
    const t = ev.target.closest('.hit');
    if (!t) return;
    onCellTap(Number(t.dataset.r), Number(t.dataset.c));
  });

  for (const seat of g.seats) {
    g.pieces[seat].forEach((_, pieceId) => {
      const el = svgEl('g', { class: 'piece' }, app.layers.pieces);
      svgEl('circle', { cx: 0, cy: 0, r: 0.3, fill: SEAT_COLORS[seat], class: 'body' }, el);
      svgEl('circle', { cx: -0.09, cy: -0.1, r: 0.1, class: 'shine' }, el);
      app.pieceEls.set(`${seat}-${pieceId}`, el);
    });
  }
}

// Positions for every piece plus stack badges.
function layoutPieces() {
  const g = app.game;
  const byCell = new Map();
  for (const seat of g.seats) {
    g.pieces[seat].forEach((index, pieceId) => {
      const [r, c] = cellOf(seat, index);
      const key = r * SIZE + c;
      if (!byCell.has(key)) byCell.set(key, { r, c, groups: new Map() });
      const cell = byCell.get(key);
      if (!cell.groups.has(seat)) cell.groups.set(seat, []);
      cell.groups.get(seat).push({ seat, pieceId, index });
    });
  }
  const placements = new Map();
  const badges = [];
  const GROUP_OFFSETS = {
    1: [[0, 0]],
    2: [[-0.2, 0.05], [0.2, 0.05]],
    3: [[-0.2, -0.16], [0.2, -0.16], [0, 0.2]],
    4: [[-0.2, -0.2], [0.2, -0.2], [-0.2, 0.2], [0.2, 0.2]],
  };
  // The board group is rotated so the local player sits at the bottom; offsets
  // are pre-rotated the other way so stacks and badges look the same on screen.
  const unrot = ([dx, dy]) => {
    switch (((app.rotation % 360) + 360) % 360) {
      case 90: return [dy, -dx];
      case 180: return [-dx, -dy];
      case 270: return [-dy, dx];
      default: return [dx, dy];
    }
  };
  const stackStep = unrot([0.045, -0.045]);
  for (const cell of byCell.values()) {
    const n = cell.groups.size;
    const scale = n === 1 ? 1 : 0.62;
    const offsets = GROUP_OFFSETS[Math.min(n, 4)];
    let gi = 0;
    for (const [seat, pieces] of cell.groups) {
      const [ox, oy] = unrot(offsets[gi++]);
      const cx = cell.c + 0.5 + ox;
      const cy = cell.r + 0.5 + oy;
      pieces.forEach((p, i) => {
        const k = Math.min(i, 3);
        placements.set(`${seat}-${p.pieceId}`, { x: cx + k * stackStep[0], y: cy + k * stackStep[1], scale, done: p.index === FINAL });
      });
      if (pieces.length > 1) {
        const k = Math.min(pieces.length - 1, 3);
        const [bx, by] = unrot([0.24 * scale, -0.24 * scale]);
        badges.push({ x: cx + k * stackStep[0] + bx, y: cy + k * stackStep[1] + by, count: pieces.length, seat });
      }
    }
  }
  return { placements, badges };
}

function renderBoard() {
  const g = app.game;
  if (!g || !app.layers.pieces) return;
  const { placements, badges } = layoutPieces();
  for (const [key, el] of app.pieceEls) {
    const p = placements.get(key);
    if (!p) { el.style.display = 'none'; continue; }
    el.style.display = '';
    el.style.transform = `translate(${p.x}px, ${p.y}px) scale(${p.scale})`;
    el.classList.toggle('done', p.done);
  }
  const badgeLayer = app.layers.badges;
  badgeLayer.innerHTML = '';
  for (const b of badges) {
    const grp = svgEl('g', { class: 'badge', transform: `rotate(${-app.rotation} ${b.x} ${b.y})` }, badgeLayer);
    svgEl('circle', { cx: b.x, cy: b.y, r: 0.15 }, grp);
    const t = svgEl('text', { x: b.x, y: b.y + 0.005 }, grp);
    t.textContent = String(b.count);
  }

  const hl = app.layers.hl;
  hl.innerHTML = '';
  if (!isMyTurn() || g.phase !== 'move' || app.selectedValue == null) return;
  const seat = mySeat();
  const moves = movesFor(g, seat, app.selectedValue);
  const fromCells = new Map();
  for (const m of moves) {
    const cell = cellOf(seat, m.from);
    fromCells.set(cell.join(','), cell);
  }
  for (const cell of fromCells.values()) {
    const sel = sameCell(cell, app.selectedFrom);
    svgEl('circle', { cx: cell[1] + 0.5, cy: cell[0] + 0.5, r: 0.44, class: 'hl-src' + (sel ? ' selected' : '') }, hl);
  }
  if (app.selectedFrom) {
    const dests = new Map();
    for (const m of moves) {
      if (!sameCell(cellOf(seat, m.from), app.selectedFrom)) continue;
      const k = m.cell.join(',');
      if (!dests.has(k) || m.capture) dests.set(k, m);
    }
    for (const m of dests.values()) {
      svgEl('rect', { x: m.cell[1] + 0.06, y: m.cell[0] + 0.06, width: 0.88, height: 0.88, class: 'hl-dst' + (m.capture ? ' capture' : '') }, hl);
    }
  }
}

function onCellTap(r, c) {
  const g = app.game;
  if (!g || !isMyTurn() || g.phase !== 'move' || app.selectedValue == null) return;
  const seat = mySeat();
  const moves = movesFor(g, seat, app.selectedValue);
  if (app.selectedFrom) {
    const candidates = moves.filter((m) => sameCell(cellOf(seat, m.from), app.selectedFrom) && m.cell[0] === r && m.cell[1] === c);
    if (candidates.length) {
      const m = candidates.find((x) => x.capture) || candidates[0];
      app.transport.send({ t: 'move', pieceId: m.pieceId, value: app.selectedValue });
      app.selectedFrom = null;
      return;
    }
  }
  const fromHere = moves.filter((m) => { const cell = cellOf(seat, m.from); return cell[0] === r && cell[1] === c; });
  if (fromHere.length) {
    app.selectedFrom = sameCell(app.selectedFrom, [r, c]) ? null : [r, c];
  } else {
    app.selectedFrom = null;
  }
  renderBoard();
}

// ---------------------------------------------------------------- game panel

$('throwBtn').addEventListener('click', () => {
  if (!isMyTurn() || app.game.phase !== 'throw') return;
  $('throwBtn').disabled = true;
  app.transport.send({ t: 'throw' });
});
$('pending').addEventListener('click', (ev) => {
  const b = ev.target.closest('.chip');
  if (!b || b.classList.contains('dead')) return;
  app.selectedValue = Number(b.dataset.v);
  app.selectedFrom = null;
  render();
});
$('rematchBtn').addEventListener('click', () => app.transport.send({ t: 'rematch' }));
$('leaveGameBtn').addEventListener('click', () => app.transport.send({ t: 'leave' }));
$('backBtn').addEventListener('click', () => {
  if (!app.transport) return leaveToLobby();
  const playing = app.game && app.game.phase !== 'over';
  if (playing && !confirm(app.local ? 'Abandon this game?' : 'Leave the game? Your pieces will stay as obstacles and your turns will be skipped.')) return;
  app.transport.send({ t: 'leave' });
});
$('helpBtn').addEventListener('click', () => { $('help').hidden = false; });
$('helpClose').addEventListener('click', () => { $('help').hidden = true; });
$('help').addEventListener('click', (ev) => { if (ev.target === $('help')) $('help').hidden = true; });

function renderPlayers() {
  const g = app.game;
  const wrap = $('players');
  wrap.innerHTML = '';
  for (const seat of g.seats) {
    const p = app.room?.players.find((x) => x.seat === seat);
    const card = document.createElement('div');
    card.className = 'pcard' + (g.turn === seat && g.phase !== 'over' ? ' turn' : '') + (p && !p.connected ? ' away' : '');
    const dot = document.createElement('span');
    dot.className = 'dot';
    dot.style.background = SEAT_COLORS[seat];
    card.appendChild(dot);
    const body = document.createElement('div');
    body.className = 'pbody';
    const nm = document.createElement('div');
    nm.className = 'pname';
    nm.textContent = nameOf(seat);
    if (!app.local && seat === mySeat()) nm.insertAdjacentHTML('beforeend', ' <span class="tag">you</span>');
    body.appendChild(nm);
    const st = document.createElement('div');
    st.className = 'pstat';
    st.textContent = `${finishedCount(g, seat)}/${g.options.pieces} home · ${g.captures[seat]} captured` + (p && !p.connected ? ' · away' : '');
    body.appendChild(st);
    card.appendChild(body);
    wrap.appendChild(card);
  }
}

function renderPanel() {
  const g = app.game;
  const my = isMyTurn();
  const seat = mySeat();
  const turnName = nameOf(g.turn);
  const dot = `<span class="dot" style="background:${SEAT_COLORS[g.turn]}"></span>`;
  let line;
  if (g.phase === 'over') line = `${dot}${g.winner.names.join(' & ')} won`;
  else if (my && g.phase === 'throw') line = `${dot}${app.local ? turnName + ': ' : 'Your turn — '}${g.pending.length ? 'throw again!' : 'throw the shells'}`;
  else if (my) line = `${dot}${app.local ? turnName + ': ' : 'Your turn — '}${app.selectedFrom ? 'tap the highlighted square' : 'tap a piece to move ' + (app.selectedValue ?? '')}`;
  else line = `${dot}${turnName} is ${g.phase === 'throw' ? 'throwing' : 'moving'}…`;
  $('turnLine').innerHTML = line;

  const shells = $('shells');
  const lt = g.lastThrow;
  shells.innerHTML = '';
  const faces = lt ? lt.shells : [1, 0, 1, 1, 0, 1];
  for (const f of faces) {
    const s = document.createElement('span');
    s.className = 'shell ' + (f ? 'up' : 'down');
    shells.appendChild(s);
  }
  const tv = $('throwValue');
  if (lt && lt.turnNo === g.turnNo) {
    tv.innerHTML = `${lt.value}<small>${lt.value === 12 ? 'BARA' : lt.bonus ? 'BONUS' : nameOf(lt.seat).toUpperCase()}</small>`;
  } else {
    tv.innerHTML = '';
  }

  const pend = $('pending');
  pend.innerHTML = '';
  if (g.phase === 'move') {
    const usable = my ? usableValues(g, seat) : g.pending;
    g.pending.forEach((v, i) => {
      const b = document.createElement('button');
      b.className = 'chip' + (my && v === app.selectedValue && i === g.pending.indexOf(v) ? ' selected' : '') + (my && !usable.includes(v) ? ' dead' : '');
      b.dataset.v = v;
      b.textContent = v === 12 ? '12 · bara' : String(v);
      pend.appendChild(b);
    });
  }

  const tb = $('throwBtn');
  tb.hidden = !(my && g.phase === 'throw');
  tb.disabled = false;
  tb.textContent = g.pending.length ? `Throw again (${g.pending.join(' + ')})` : 'Throw the shells';

  const log = $('log');
  log.innerHTML = '';
  for (const e of g.log.slice(-6)) {
    const d = document.createElement('div');
    if (e.seat == null) d.textContent = e.text;
    else d.innerHTML = `<span class="who" style="color:${SEAT_COLORS[e.seat]}">${escapeHtml(nameOf(e.seat))}</span> ${escapeHtml(e.text)}`;
    log.appendChild(d);
  }
  log.scrollTop = log.scrollHeight;

  const over = $('over');
  if (g.phase === 'over' && g.winner) {
    over.hidden = false;
    const iWon = !app.local && g.winner.seats.includes(seat);
    $('overTitle').textContent = iWon ? 'You win! 🎉' : `${g.winner.names.join(' & ')} win${g.winner.names.length > 1 ? '' : 's'}!`;
    $('overText').textContent = g.winner.byDefault ? 'Everyone else left the game.' : 'All pieces reached the centre.';
    $('rematchBtn').hidden = !isHost();
  } else {
    over.hidden = true;
  }
}

function escapeHtml(s) {
  return String(s).replace(/[&<>"']/g, (ch) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch]));
}

function render() {
  if (app.screen === 'room') renderRoom();
  if (app.screen === 'game' && app.game) {
    renderPlayers();
    renderBoard();
    renderPanel();
  }
}

// ---------------------------------------------------------------- boot

(function boot() {
  const params = new URLSearchParams(location.search);
  const code = (params.get('room') || '').toUpperCase();
  if (code) $('codeInput').value = code;
  showScreen('lobby');
  if (app.token) {
    // Try to pick up where we left off.
    ensureOnline();
  } else if (code) {
    $('nameInput').focus();
  }
  // Keep-alive so mobile browsers do not drop the socket while backgrounded.
  setInterval(() => { if (app.transport instanceof OnlineTransport) app.transport.send({ t: 'ping' }); }, 30000);
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState !== 'visible' || !app.transport || app.local) return;
    if (app.transport instanceof SupabaseTransport) app.transport.refresh();
    else app.transport.send({ t: 'ping' });
  });
})();

// Exposed for debugging and automated tests.
window.__bk = app;
