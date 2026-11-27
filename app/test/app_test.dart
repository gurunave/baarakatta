// Drives the real screens through a pass-and-play game, the way a player would.

import 'package:baarakatta/controller.dart';
import 'package:baarakatta/game/board.dart';
import 'package:baarakatta/game/rules.dart';
import 'package:baarakatta/main.dart';
import 'package:baarakatta/sound.dart';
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

Future<GameController> startLocalGame(
  WidgetTester tester,
  RecordingSound sound, {
  Size size = const Size(390, 844),
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final c = GameController(sound: sound, updater: NoUpdater());
  await tester.pumpWidget(BaarakattaApp(controller: c));
  await tester.pump();
  await tester.tap(find.text('Play on this device'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Start playing'));
  await tester.pumpAndSettle();
  return c;
}

void main() {
  testWidgets('the first screen offers three clear choices', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      BaarakattaApp(
        controller: GameController(sound: NoSound(), updater: NoUpdater()),
      ),
    );
    await tester.pump();
    expect(find.text('Start a new game'), findsOneWidget);
    expect(find.text('Join a game'), findsOneWidget);
    expect(find.text('Play on this device'), findsOneWidget);
  });

  testWidgets('starting online without a name asks for it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      BaarakattaApp(
        controller: GameController(sound: NoSound(), updater: NoUpdater()),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Start a new game'));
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
  });

  testWidgets('the game screen also fits a wide desktop window', (tester) async {
    final c = await startLocalGame(tester, RecordingSound(), size: const Size(1280, 800));
    expect(c.screen, AppScreen.game);
    expect(find.text('Throw'), findsOneWidget);
    expect(tester.takeException(), isNull);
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
  });

  testWidgets('a published update is offered on the first screen and opened by one button', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final updater = FakeUpdater();
    final c = GameController(sound: NoSound(), updater: updater);
    await tester.pumpWidget(BaarakattaApp(controller: c));
    await tester.pumpAndSettle();
    expect(find.text('A new version is ready (1.1.0)'), findsOneWidget);
    expect(find.text('Version 1.0.0'), findsOneWidget);
    await tester.tap(find.text('Update'));
    await tester.pump();
    expect(updater.opened, Uri.parse('https://example.test/baarakatta.apk'));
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
