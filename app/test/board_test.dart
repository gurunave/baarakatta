import 'package:baarakatta/game/board.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every route has 52 positions and ends at the centre', () {
    for (final route in routes) {
      expect(route.length, finalIndex + 1);
      expect(route[finalIndex], centreCell);
    }
  });

  test('home cells sit in the middle of each edge', () {
    expect(homeCell(0), const Cell(6, 3));
    expect(homeCell(1), const Cell(3, 6));
    expect(homeCell(2), const Cell(0, 3));
    expect(homeCell(3), const Cell(3, 0));
  });

  test('seat 0 runs the outer ring anticlockwise, returns home, then enters the middle ring', () {
    final r = routes[0];
    expect(r.sublist(0, 5), const [Cell(6, 3), Cell(6, 4), Cell(6, 5), Cell(6, 6), Cell(5, 6)]);
    expect(r[outerLapEnd], const Cell(6, 3));
    expect(r[middleEntry], const Cell(5, 3));
    expect(r[middleEntry + 1], const Cell(5, 2)); // clockwise on the middle ring
    expect(r[innerEntry - 1], const Cell(5, 3));
    expect(r[innerEntry], const Cell(4, 3));
    expect(r[innerEntry + 1], const Cell(4, 4)); // anticlockwise on the inner ring
    expect(r[finalIndex - 1], const Cell(4, 3));
  });

  test('consecutive route cells are orthogonal neighbours', () {
    for (final route in routes) {
      for (var i = 1; i < route.length; i++) {
        final d = (route[i].r - route[i - 1].r).abs() + (route[i].c - route[i - 1].c).abs();
        expect(d, 1, reason: 'step $i jumps');
      }
    }
  });

  test('each ring lap visits every ring cell exactly once', () {
    final r = routes[0];
    expect(r.sublist(0, 24).toSet().length, 24);
    expect(r.sublist(25, 41).toSet().length, 16);
    expect(r.sublist(42, 50).toSet().length, 8);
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

  test('ringOf classifies indices', () {
    expect(ringOf(0), 'outer');
    expect(ringOf(24), 'outer');
    expect(ringOf(25), 'middle');
    expect(ringOf(42), 'inner');
    expect(ringOf(51), 'centre');
    expect(cellOf(2, 0), const Cell(0, 3));
  });
}
