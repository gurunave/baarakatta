import 'dart:convert';

import 'package:baarakatta/game/board.dart';
import 'package:baarakatta/game/rules.dart';
import 'package:flutter_test/flutter_test.dart';

const up = [1, 1, 1, 1, 1, 1];
const down = [0, 0, 0, 0, 0, 0];
List<int> shellsOf(int n) => [...List.filled(n, 1), ...List.filled(6 - n, 0)];

GameState twoPlayer([GameOptions opts = const GameOptions()]) =>
    createGame(opts, const [SeatPlayer(seat: 0, id: 'a', name: 'Asha'), SeatPlayer(seat: 2, id: 'b', name: 'Bala')]);

int indexOnRoute(int seat, Cell target) =>
    [for (var i = 0; i < finalIndex; i++) i].firstWhere((i) => cellOf(seat, i) == target);

Matcher throwsGame(String part) => throwsA(isA<GameError>().having((e) => e.message, 'message', contains(part)));

void main() {
  test('throw values: 1-6 mouths up count, none up is bara (12)', () {
    expect(throwValue(shellsOf(3)), 3);
    expect(throwValue(up), 6);
    expect(throwValue(down), 12);
    expect(isBonusThrow(up) && isBonusThrow(down) && !isBonusThrow(shellsOf(2)), isTrue);
  });

  test('options are normalised', () {
    final o = GameOptions.fromJson({'maxPlayers': '4', 'pieces': 4, 'teams': true, 'requireCapture': false});
    expect(o.toJson(), {'maxPlayers': 4, 'pieces': 4, 'teams': true, 'requireCapture': false, 'captureBonus': true});
    expect(GameOptions.fromJson({'maxPlayers': 2, 'teams': true}).teams, isFalse);
    expect(seatsFor(2), [0, 2]);
  });

  test('a plain throw moves to the move phase; a piece moves that many steps', () {
    final g = twoPlayer();
    doThrow(g, 0, shellsOf(3));
    expect(g.phase, 'move');
    expect(g.pending, [3]);
    expect(() => doThrow(g, 0, shellsOf(2)), throwsA(isA<GameError>()));
    applyMove(g, 0, 0, 3);
    expect(g.pieces[0]![0], 3);
    expect(g.turn, 2);
    expect(g.phase, 'throw');
  });

  test('a bonus throw keeps the throw phase and stacks values', () {
    final g = twoPlayer();
    doThrow(g, 0, up);
    expect(g.phase, 'throw');
    doThrow(g, 0, down);
    expect(g.phase, 'throw');
    doThrow(g, 0, shellsOf(2));
    expect(g.phase, 'move');
    expect(g.pending, [6, 12, 2]);
    applyMove(g, 0, 0, 12);
    expect(g.turn, 0);
    expect(g.pending, [6, 2]);
    applyMove(g, 0, 1, 6);
    applyMove(g, 0, 1, 2);
    expect(g.pieces[0]![1], 8);
    expect(g.turn, 2);
  });

  test('it is not legal to throw out of turn or move an unavailable value', () {
    final g = twoPlayer();
    expect(() => doThrow(g, 2, shellsOf(1)), throwsGame('Not your turn'));
    doThrow(g, 0, shellsOf(1));
    expect(() => applyMove(g, 0, 0, 5), throwsGame('not available'));
    expect(() => applyMove(g, 2, 0, 1), throwsGame('Not your turn'));
  });

  test('landing on an opponent on an open cell captures it and earns an extra throw', () {
    final g = twoPlayer();
    g.pieces[2]![0] = indexOnRoute(2, cellOf(0, 4));
    doThrow(g, 0, shellsOf(4));
    expect(movesFor(g, 0, 4).firstWhere((m) => m.pieceId == 0).capture, isTrue);
    applyMove(g, 0, 0, 4);
    expect(g.pieces[2]![0], 0, reason: 'captured piece goes back to its home');
    expect(g.captures[0], 1);
    expect(g.turn, 0, reason: 'capture grants another throw');
    expect(g.phase, 'throw');
  });

  test('safe cells cannot be captured on', () {
    final g = twoPlayer();
    g.pieces[0]![0] = 10;
    doThrow(g, 0, shellsOf(2));
    final m = movesFor(g, 0, 2).firstWhere((x) => x.pieceId == 0);
    expect(m.cell, const Cell(0, 3));
    expect(m.capture, isFalse);
    applyMove(g, 0, 0, 2);
    expect(g.pieces[2]!.where((i) => i == 0).length, 6);
    expect(g.captures[0], 0);
  });

  test('a player must capture before entering the middle ring', () {
    final g = twoPlayer();
    g.pieces[0]![0] = outerLapEnd;
    g.pieces[0]![1] = 19;
    doThrow(g, 0, shellsOf(5));
    final moves = movesFor(g, 0, 5);
    expect([for (final m in moves) m.pieceId]..sort(), [1, 2, 3, 4, 5]);
    expect(moves.any((m) => m.to >= middleEntry), isFalse);
    g.captures[0] = 1;
    expect(movesFor(g, 0, 5).any((m) => m.pieceId == 0 && m.to == 29), isTrue);
  });

  test('the rule can be switched off', () {
    final g = twoPlayer(const GameOptions(requireCapture: false));
    g.pieces[0]![0] = outerLapEnd;
    doThrow(g, 0, shellsOf(1));
    expect(movesFor(g, 0, 1).any((m) => m.pieceId == 0 && m.to == middleEntry), isTrue);
  });

  test('a throw with no legal move passes the turn', () {
    final g = twoPlayer();
    g.captures[0] = 1;
    g.pieces[0] = List.filled(6, finalIndex - 1);
    doThrow(g, 0, shellsOf(4));
    expect(g.turn, 2);
    expect(g.pending, isEmpty);
  });

  test('the centre needs an exact throw and the last piece home wins', () {
    final g = twoPlayer(const GameOptions(pieces: 2));
    g.captures[0] = 1;
    g.pieces[0] = [finalIndex, finalIndex - 2];
    doThrow(g, 0, shellsOf(3));
    expect(g.turn, 2, reason: 'overshoot is not allowed');
    doThrow(g, 2, shellsOf(1));
    applyMove(g, 2, 0, 1);
    doThrow(g, 0, shellsOf(2));
    applyMove(g, 0, 1, 2);
    expect(g.phase, 'over');
    expect(g.winner!.seats, [0]);
    expect(g.winner!.names.first, 'Asha');
    expect(() => doThrow(g, 2, shellsOf(1)), throwsGame('over'));
  });

  test('teams: partners are not captured and win together', () {
    final g = createGame(const GameOptions(maxPlayers: 4, teams: true, pieces: 1), const [
      SeatPlayer(seat: 0, id: 'a', name: 'A'),
      SeatPlayer(seat: 1, id: 'b', name: 'B'),
      SeatPlayer(seat: 2, id: 'c', name: 'C'),
      SeatPlayer(seat: 3, id: 'd', name: 'D'),
    ]);
    final cIdx = indexOnRoute(2, cellOf(0, 2));
    g.pieces[2]![0] = cIdx;
    doThrow(g, 0, shellsOf(2));
    expect(movesFor(g, 0, 2).first.capture, isFalse);
    applyMove(g, 0, 0, 2);
    expect(g.pieces[2]![0], cIdx);
    expect(g.turn, 1);
    g.pieces[0]![0] = finalIndex;
    g.captures[0] = 1;
    g.turn = 2;
    g.phase = 'throw';
    g.pieces[2]![0] = finalIndex - 1;
    doThrow(g, 2, shellsOf(1));
    applyMove(g, 2, 0, 1);
    expect(g.phase, 'over');
    expect(g.winner!.seats, [0, 2]);
  });

  test('a finished player is skipped in the turn order and skipTurn moves on', () {
    final g = createGame(const GameOptions(maxPlayers: 3, pieces: 1), const [
      SeatPlayer(seat: 0, id: 'a', name: 'A'),
      SeatPlayer(seat: 1, id: 'b', name: 'B'),
      SeatPlayer(seat: 2, id: 'c', name: 'C'),
    ]);
    g.pieces[1]![0] = finalIndex;
    skipTurn(g);
    expect(g.turn, 2);
    skipTurn(g);
    expect(g.turn, 0);
  });

  test('a server state document parses into the same shape', () {
    final g = GameState.fromJson(
      jsonDecode('''
      {"options":{"maxPlayers":2,"pieces":4,"teams":false,"requireCapture":true,"captureBonus":true},
       "seats":[0,2],"players":{"0":{"id":"a","name":"Asha"},"2":{"id":"b","name":"Bala"}},
       "pieces":{"0":[3,0,0,0],"2":[0,0,0,0]},"captures":{"0":0,"2":0},
       "turn":2,"phase":"move","pending":[4],"extraThrows":0,
       "lastThrow":{"seat":2,"shells":[1,1,1,1,0,0],"value":4,"bonus":false,"turnNo":2,"n":2},
       "lastMove":{"seat":0,"pieceId":0,"from":0,"to":3,"value":3,"captured":[],"turnNo":1,"n":1},
       "winner":null,"turnNo":2,"throwNo":2,"moveNo":1,
       "log":[{"seat":null,"text":"Game started","turnNo":1},{"seat":0,"text":"threw 3","turnNo":1}]}
    ''') as Map<String, dynamic>,
    );
    expect(g.pieces[0], [3, 0, 0, 0]);
    expect(g.nameOf(2), 'Bala');
    expect(g.lastThrow!.value, 4);
    expect(g.log.first.seat, isNull);
    expect(usableValues(g, 2), [4]);
    expect(movesFor(g, 2, 4).length, 4);
  });

  test('a plain move can be taken back and played again with the same throw', () {
    final g = twoPlayer();
    doThrow(g, 0, shellsOf(3));
    applyMove(g, 0, 0, 3, now: 1000);
    expect(g.turn, 2, reason: 'the turn had passed on');
    expect(canUndo(g, 0, now: 2000), isTrue);
    expect(canUndo(g, 2, now: 2000), isFalse, reason: 'only the mover may take it back');
    undoMove(g, 0, now: 2000);
    expect(g.turn, 0);
    expect(g.phase, 'move');
    expect(g.pending, [3]);
    expect(g.pieces[0]![0], 0);
    expect(g.moveNo, 0);
    expect(g.undoNo, 1);
    expect(g.log.last.text, 'took back the move');
    applyMove(g, 0, 1, 3, now: 2500);
    expect(g.pieces[0]![1], 3);
    expect(g.turn, 2);
  });

  test('a move cannot be taken back after the window, after a throw, or by someone else', () {
    final g = twoPlayer();
    doThrow(g, 0, shellsOf(3));
    applyMove(g, 0, 0, 3, now: 1000);
    expect(() => undoMove(g, 2, now: 1500), throwsGame('Only the player who moved'));
    expect(() => undoMove(g, 0, now: 1000 + undoWindowMs + 1), throwsGame('too late'));
    doThrow(g, 2, shellsOf(2));
    expect(g.undo, isNull);
    expect(() => undoMove(g, 0, now: 1500), throwsGame('no move to take back'));
  });

  test('captures and pieces reaching the centre cannot be taken back', () {
    final g = twoPlayer();
    g.pieces[2]![0] = indexOnRoute(2, cellOf(0, 4));
    doThrow(g, 0, shellsOf(4));
    applyMove(g, 0, 0, 4);
    expect(g.undo, isNull);

    final h = twoPlayer(const GameOptions(pieces: 2));
    h.captures[0] = 1;
    h.pieces[0] = [finalIndex - 2, 0];
    doThrow(h, 0, shellsOf(2));
    applyMove(h, 0, 0, 2);
    expect(h.undo, isNull);
  });
}
