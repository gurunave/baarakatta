// Drives the real screens through a pass-and-play game, the way a player would.

import 'package:baarakatta/controller.dart';
import 'package:baarakatta/device.dart';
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

/// The text on the button that plays the selected move.
String moveLabel(GameController c) {
  final m = c.selectedMove!;
  return switch (m.kind) {
    MoveKind.enter => 'Bring a coin in',
    MoveKind.enterAll => 'Bring all coins in',
    MoveKind.move => m.value == 1 ? 'Move 1 step' : 'Move ${m.value} steps',
  };
}

/// Taps the Throw button, whichever of its two labels it is showing.
Future<void> tapThrow(WidgetTester tester) async {
  final f = find.byWidgetPredicate((w) => w is Text && (w.data == 'Throw' || w.data == 'Throw again'));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pump(const Duration(milliseconds: 600));
}

/// Chooses something to play when the player has more than one choice.
void choose(GameController c) {
  if (c.selectedMove != null) return;
  if (c.movableCells.isNotEmpty) {
    c.tapCell(c.movableCells.first);
  } else {
    c.selectEnter();
  }
}

/// Plays the game through its buttons, the way people would on a shared
/// device, until [done] says to stop.
Future<void> playUntil(WidgetTester tester, GameController c, bool Function() done) async {
  for (var i = 0; i < 4000 && !done() && c.game!.phase != 'over'; i++) {
    final g = c.game!;
    // Throw whenever a throw is owed, except when a third equal throw would cancel the turn.
    if (g.phase == 'throw' && !(g.runCount == 2 && c.canMove && c.selectedValue != null)) {
      await tapThrow(tester);
      continue;
    }
    choose(c);
    await tester.pump();
    await tapText(tester, moveLabel(c));
    await tester.pump(const Duration(milliseconds: 600));
  }
}

void main() {
  testWidgets('the first screen offers four clear choices', (tester) async {
    SharedPreferences.setMockInitialValues({'bk.lang': 'en'});
    await tester.pumpWidget(BaarakattaApp(controller: newController()));
    await tester.pump();
    expect(find.text('Start a new game'), findsOneWidget);
    expect(find.text('Join a game'), findsOneWidget);
    expect(find.text('Play with the computer'), findsOneWidget);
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

  testWidgets('a new game is two or four teams with a chosen number of players each', (tester) async {
    SharedPreferences.setMockInitialValues({'bk.lang': 'en'});
    final c = newController();
    await tester.pumpWidget(BaarakattaApp(controller: c));
    await tester.pump();
    await tapText(tester, 'Play on this device');
    await tester.pumpAndSettle();
    expect(find.text('How many teams?'), findsOneWidget);
    expect(find.text('Players in each team'), findsOneWidget);
    await tester.tap(find.text('4').first); // four teams
    await tester.pump();
    await tester.tap(find.text('2').last); // two players in each
    await tester.pump();
    await tester.tap(find.text('Start playing'));
    await tester.pumpAndSettle();
    final g = c.game!;
    expect(g.seats, [0, 1, 2, 3]);
    expect([for (final t in g.teams.values) t.members.length], [2, 2, 2, 2]);
    expect(find.text('Team 1'), findsOneWidget);
    expect(find.text('Player 1: Throw a 1 to start'), findsOneWidget);
    await settleTimers(tester, c);
  });

  testWidgets('a game on one device is played with the big buttons', (tester) async {
    final sound = RecordingSound();
    final c = await startLocalGame(tester, sound);
    expect(c.screen, AppScreen.game);
    expect(find.text('Player 1: Throw a 1 to start'), findsOneWidget);
    expect(c.game!.pieces[0], List.filled(coinCount, waiting), reason: 'every coin starts outside');

    await playUntil(tester, c, () => c.game!.moveNo >= 40);
    final g = c.game!;
    expect(g.moveNo, greaterThanOrEqualTo(40));
    expect(g.pieces.values.expand((p) => p).any((i) => i > 0), isTrue, reason: 'coins came in and travelled');
    expect(sound.played, containsAll(['throw', 'move']));
    expect(tester.takeException(), isNull);
    await settleTimers(tester, c);
  });

  testWidgets('tapping a coin on the board selects it and tapping its target moves it', (tester) async {
    final c = await startLocalGame(tester, RecordingSound());
    // Play on until someone has a coin on the board that can step forward.
    await playUntil(tester, c, () => c.movableCells.isNotEmpty);
    expect(c.movableCells, isNotEmpty);
    final from = c.movableCells.first;
    final board = tester.getRect(find.byType(CustomPaint).first);
    final u = board.width / 7;
    Offset at(int r, int col) => board.topLeft + Offset((col + .5) * u, (r + .5) * u);
    await tester.ensureVisible(find.byType(CustomPaint).first);
    await tester.pump();
    final rect = tester.getRect(find.byType(CustomPaint).first);
    Offset onScreen(int r, int col) => at(r, col) - board.topLeft + rect.topLeft;
    await tester.tapAt(onScreen(from.r, from.c));
    await tester.pump();
    expect(c.selectedFrom, from);
    final move = c.selectedMove!;
    final before = c.game!.moveNo;
    await tester.tapAt(onScreen(move.cell.r, move.cell.c));
    await tester.pump(const Duration(milliseconds: 600));
    expect(c.game!.moveNo, before + 1);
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
    await tapThrow(tester);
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
    // The first move of the game is someone bringing a coin in with their 1.
    await playUntil(tester, c, () => c.game!.moveNo == 1);
    final mover = c.game!.lastMove!.by;
    final seat = c.game!.lastMove!.seat;
    expect(c.game!.pieces[seat]!.where((i) => i == 0).length, 1);

    final takeBack = find.text('Take back the move');
    await tester.ensureVisible(takeBack);
    await tester.pump();
    await tester.tap(takeBack);
    await tester.pump(const Duration(milliseconds: 600));
    expect(c.game!.moveNo, 0);
    expect(c.game!.thrower, mover);
    expect(c.game!.pending, contains(1), reason: 'the 1 is back in hand');
    expect(c.game!.pieces[seat], List.filled(coinCount, waiting));
    expect(takeBack, findsNothing);

    // Played again, the offer disappears by itself once the time is up.
    await tapText(tester, 'Bring a coin in');
    await tester.pump(const Duration(milliseconds: 600));
    expect(takeBack, findsOneWidget);
    await tester.pump(const Duration(seconds: takeBackSeconds + 1));
    expect(takeBack, findsNothing);
    await settleTimers(tester, c);
  });

  testWidgets('playing with the computer: it takes its own turns and the player keeps theirs', (tester) async {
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
    expect({for (final e in c.game!.teams.entries) e.key: e.value.members.single.name}, {0: 'Asha', 2: 'Computer'});
    expect(find.text('Throw a 1 to start'), findsOneWidget);

    // Play until the computer has moved three times on its own.
    var computerMoves = 0;
    var lastMove = 0;
    for (var i = 0; i < 3000 && computerMoves < 3; i++) {
      final g = c.game!;
      if (g.lastMove != null && g.lastMove!.n != lastMove) {
        lastMove = g.lastMove!.n;
        if (g.lastMove!.by == 'p1') computerMoves++;
      }
      if (c.isMyTurn) {
        if (g.phase == 'throw' && !(g.runCount == 2 && c.canMove && c.selectedValue != null)) {
          c.throwShells();
        } else {
          choose(c);
          c.confirmMove();
        }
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
    c.startLocal(const GameOptions());
    await tester.pump();
    c.throwShells();
    await tester.pump(const Duration(milliseconds: 600));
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
