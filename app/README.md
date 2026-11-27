# Baarakatta app (Flutter)

One codebase for Android, Windows, Linux, the web, iOS and macOS. It plays on
the same Supabase backend as the web client in `public/`, so people on the app
and people on the website can sit in the same room.

What it has beyond the original web client in `public/`:

- **Three languages:** English, Telugu and Hindi, chosen on the first screen.
  The Telugu and Hindi were written without a native-speaker review; all the
  text is in `lib/l10n.dart`.
- **A simpler screen.** Large type, one sentence saying what to do, and one big
  button that does it (Throw, then Move).
- **Take back.** For a few seconds after a move a button lets the player take
  it back and choose again.
- **Play against the computer**, alone and without internet.
- **Voice chat** between the players of a room.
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

iOS and macOS need a Mac with Xcode and an Apple signing identity.

## Releasing a new version

The app has a **Check for updates** button on its first screen, and checks by
itself each time it starts. It reads the releases of this GitHub repository;
when one is newer than the installed app it shows a banner with an **Update**
button that downloads the right file for the device (APK on Android, zip on
Windows, tar.gz on Linux). The web version needs none of this: it is always
the newest.

To publish a version, push a tag named `app-v` followed by the version:

```bash
git tag app-v1.1.0
git push origin app-v1.1.0
```

The workflow builds every platform with that version number and publishes a
release with the files attached. People with an older app see the banner the
next time they open it.

### Android signing key (needed once)

Android only installs an update over the existing app when both are signed
with the same key. Create a keystore once, keep a safe copy of it and its
password (if it is lost, existing installs can never be updated again), and
store it in the repository's Actions secrets:

```bash
keytool -genkeypair -v -keystore baarakatta.jks -alias baarakatta \
  -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 baarakatta.jks      # paste the output into ANDROID_KEYSTORE_BASE64
```

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | the keystore file, base64-encoded |
| `ANDROID_KEYSTORE_PASSWORD` | the keystore password |
| `ANDROID_KEY_ALIAS` | `baarakatta` |
| `ANDROID_KEY_PASSWORD` | the key password (omit if the same as the keystore's) |

Until those are set, branch builds are signed with a throwaway debug key and a
tagged release refuses to build. For a local signed build, put the same four
values in `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`,
`keyPassword`); that file is ignored by git.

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
lib/update.dart         in-app update check (GitHub releases)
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

The original web client in `public/` has no voice chat.
