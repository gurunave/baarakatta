// Drives the real screens through a pass-and-play game, the way a player would.

import 'package:baarakatta/controller.dart';
import 'package:baarakatta/device.dart';
import 'package:baarakatta/game/board.dart';
import 'package:baarakatta/game/rules.dart';
import 'package:baarakatta/l10n.dart';
import 'package:baarakatta/main.dart';
import 'package:baarakatta/sound.dart';
import 'package:baarakatta/speech.dart';
import 'package:baarakatta/ui/theme.dart';
import 'package:baarakatta/update.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecordingSound extends SoundPlayer {
  final played = <String>[];
  @override
  void play(String name) {
    if (enabled) played.add(name);
  }
}

class RecordingSpeech extends Speaker {
  final said = <String>[];
  @override
  bool get supported => true;
  @override
  void say(String text, String locale) {
    if (enabled) said.add('$locale|$text');
  }
}

GameController newController({SoundPlayer? sound, Speaker? speaker, Device? device, Updater? updater}) =>
    GameController(
      sound: sound ?? NoSound(),
      speaker: speaker ?? NoSpeech(),
      device: device ?? FakeDevice(),
      updater: updater ?? NoUpdater(),
    );

/// Scrolls [text] into view, then taps it.
Future<void> tapText(WidgetTester tester, String text) async {
  final f = find.text(text);
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
}

/// Lets the Take back countdown and any computer turn run out, so no timer outlives the test.
Future<void> settleTimers(WidgetTester tester, GameController c) async {
  c.leave();
  await tester.pump(const Duration(seconds: takeBackSeconds + 1));
}

Future<GameController> startLocalGame(
  WidgetTester tester,
  RecordingSound sound, {
  Size size = const Size(390, 844),
}) async {
  SharedPreferences.setMockInitialValues({'bk.lang': 'en'});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final c = newController(sound: sound);
  await tester.pumpWidget(BaarakattaApp(controller: c));
  await tester.pump();
  await tapText(tester, 'Play on this device');
  await tester.pumpAndSettle();
  await tester.tap(find.text('Start playing'));
  await tester.pumpAndSettle();
  return c;
}

