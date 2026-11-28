import 'package:baarakatta/game/board.dart';
import 'package:baarakatta/game/bot.dart';
import 'package:baarakatta/game/rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Asha (a) at the bottom against the computer (b) at the top, both started.
GameState game() {
  final g = createGame(const GameOptions(), const [Member(id: 'a', name: 'Asha'), Member(id: 'b', name: 'Computer')]);
  g.opened.addAll(['a', 'b']);
  g.turn = 2;
  g.thrower = 'b';
  return g;
}

int sameSquare(int seat, int other, int index) =>
    [for (var i = 0; i < finalIndex; i++) i].firstWhere((i) => cellOf(seat, i) == cellOf(other, index));

void main() {
  test('the computer brings its coins in when it throws a 1 or a 5', () {
    final g = game();
    g.pending = [5];
    g.phase = 'move';
    expect(chooseBotMove(g, 2)!.kind, MoveKind.enterAll);
  });

  test('the computer brings a coin into the centre when the throw fits', () {
    final g = game();
    g.captures[2] = 1;
    g.pieces[2] = [finalIndex - 4, 3, 0, 0, 0, 0];
    g.phase = 'move';
    g.pending = [4];
    expect(chooseBotMove(g, 2)!.to, finalIndex);
  });

  test('the computer plays a coin rather than risk a third equal throw', () {
    final g = game();
    g.pieces[2] = [0, 0, 0, 0, 0, 0];
    g.pending = [6, 6];
    g.runValue = 6;
    g.runCount = 2;
    expect(botShouldThrow(g, 2), isFalse);
    g.runCount = 1;
    expect(botShouldThrow(g, 2), isTrue);
  });

  test('the computer has no move when nothing is legal', () {
    final g = game();
    g.pending = [3];
    g.phase = 'move';
    expect(chooseBotMove(g, 2), isNull, reason: 'all its coins are outside and a 3 brings none in');
  });

  test('computers can play whole games against each other, two teams or four', () {
    for (final teams in [2, 4]) {
      final g = createGame(GameOptions(teams: teams), [for (var i = 0; i < teams; i++) Member(id: 'p$i', name: 'C$i')]);
      var steps = 0;
      while (g.phase != 'over' && steps++ < 200000) {
        if (botShouldThrow(g, g.turn)) {
          doThrow(g, g.thrower, randomShells());
        } else {
          final m = chooseBotMove(g, g.turn)!;
          applyMove(g, g.thrower, m.pieceId, m.value);
        }
      }
      expect(g.phase, 'over', reason: '$teams teams: no winner after $steps steps');
      expect(finishedCount(g, g.winner!.seats.first), coinCount);
    }
  });
}
