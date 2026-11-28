# Baarakatta

Baarakatta is the 7×7 version of the South Indian cowrie-shell race game
(the family that includes Chowka Bara and Ashta Chamma). Friends create a
game, share a code, and play together from their phones or computers, with
voice chat. It also plays on one shared device, or against the computer.

- **Play or install:** https://baarakatta-8q0w.netlify.app/download.html
- **The app** is in `app/` (Flutter: Android, Windows, Linux, iOS, macOS and
  the website). See [app/README.md](app/README.md).
- **The backend** is a Supabase project: Edge Functions in
  `supabase/functions/`, schema in `supabase/migrations/`.
- **The rules** live in `shared/` as plain JavaScript, used by the server.
  `app/lib/game/` is the same rules in Dart, used by the app.

```bash
npm test                       # the rules and board, in JavaScript
cd app && flutter test         # the same rules in Dart, and the screens
```

## How to play

These are one family's rules, written down from their own notes.

- **Teams.** Two or four teams, with the same number of players in each. A
  team shares six coins, and its players take turns to throw.
- **Board.** 7×7 squares in three rings. Each team has a **home**, the crossed
  square in the middle of its side.
- **Throw.** Six cowrie shells. The number lying mouth up is the throw, 1 to
  6; none up is 12. A **1, 5, 6 or 12 earns another throw**. A throw can be
  played straight away or kept until the throwing is done.
- **Three the same.** Throwing the same number three times running cancels the
  whole turn, unless a coin was moved in between.
- **Starting.** All coins begin outside the board. A player cannot move
  anything until they have thrown a 1 themselves. **A 1 brings one coin** to
  the home square; **a 5 brings in every coin** that is outside. While coins
  that have never come in are waiting, bringing them in comes first.
- **Route.** Round the outer ring, stopping on the square before home; a
  diagonal step onto the crossed corner of the middle ring; round that ring the
  other way; straight in to the inner ring and round it; then into the centre.
  48 steps.
- **One coin to a square.** A plain square holds one coin. The thirteen crossed
  squares are safe: any number of coins share them, and none can be killed.
- **Killing.** Landing on another team's coin on a plain square kills it: it
  goes back outside, and needs a 1 or a 5 to return. A kill **must** be played
  when one is possible, and earns another throw. A team must kill once before
  any of its coins may leave the outer ring.
- **Winning.** The centre needs the exact number. The first team with all six
  coins in the centre wins. A team's last coin may not be left one step from
  the centre.
- **Taking back.** For ten seconds after a plain move, and until the next
  throw, its player may take it back and move differently. A kill or a coin
  reaching the centre cannot be taken back.

Two decisions fill gaps the notes left open; both are easy to change in
`shared/rules.js` and `app/lib/game/rules.dart`:

- Throws made before a player's first 1 are lost, not saved up.
- If every coin a team still has in play is already one step from the centre,
  they may finish; otherwise that team could never win.

## How it fits together

```
shared/board.js                 the route of each team, and the safe squares
shared/rules.js                 the rules: pure functions over a plain state object
supabase/functions/game/        every game action, checked with the shared rules
supabase/functions/publish-build/  uploads released builds (called by GitHub Actions)
supabase/migrations/            the database schema
app/                            the Flutter app
test/                           node:test suites for shared/
scripts/netlify-build.sh        builds the Flutter web app for the website
```

The `game` Edge Function owns every action: create, join, start, throw, move,
undo, rematch, leave. A room is one row in `public.rooms` (players, options and
the whole game state), published over Supabase Realtime; each client watches
its room's row. `public.players` maps reconnect tokens to rooms and is never
readable from a client. A player unseen for 45 seconds has their turn skipped
the next time anyone in the room acts.

| Action sent to the function | Purpose |
| --- | --- |
| `create {name, options: {teams, teamSize}}` | create a game; the creator is host |
| `join {name, code}` | join a game that has not started |
| `start` | host starts; players are dealt round the teams in joining order |
| `throw` | throw the shells (the server generates the result) |
| `move {pieceId, value}` | play one of the throws in hand: move a coin, or bring coins in |
| `undo` | take back the move you just made |
| `rematch` | host starts a new game with the same players |
| `leave` | leave the game |
| `hello`, `ping`, `get` | reconnect, heartbeat, fetch the current state |

Every reply carries the room and the full game state, so clients are trivially
resumable.

## Deploying

- **Rules or the game function.** Deploy `supabase/functions/game/index.ts`
  together with copies of `shared/board.js` and `shared/rules.js` under
  `shared/` (`supabase functions deploy game`). Then release the app, since it
  carries its own copy of the rules: the two must match.
- **The website.** Netlify builds the Flutter web app with
  `scripts/netlify-build.sh` (see `netlify.toml`).
- **The apps.** Raise the version in `app/pubspec.yaml` and push to the release
  branch; see [app/README.md](app/README.md).

`app/lib/config.dart` contains the Supabase project URL and its anon key. The
anon key is a public identifier by design; row level security is what protects
the data.