void main() {
  testWidgets('the first screen offers three clear choices', (tester) async {
    SharedPreferences.setMockInitialValues({'bk.lang': 'en'});
    await tester.pumpWidget(BaarakattaApp(controller: newController()));
    await tester.pump();
    expect(find.text('Start a new game'), findsOneWidget);
    expect(find.text('Join a game'), findsOneWidget);
    expect(find.text('Play on this device'), findsOneWidget);
  });

  testWidgets('starting online without a name asks for it', (tester) async {
    SharedPreferences.setMockInitialValues({'bk.lang': 'en'});
    await tester.pumpWidget(BaarakattaApp(controller: newController()));
    await tester.pump();
    await tapText(tester, 'Start a new game');
    await tester.pump();
    expect(find.text('Please type your name first'), findsOneWidget);
    expect(find.text('Create the game'), findsNothing);
  });

  testWidgets('a local game is played with the Throw and Move buttons', (tester) async {
    final sound = RecordingSound();
    final c = await startLocalGame(tester, sound);
    expect(c.screen, AppScreen.game);
    expect(find.text('Player 1, it is your turn'), findsOneWidget);

    // Play forty turns using only the two big buttons.
    var moves = 0;
    for (var i = 0; i < 400 && moves < 40; i++) {
      final g = c.game!;
      if (g.phase == 'throw') {
        await tester.ensureVisible(find.text('Throw'));
        await tester.tap(find.text('Throw'));
      } else {
        if (c.selectedFrom == null) {
          // Several pieces could move: choose one by tapping it on the board.
          c.tapCell(c.movableCells.first);
          await tester.pump();
        }
        final move = find.textContaining(RegExp(r'^Move \d+ steps?$'));
        await tester.ensureVisible(move);
        await tester.tap(move);
        moves++;
      }
      await tester.pump(const Duration(milliseconds: 600));
    }
    expect(moves, 40);
    final g = c.game!;
    expect(g.moveNo, 40);
    expect(g.pieces.values.expand((p) => p).any((i) => i > 0), isTrue);
    expect(sound.played, containsAll(['throw', 'move']));
    expect(tester.takeException(), isNull);
    await settleTimers(tester, c);
  });

  testWidgets('tapping a piece on the board selects it and tapping its target moves it', (tester) async {
    final c = await startLocalGame(tester, RecordingSound());
    while (c.game!.phase == 'throw') {
      c.throwShells();
      await tester.pump(const Duration(milliseconds: 600));
    }
    final g = c.game!;
    final seat = g.turn;
    final value = c.selectedValue!;
    // All six pieces are on home, so there is one source and it is preselected.
    expect(c.selectedFrom, homeCell(seat));
    final target = movesFor(g, seat, value).first.cell;
    final board = tester.getRect(find.byType(CustomPaint).first);
    final u = board.width / boardSize;
    await tester.tapAt(board.topLeft + Offset((target.c + .5) * u, (target.r + .5) * u));
    await tester.pump(const Duration(milliseconds: 600));
    expect(c.game!.moveNo, 1);
    expect(c.game!.pieces[seat]!.where((i) => i == value).length, 1);
    await settleTimers(tester, c);
  });

  testWidgets('the game screen also fits a wide desktop window', (tester) async {
    final c = await startLocalGame(tester, RecordingSound(), size: const Size(1280, 800));
    expect(c.screen, AppScreen.game);
    expect(find.text('Throw'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await settleTimers(tester, c);
  });

  testWidgets('the sound button silences the game', (tester) async {
    final sound = RecordingSound();
    final c = await startLocalGame(tester, sound);
    await tester.tap(find.byIcon(Icons.volume_up));
    await tester.pump();
    expect(c.soundOn, isFalse);
    sound.played.clear();
    await tester.tap(find.text('Throw'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(sound.played, isEmpty);
    expect(find.byIcon(Icons.volume_off), findsOneWidget);
    await settleTimers(tester, c);
  });

  testWidgets('a published update is offered on the first screen and opened by one button', (tester) async {
    SharedPreferences.setMockInitialValues({'bk.lang': 'en'});
    final updater = FakeUpdater();
    final c = newController(updater: updater);
    await tester.pumpWidget(BaarakattaApp(controller: c));
    await tester.pumpAndSettle();
    expect(find.text('A new version is ready (1.1.0)'), findsOneWidget);
    await tester.tap(find.text('Update'));
    await tester.pump();
    expect(updater.opened, Uri.parse('https://example.test/baarakatta.apk'));
  });

  testWidgets('a move can be taken back with one button, for a few seconds', (tester) async {
    final c = await startLocalGame(tester, RecordingSound());
    while (c.game!.phase == 'throw') {
      c.throwShells();
      await tester.pump(const Duration(milliseconds: 600));
    }
    final mover = c.game!.turn;
    final move = find.textContaining(RegExp(r'^Move \d+ steps?$'));
    await tester.ensureVisible(move);
    await tester.tap(move);
    await tester.pump(const Duration(milliseconds: 600));
    expect(c.game!.moveNo, 1);

    final takeBack = find.text('Take back the move');
    await tester.ensureVisible(takeBack);
    await tester.tap(takeBack);
    await tester.pump(const Duration(milliseconds: 600));
    expect(c.game!.moveNo, 0);
    expect(c.game!.turn, mover);
    expect(c.game!.phase, 'move');
    expect(c.game!.pieces[mover]!.every((i) => i == 0), isTrue);
    expect(takeBack, findsNothing);

    // Played again, the offer disappears by itself once the time is up.
    await tester.tap(move);
    await tester.pump(const Duration(milliseconds: 600));
    expect(takeBack, findsOneWidget);
    await tester.pump(const Duration(seconds: takeBackSeconds + 1));
    expect(takeBack, findsNothing);
    await settleTimers(tester, c);
  });

  testWidgets('playing against the computer: it takes its own turns and the player keeps theirs', (tester) async {
    SharedPreferences.setMockInitialValues({'bk.lang': 'en', 'bk.name': 'Asha'});
    final device = FakeDevice();
    final c = newController(device: device);
    await tester.pumpWidget(BaarakattaApp(controller: c));
    await tester.pump();
    await tapText(tester, 'Play with the computer');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start playing'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(c.solo, isTrue);
    expect(device.awake, isTrue, reason: 'the screen stays on during a game');
    expect(c.game!.names, {0: 'Asha', 2: 'Computer'});
    expect(find.text('It is your turn'), findsOneWidget);

    // Play until the computer has had three turns of its own.
    var computerMoves = 0;
    var lastMove = 0;
    for (var i = 0; i < 300 && computerMoves < 3; i++) {
      final g = c.game!;
      if (g.lastMove != null && g.lastMove!.n != lastMove) {
        lastMove = g.lastMove!.n;
        if (g.lastMove!.seat == 2) computerMoves++;
      }
      if (g.turn == 0 && g.phase == 'throw') {
        c.throwShells();
      } else if (g.turn == 0 && g.phase == 'move') {
        if (c.selectedFrom == null) c.tapCell(c.movableCells.first);
        c.confirmMove();
      }
      await tester.pump(const Duration(milliseconds: 800));
    }
    expect(computerMoves, 3);
    expect(c.mySeat, 0);
    expect(tester.takeException(), isNull);
    await settleTimers(tester, c);
    expect(device.awake, isFalse);
  });

  testWidgets('the whole app switches to Telugu and Hindi from the first screen', (tester) async {
    SharedPreferences.setMockInitialValues({'bk.lang': 'en'});
    final c = newController();
    await tester.pumpWidget(BaarakattaApp(controller: c));
    await tester.pump();
    await tester.tap(find.text('తెలుగు'));
    await tester.pump();
    expect(find.text('కొత్త ఆట మొదలుపెట్టండి'), findsOneWidget);
    expect(find.text('Start a new game'), findsNothing);
    await tester.tap(find.text('हिन्दी'));
    await tester.pump();
    expect(find.text('नया खेल शुरू करें'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('bk.lang'), 'hi');
    c.setLang(Lang.en);
  });

  testWidgets('turns and throws are read aloud in the chosen language', (tester) async {
    final speech = RecordingSpeech();
    SharedPreferences.setMockInitialValues({'bk.lang': 'te'});
    final c = newController(speaker: speech);
    await tester.pumpWidget(BaarakattaApp(controller: c));
    await tester.pump();
    c.startLocal(2, const GameOptions());
    await tester.pump();
    while (c.game!.phase == 'throw') {
      c.throwShells();
      await tester.pump(const Duration(milliseconds: 600));
    }
    expect(speech.said, isNotEmpty);
    expect(speech.said.first, startsWith('te-IN|ఆటగాడు 1 కి '));
    await settleTimers(tester, c);
    c.setLang(Lang.en);
  });

  testWidgets('all four choices fit on a phone screen without scrolling, in every language', (tester) async {
    SharedPreferences.setMockInitialValues({'bk.lang': 'en'});
    // A mid-size phone, with the system bars taking their share of the height.
    tester.view.physicalSize = const Size(390, 837);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 38, bottom: 20);
    addTearDown(tester.view.reset);
    final c = newController();
    await tester.pumpWidget(BaarakattaApp(controller: c));
    await tester.pump();
    for (final lang in Lang.values) {
      c.setLang(lang);
      await tester.pump();
      final cards = find.byType(BigAction);
      expect(cards, findsNWidgets(4));
      final last = tester.getRect(cards.last);
      expect(last.bottom, lessThanOrEqualTo(837 - 20), reason: '$lang: the last choice runs off the screen');
      expect(tester.takeException(), isNull);
    }
    c.setLang(Lang.en);
  });
}

class FakeUpdater extends Updater {
  Uri? opened;
  @override
  bool get supported => true;
  @override
  Future<String> currentVersion() async => '1.0.0';
  @override
  Future<UpdateInfo?> check() async =>
      UpdateInfo(version: '1.1.0', download: Uri.parse('https://example.test/baarakatta.apk'));
  @override
  Future<bool> open(UpdateInfo update) async {
    opened = update.download;
    return true;
  }
}
