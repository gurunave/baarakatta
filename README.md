# Baarakatta

Baarakatta is the 7×7 version of the South Indian cowrie-shell race game
(the family that includes Chowka Bara and Ashta Chamma). This repository is a
complete, mobile-first web implementation: friends create a room, share a
code or link, and play together on their phones. There is also a
pass-and-play mode for people sharing one phone.

## Quick start

```bash
npm install
npm start          # http://localhost:3000
npm test           # rules, board geometry and a websocket end-to-end test
```

Open the address on two phones (or two browser tabs), create a room on one,
join with the code on the other, and press **Start**.

## How to play

- **Board.** 7×7 squares in three rings. Each player's pieces start on their
  **home** square, the crossed square in the middle of their edge.
- **Route.** One lap of the outer ring (anticlockwise), back to home, in to the
  middle ring and a lap the other way, in to the inner ring and a lap, then
  into the centre. 51 steps in all.
- **Throw.** Six cowrie shells. The number with the mouth up is the move (1–6).
  None up is **bara**, 12. A 6 or a 12 earns another throw, and each value may
  be given to a different piece.
- **Capture.** Landing exactly on an opponent's piece on an ordinary square
  sends it home. A capture earns an extra throw.
- **Safe squares.** The thirteen crossed squares are safe; pieces may share them.
- **Getting inside.** A player must capture at least one piece before any of
  their pieces may leave the outer ring.
- **Taking back.** For ten seconds after a plain move, and until the next
  throw, its player may take it back and move a different piece. A capture or
  a piece reaching the centre cannot be taken back.
- **Winning.** The centre needs an exact throw. First player to bring every
  piece to the centre wins. With partners (4 players), both must finish.

The last three rules and the number of pieces are room options chosen by the
host, so house rules are easy to accommodate.

## The app

`app/` holds the Flutter app that people actually use: one codebase for
Android, Windows, Linux, iOS, macOS and the website. It adds voice chat,
sounds, English/Telugu/Hindi, a computer opponent and a larger, simpler
screen. See [app/README.md](app/README.md).

`public/` is the original small web client. The Node server still serves it,
but the hosted website is now the Flutter build.

## Project layout

```
shared/board.js   board geometry: routes for the four seats, safe squares
shared/rules.js   game state and rules (pure functions, no I/O)
server/index.js   Express static server + WebSocket rooms (authoritative)
public/           the web client (vanilla JS, SVG board, PWA manifest)
app/              the Flutter app (Android, Windows, Linux, web, iOS, macOS)
test/             node:test suites
```

The rules module is shared: the server uses it to validate every throw and
move, and the browser uses the same code to highlight legal moves and to run
the local pass-and-play mode.

## Protocol

JSON messages over a single WebSocket at `/ws`.

| Client → server | Purpose |
| --- | --- |
| `hello {token}` | reconnect with a token from an earlier `welcome` |
| `create {name, options}` | create a room; the creator is host |
| `join {name, code}` | join a room in the lobby |
| `options {options}` | host changes room options in the lobby |
| `start` | host starts the game (2–4 players) |
| `throw` | throw the shells (server generates the result) |
| `move {pieceId, value}` | move a piece with one of the pending values |
| `undo` | take back the move you just made |
| `rematch` | host starts a new game with the same players |
| `leave` | leave the room |

The server answers with `welcome`, `room`, `state`, `left` and `error`. The
`state` message is the whole game state, so clients are trivially resumable.

Players who disconnect keep their seat; if it is their turn and they have been
away for 45 seconds the turn is skipped. Rooms with nobody connected are
dropped after two hours.

## Deploying

There are two ways to run the multiplayer backend. The web client is the same
in both cases; `public/config.js` says which one it talks to.

### Option A: static site + Supabase (what is deployed today)

The live game runs at **https://baarakatta-8q0w.netlify.app** with the backend on
Supabase (project `baarakatta`, region ap-south-1):

- `supabase/functions/game/index.ts` is an Edge Function that owns every
  action (create, join, start, throw, move, rematch, leave). It imports the
  same `shared/` rules module, so the browser can never cheat.
- `public.rooms` holds one row per room (players, options, game state) and is
  published over Supabase Realtime; clients subscribe to their room's row.
  `public.players` maps reconnect tokens to rooms and is never readable from
  the browser.
- The client sends a heartbeat every 15 seconds; a player unseen for 45 seconds
  has their turn skipped the next time anyone in the room acts.

To redeploy the function after changing the rules, upload `index.ts` together
with copies of `shared/board.js` and `shared/rules.js` under `shared/` (the
Supabase CLI: `supabase functions deploy game`). To redeploy the site:

The site is the Flutter web build. Netlify builds it from the repository with
`scripts/netlify-build.sh` (see `netlify.toml`). To host the original small
client instead, run `npm run build:static` and publish `dist/`.

`public/config.js` contains the Supabase project URL and its anon key. The
anon key is a public identifier by design; row level security is what protects
the data.

### Option B: the Node server

`server/index.js` serves the client and runs the rooms over WebSockets. It
needs a host that keeps a Node process alive: Render, Railway, Fly.io, a VPS,
or any Docker host. It overrides `config.js` so the client uses its socket.

```bash
docker build -t baarakatta .
docker run -p 3000:3000 baarakatta
```

Environment variables: `PORT` (default 3000), `AWAY_SKIP_MS`, `ROOM_TTL_MS`.
Put it behind HTTPS in production; browsers require `wss://` on secure pages.
