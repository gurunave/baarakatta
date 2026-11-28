# Baarakatta app (Flutter)

One codebase for Android, Windows, Linux, iOS, macOS and the website. It plays
on the Supabase backend described in the top-level README, whose rules it
mirrors in `lib/game/`.

- **Three languages:** English, Telugu and Hindi, chosen on the first screen.
  The Telugu and Hindi were written without a native-speaker review; all the
  text is in `lib/l10n.dart`.
- **A simple screen.** Large type, one sentence saying what to do, and one big
  button that does it.
- **Teams.** Two or four teams of one to four players, online or on one shared
  device.
- **Play with the computer**, alone and without internet.
- **Take back.** For a few seconds after a move a button lets the player take
  it back and choose again.
- **Voice chat** between the players of a game.
- **Sounds**, and optionally the turns and throws read aloud.
- **Send invitation** through WhatsApp or any other app, by the share sheet.
- The screen stays on during a game, and the app can update itself.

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

A native iOS or macOS build needs a Mac with Xcode and a paid Apple Developer
account, and iPhones cannot install an app from a file the way Android can.
Until that exists, iPhone and iPad users add the website to their home screen
from Safari; `web/download.html` walks them through it.

## Releasing a new version

Raise `version:` in `pubspec.yaml` (for example `1.0.0+1` to `1.1.0+1`) and
push to the release branch. When that version has not been published before,
the workflow uploads the builds to the public `builds` storage bucket of the
Supabase project and lists them in `builds.json` there. Only the newest four
versions are kept; older files are deleted.

Three things read that list:

- the app, at start and from **Check for updates**; it shows a banner with an
  **Update** button that downloads the right file for the device;
- the download page, `download.html` on the website, which is the link to
  share with someone who does not have the app yet;
- the workflow itself, to decide whether a push is a new version.

The web version needs none of this: it is always the newest.

### How publishing is authorised

There are no secrets in GitHub. The workflow run asks GitHub for its OpenID
Connect token and presents it to the `publish-build` Supabase function, which
accepts it only from this repository's release branch and never from a pull
request. The function hands back one-time upload addresses and the Android
signing key. The release branch is named in two places that must agree:
`RELEASE_REF` in `.github/workflows/app.yml` and in
`supabase/functions/publish-build/index.ts`.

### Android signing key

Android only installs an update over the existing app when both are signed
with the same key. The first release build creates a key and stores it in the
`app_signing` table of the Supabase project, which only the service role can
read; every later release fetches it from there.

**Keep a copy of that row somewhere safe.** If the Supabase project is deleted
the key goes with it, and people would have to uninstall the app before they
could install a newer one. Branch builds that are not releases are signed with
a throwaway debug key and will not install over a released copy.

## Layout

```
lib/game/board.dart     board geometry (a port of shared/board.js)
lib/game/rules.dart     game rules (a port of shared/rules.js)
lib/game/bot.dart       the computer opponent
lib/l10n.dart           every string in English, Telugu and Hindi
lib/net/transport.dart  online rooms (Supabase) and pass-and-play
lib/net/voice.dart      voice chat (WebRTC, signalled over Supabase Realtime)
lib/controller.dart     app state shared by the screens
lib/sound.dart          sound effects
lib/speech.dart         turns and throws read aloud
lib/device.dart         screen wake lock and the share sheet
lib/update.dart         in-app update check (reads builds.json)
web/download.html       the page that lists the builds to install
lib/ui/                 the screens
tool/make_sounds.py     regenerates assets/sounds/
```

`lib/game/` must stay in step with `shared/` at the top of the repository: the
server checks every throw and move with the JavaScript version, and the app
uses the Dart version to show which moves are legal. `test/rules_test.dart`
mirrors `test/rules.test.js` case by case for that reason. An app older than
the server's rules will misbehave, so a change to the rules means a new app
version too.

## Voice chat

Audio goes directly between the players' devices over WebRTC, one connection
per pair of players. The devices find each other through a Supabase Realtime
broadcast channel named `voice:<room code>`; no audio and no signalling is
stored. Only public STUN servers are configured, so two players who are both
on restrictive mobile networks may not be able to hear each other. Fixing that
needs a TURN relay (a paid service or a server of your own) added to
`_iceServers` in `lib/net/voice.dart`.

