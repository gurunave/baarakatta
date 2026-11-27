import 'package:baarakatta/game/board.dart';
import 'package:baarakatta/game/bot.dart';
import 'package:baarakatta/game/rules.dart';
import 'package:flutter_test/flutter_test.dart';

GameState game([GameOptions o = const GameOptions()]) =>
    createGame(o, const [SeatPlayer(seat: 0, id: 'a', name: 'Asha'), SeatPlayer(seat: 2, id: 'b', name: 'Computer')]);

int indexOnRoute(int seat, Cell target) =>
    [for (var i = 0; i < finalIndex; i++) i].firstWhere((i) => cellOf(seat, i) == target);

void main() {
  test('the computer captures when it can', () {
    final g = game();
    g.turn = 2;
    g.pieces[2]![0] = 5;
    g.pieces[0]![0] = indexOnRoute(0, cellOf(2, 8)); // three steps ahead, on a plain square
    g.phase = 'move';
    g.pending = [3];
    final (value, move) = chooseBotMove(g, 2)!;
    expect(value, 3);
    expect(move.pieceId, 0);
    expect(move.capture, isTrue);
  });

  test('the computer brings a piece into the centre when the throw fits', () {
    final g = game();
    g.turn = 2;
    g.captures[2] = 1;
    g.pieces[2]![3] = finalIndex - 4;
    g.phase = 'move';
    g.pending = [4];
    expect(chooseBotMove(g, 2)!.$2.to, finalIndex);
  });

  test('the computer always finds a legal move, and none when there is none', () {
    final g = game();
    g.turn = 2;
    g.phase = 'move';
    g.pending = [2, 5];
    final (value, move) = chooseBotMove(g, 2)!;
    expect(movesFor(g, 2, value).any((m) => m.pieceId == move.pieceId), isTrue);
    g.pieces[2] = List.filled(6, finalIndex - 1);
    g.captures[2] = 1;
    expect(chooseBotMove(g, 2), isNull);
  });

  test('two computers can play a whole game against each other', () {
    final g = game(const GameOptions(pieces: 4));
    var steps = 0;
    while (g.phase != 'over' && steps < 20000) {
      steps++;
      if (g.phase == 'throw') {
        doThrow(g, g.turn, randomShells());
      } else {
        final (value, move) = chooseBotMove(g, g.turn)!;
        applyMove(g, g.turn, move.pieceId, value);
      }
    }
    expect(g.phase, 'over');
    expect(g.winner, isNotNull);
  });
}
