import 'package:baarakatta/game/board.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every route has 49 positions, visits no square twice and ends at the centre', () {
    for (final route in routes) {
      expect(route.length, finalIndex + 1);
      expect(route.toSet().length, route.length);
      expect(route[finalIndex], centreCell);
    }
  });

  test('home cells sit in the middle of each edge', () {
    expect(homeCell(0), const Cell(6, 3));
    expect(homeCell(1), const Cell(3, 6));
    expect(homeCell(2), const Cell(0, 3));
    expect(homeCell(3), const Cell(3, 0));
  });

  test('the bottom team follows the path as drawn', () {
    final r = routes[0];
    expect(r.sublist(0, 5), const [Cell(6, 3), Cell(6, 4), Cell(6, 5), Cell(6, 6), Cell(5, 6)]);
    expect(r[12], const Cell(0, 3));
    expect(r[23], const Cell(6, 2), reason: 'the outer ring stops on the square before home');
    expect(r[middleEntry], const Cell(5, 1), reason: 'then steps diagonally onto the crossed corner');
    expect(r[middleEntry + 1], const Cell(4, 1));
    expect(r[32], const Cell(1, 5));
    expect(r[innerEntry - 1], const Cell(5, 2));
    expect(r[innerEntry], const Cell(4, 2), reason: 'and straight in to the inner ring');
    expect(r[43], const Cell(2, 3));
    expect(r[finalIndex - 1], const Cell(4, 3));
  });

  test('the top team follows the same path turned round', () {
    final r = routes[2];
    expect(r[0], const Cell(0, 3));
    expect(r[1], const Cell(0, 2));
    expect(r[middleEntry], const Cell(1, 5));
    expect(r[innerEntry], const Cell(2, 4));
    expect(r[finalIndex - 1], const Cell(2, 3));
  });

  test('each step goes to a neighbouring square; only the step into the middle ring is diagonal', () {
    for (final route in routes) {
      for (var i = 1; i < route.length; i++) {
        final dr = (route[i].r - route[i - 1].r).abs();
        final dc = (route[i].c - route[i - 1].c).abs();
        if (i == middleEntry) {
          expect([dr, dc], [1, 1]);
        } else {
          expect(dr + dc, 1, reason: 'step $i jumps');
        }
      }
    }
  });

  test('there are exactly thirteen safe cells in the traditional layout', () {
    var n = 0;
    for (var r = 0; r < 7; r++) {
      for (var c = 0; c < 7; c++) {
        if (isSafe(r, c)) n++;
      }
    }
    expect(n, 13);
    expect(isSafe(3, 0) && isSafe(0, 3) && isSafe(6, 3) && isSafe(3, 6), isTrue);
    expect(isSafe(1, 1) && isSafe(5, 1) && isSafe(1, 5) && isSafe(5, 5), isTrue);
    expect(isSafe(3, 3) && isSafe(2, 3) && isSafe(4, 3) && isSafe(3, 2) && isSafe(3, 4), isTrue);
    expect(isSafe(5, 3) || isSafe(3, 5) || isSafe(6, 6) || isSafe(6, 4), isFalse);
  });
}
