# Baarakatta app (Flutter)

One codebase for Android, Windows, Linux, the web, iOS and macOS. It plays on
the same Supabase backend as the web client in `public/`, so people on the app
and people on the website can sit in the same room.

What the app adds over the web client:

- **Voice chat.** Players in a room can talk to each other while they play.
- **A simpler screen.** Large type, one sentence saying what to do, and one big
  button that does it (Throw, then Move).
- **Sounds** for throws, moves, captures, a piece reaching the centre, a win
  and "your turn", with a mute button in the top bar.

## Run and build

```bash
flutter pub get
flutter test              # rules, board geometry and screen tests
flutter run               # on a connected phone, or -d windows / -d chrome
flutter build apk --release
flutter build windows --release     # on Windows
flutter build web --release
```

Flutter 3.50 or newer. The GitHub workflow `.github/workflows/app.yml` runs the
tests and builds Android, Windows, Linux and web on every push that touches
`app/`; the builds are attached to the run as artifacts.

The Android release build is signed with the debug key, which is fine for
installing the APK by hand but not for the Play Store. iOS and macOS need a Mac
with Xcode and an Apple signing identity.

## Layout

```
lib/game/board.dart     board geometry (a port of shared/board.js)
lib/game/rules.dart     game rules (a port of shared/rules.js)
lib/net/transport.dart  online rooms (Supabase) and pass-and-play
lib/net/voice.dart      voice chat (WebRTC, signalled over Supabase Realtime)
lib/controller.dart     app state shared by the screens
lib/sound.dart          sound effects
lib/ui/                 the screens
tool/make_sounds.py     regenerates assets/sounds/
```

`lib/game/` must stay in step with `shared/` at the top of the repository: the
server checks every throw and move with the JavaScript version, and the app
uses the Dart version to show which moves are legal.

## Voice chat

Audio goes directly between the players' devices over WebRTC, one connection
per pair of players. The devices find each other through a Supabase Realtime
broadcast channel named `voice:<room code>`; no audio and no signalling is
stored. Only public STUN servers are configured, so two players who are both
on restrictive mobile networks may not be able to hear each other. Fixing that
needs a TURN relay (a paid service or a server of your own) added to
`_iceServers` in `lib/net/voice.dart`.

The web client in `public/` has no voice chat, so only players using this app
can talk.
