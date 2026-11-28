// These mirror test/rules.test.js at the top of the repository: the Dart and
// JavaScript rules must agree, because the server checks every move.

import 'dart:convert';

import 'package:baarakatta/game/board.dart';
import 'package:baarakatta/game/rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shells for a given throw: n mouths up, or none up for 12.
List<int> sh(int n) => n == 12 ? List.filled(6, 0) : [...List.filled(n, 1), ...List.filled(6 - n, 0)];

List<Member> people(int n) => [
  for (final name in ['Asha', 'Bala', 'Chitra', 'Dev', 'Esha', 'Farid', 'Gita', 'Hari'].take(n))
    Member(id: name[0].toLowerCase(), name: name),
];

/// Asha (a) at the bottom against Bala (b) at the top.
GameState duel() => createGame(const GameOptions(), people(2));

/// A game where everyone has already thrown their 1.
GameState started([GameState? state]) {
  final g = state ?? duel();
  for (final t in g.teams.values) {
    for (final m in t.members) {
      g.opened.add(m.id);
    }
  }
  return g;
}

void place(GameState g, int seat, List<int> positions) => g.pieces[seat] = [...positions];

/// The route index, for [seat], of the square that is [index] on the route of [other].
int sameSquare(int seat, int other, int index) =>
    [for (var i = 0; i < finalIndex; i++) i].firstWhere((i) => cellOf(seat, i) == cellOf(other, index));

Matcher throwsGame(String part) => throwsA(isA<GameError>().having((e) => e.message, 'message', contains(part)));

void main() {
  test('throws: mouths up count 1-6, none up is 12; 1, 5, 6 and 12 earn another throw', () {
    expect(throwValue(sh(3)), 3);
    expect(throwValue(sh(6)), 6);
    expect(throwValue(sh(12)), 12);
    expect([1, 2, 3, 4, 5, 6, 12].where(isBonusValue), [1, 5, 6, 12]);
  });

  test('options: two or four teams of equal size', () {
    expect(GameOptions.fromJson({}).toJson(), {'teams': 2, 'teamSize': 1, 'maxPlayers': 2});
    expect(GameOptions.fromJson({'teams': 4, 'teamSize': 2}).toJson(), {'teams': 4, 'teamSize': 2, 'maxPlayers': 8});
    expect(GameOptions.fromJson({'teams': 3, 'teamSize': 9}).toJson(), {'teams': 2, 'teamSize': 1, 'maxPlayers': 2});
    expect(seatsFor(2), [0, 2]);
    expect(seatsFor(4), [0, 1, 2, 3]);
    expect(() => createGame(const GameOptions(), people(3)), throwsGame('same number'));
    expect(() => createGame(const GameOptions(teams: 4), people(2)), throwsGame('each team'));
  });

  test('players are dealt round the teams and take turns to throw for their team', () {
    final g = createGame(const GameOptions(), people(4));
    expect([for (final m in g.teams[0]!.members) m.id], ['a', 'c']);
    expect([for (final m in g.teams[2]!.members) m.id], ['b', 'd']);
    final order = <String?>[];
    for (var i = 0; i < 6; i++) {
      order.add(g.thrower);
      doThrow(g, g.thrower, sh(3));
    }
    expect(order, ['a', 'b', 'c', 'd', 'a', 'b']);
  });

  test('all six coins start outside and nothing moves until the player throws a 1', () {
    final g = duel();
    expect(g.pieces[0], List.filled(coinCount, waiting));
    doThrow(g, 'a', sh(6));
    expect(g.thrower, 'a');
    expect(g.pending, isEmpty);
    doThrow(g, 'a', sh(4));
    expect(g.thrower, 'b', reason: 'the turn passes with nothing moved');
    expect(g.pieces[0], List.filled(coinCount, waiting));
  });

  test('a 1 brings one coin to the home square and earns another throw', () {
    final g = duel();
    doThrow(g, 'a', sh(1));
    expect(g.opened, contains('a'));
    expect(g.phase, 'throw');
    expect(g.pending, [1]);
    final moves = movesFor(g, 0, 1);
    expect(moves, isNotEmpty);
    expect(moves.every((m) => m.kind == MoveKind.enter), isTrue);
    applyMove(g, 'a', moves.first.pieceId, 1);
    expect(g.pieces[0]!.where((i) => i == 0).length, 1);
    expect(g.thrower, 'a', reason: 'still owes the extra throw');
    expect(g.phase, 'throw');
  });

  test('each player needs their own 1, even when a team-mate has already started', () {
    final g = createGame(const GameOptions(), people(4));
    doThrow(g, 'a', sh(1));
    applyMove(g, 'a', 0, 1);
    doThrow(g, 'a', sh(3));
    applyMove(g, 'a', 0, 3);
    doThrow(g, 'b', sh(2));
    expect(g.thrower, 'c');
    doThrow(g, 'c', sh(4));
    expect(g.pieces[0]![0], 3, reason: 'Chitra has not thrown a 1, so the team coin stays put');
    expect(g.thrower, 'd');
  });

  test('a 5 brings in every coin that is outside', () {
    final g = started();
    place(g, 0, [0, waiting, waiting, waiting, waiting, waiting]);
    doThrow(g, 'a', sh(5));
    final moves = movesFor(g, 0, 5);
    expect(moves.length, 1, reason: 'while coins are waiting, bringing them in comes first');
    expect(moves.first.kind, MoveKind.enterAll);
    applyMove(g, 'a', moves.first.pieceId, 5);
    expect(g.pieces[0], [0, 0, 0, 0, 0, 0]);
  });

  test('bringing a killed coin back in is a choice, not a duty', () {
    final g = started();
    place(g, 0, [10, killed, 0, 0, 0, 0]);
    doThrow(g, 'a', sh(1));
    expect({for (final m in movesFor(g, 0, 1)) m.kind}, {MoveKind.enter, MoveKind.move});
  });

  test('a plain square holds one coin; crossed squares hold any number', () {
    final g = started();
    place(g, 0, [2, 0, 0, 0, 0, 0]);
    doThrow(g, 'a', sh(2));
    expect(movesFor(g, 0, 2).any((m) => m.from == 0), isFalse, reason: 'cannot land on its own coin');
    g.pending = [12];
    g.phase = 'move';
    expect(movesFor(g, 0, 12).firstWhere((m) => m.from == 0).cell, const Cell(0, 3));
    place(g, 0, [12, 0, 0, 0, 0, 0]);
    expect(movesFor(g, 0, 12).any((m) => m.from == 0), isTrue, reason: 'two coins may share a crossed square');
  });

  test('landing on another team coin on a plain square kills it and earns a throw', () {
    final g = started();
    place(g, 0, [1, 0, 0, 0, 0, 0]);
    place(g, 2, [sameSquare(2, 0, 4), 0, 0, 0, 0, 0]);
    doThrow(g, 'a', sh(3));
    applyMove(g, 'a', 0, 3);
    expect(g.pieces[2]![0], killed, reason: 'the killed coin goes back outside');
    expect(g.captures[0], 1);
    expect(g.thrower, 'a');
    expect(g.phase, 'throw', reason: 'a kill earns another throw');
    expect(g.undo, isNull, reason: 'a kill cannot be taken back');
  });

  test('no coin is killed on a crossed square', () {
    final g = started();
    place(g, 0, [10, 0, 0, 0, 0, 0]);
    place(g, 2, [0, 0, 0, 0, 0, 0]);
    doThrow(g, 'a', sh(2));
    final m = movesFor(g, 0, 2).firstWhere((x) => x.from == 10);
    expect(m.cell, const Cell(0, 3));
    expect(m.capture, isFalse);
  });

  test('when a kill is possible it must be played', () {
    final g = started();
    place(g, 0, [1, 8, 0, 0, 0, 0]);
    place(g, 2, [sameSquare(2, 0, 4), 0, 0, 0, 0, 0]);
    doThrow(g, 'a', sh(3));
    final moves = legalMoves(g, 0);
    expect(moves.length, 1);
    expect(moves.first.capture && moves.first.pieceId == 0, isTrue);
    expect(() => applyMove(g, 'a', 1, 3), throwsA(isA<GameError>()));
  });

  test('a team must kill once before any coin leaves the outer ring', () {
    final g = started();
    place(g, 0, [22, 5, 0, 0, 0, 0]);
    doThrow(g, 'a', sh(2));
    expect(movesFor(g, 0, 2).any((m) => m.to >= middleEntry), isFalse);
    g.captures[0] = 1;
    expect(movesFor(g, 0, 2).any((m) => m.pieceId == 0 && m.to == middleEntry), isTrue);
  });

  test('a throw may be played before throwing again, or kept for later', () {
    final g = started();
    place(g, 0, [0, 0, 0, 0, 0, 0]);
    doThrow(g, 'a', sh(6));
    doThrow(g, 'a', sh(12));
    expect(g.pending, [6, 12]);
    applyMove(g, 'a', 0, 12);
    expect(g.phase, 'throw');
    doThrow(g, 'a', sh(2));
    expect(g.phase, 'move');
    expect(g.pending, [6, 2]);
    applyMove(g, 'a', 1, 6);
    applyMove(g, 'a', 1, 2);
    expect(g.pieces[0]![1], 8);
    expect(g.thrower, 'b');
  });

  test('the same number three times running cancels the whole turn', () {
    for (final v in [1, 5, 6, 12]) {
      final g = started();
      place(g, 0, [0, 0, 0, 0, 0, 0]);
      doThrow(g, 'a', sh(v));
      doThrow(g, 'a', sh(v));
      expect(doThrow(g, 'a', sh(v)), isTrue, reason: '$v three times');
      expect(g.thrower, 'b');
      expect(g.pending, isEmpty);
      expect(g.pieces[0], [0, 0, 0, 0, 0, 0], reason: 'nothing was moved');
    }
  });

  test('moving a coin in between, or a mixed run, does not cancel the turn', () {
    final g = started();
    place(g, 0, [0, 0, 0, 0, 0, 0]);
    doThrow(g, 'a', sh(6));
    doThrow(g, 'a', sh(6));
    applyMove(g, 'a', 0, 6);
    doThrow(g, 'a', sh(6));
    expect(g.thrower, 'a');
    expect(g.pending, [6, 6]);

    final h = started();
    place(h, 0, [0, 0, 0, 0, 0, 0]);
    for (final v in [5, 6, 12, 1, 5]) {
      doThrow(h, 'a', sh(v));
    }
    expect(h.thrower, 'a');
    expect(h.pending, [5, 6, 12, 1, 5]);
  });

  test('the centre needs an exact throw, and six coins home win the game', () {
    final g = started();
    g.captures[0] = 1;
    place(g, 0, [finalIndex, finalIndex, finalIndex, finalIndex, finalIndex, finalIndex - 3]);
    doThrow(g, 'a', sh(4));
    expect(g.thrower, 'b', reason: 'a 4 overshoots');
    doThrow(g, 'b', sh(2));
    doThrow(g, 'a', sh(3));
    applyMove(g, 'a', 5, 3);
    expect(g.phase, 'over');
    expect(g.winner!.seats, [0]);
    expect(g.winner!.names, ['Asha']);
    expect(() => doThrow(g, 'b', sh(1)), throwsGame('over'));
  });

  test('the last coin may not be left one step from the centre', () {
    final g = started();
    g.captures[0] = 1;
    place(g, 0, [finalIndex, finalIndex, finalIndex, finalIndex, finalIndex, finalIndex - 3]);
    doThrow(g, 'a', sh(2));
    expect(g.thrower, 'b', reason: 'moving 2 would leave it needing a 1');

    final h = started();
    h.captures[0] = 1;
    place(h, 0, [finalIndex, finalIndex, finalIndex, finalIndex, finalIndex - 1, finalIndex - 4]);
    h.pending = [4];
    h.phase = 'move';
    expect(legalMoves(h, 0), isEmpty, reason: 'nor may another coin finish and leave one stranded there');
    h.pending = [1];
    expect(legalMoves(h, 0).any((m) => m.to == finalIndex), isTrue);

    // If every coin still playing is already there, they may finish: a team is never stuck.
    final k = started();
    k.captures[0] = 1;
    place(k, 0, [finalIndex, finalIndex, finalIndex, finalIndex, finalIndex - 1, finalIndex - 1]);
    k.pending = [1];
    k.phase = 'move';
    expect(legalMoves(k, 0).length, 2);
  });

  test('a plain move can be taken back and played again; a throw settles it', () {
    final g = started();
    place(g, 0, [0, 0, 0, 0, 0, 0]);
    doThrow(g, 'a', sh(3));
    applyMove(g, 'a', 0, 3, now: 1000);
    expect(g.thrower, 'b');
    expect(canUndo(g, 'a', now: 2000) && !canUndo(g, 'b', now: 2000), isTrue);
    expect(() => undoMove(g, 'b', now: 1500), throwsGame('Only the player who moved'));
    undoMove(g, 'a', now: 2000);
    expect(g.thrower, 'a');
    expect(g.phase, 'move');
    expect(g.pending, [3]);
    expect(g.pieces[0]![0], 0);
    expect(g.log.last.text, 'took back the move');
    applyMove(g, 'a', 1, 3, now: 3000);
    expect(() => undoMove(g, 'a', now: 3000 + undoWindowMs + 1), throwsGame('too late'));
    doThrow(g, 'b', sh(2));
    expect(g.undo, isNull);
  });

  test('a server state document parses into the same shape', () {
    final g = GameState.fromJson(
      jsonDecode('''
      {"options":{"teams":2,"teamSize":2,"maxPlayers":4},"seats":[0,2],
       "teams":{"0":{"members":[{"id":"a","name":"Asha"},{"id":"c","name":"Chitra"}],"next":1},
                "2":{"members":[{"id":"b","name":"Bala"},{"id":"d","name":"Dev"}],"next":1}},
       "pieces":{"0":[3,0,-1,-1,-2,-1],"2":[-1,-1,-1,-1,-1,-1]},"captures":{"0":0,"2":0},
       "opened":{"a":true},"turn":0,"thrower":"a","phase":"throw","pending":[6],"extraThrows":0,
       "run":{"value":6,"count":1},
       "lastThrow":{"seat":0,"by":"a","shells":[1,1,1,1,1,1],"value":6,"bonus":true,"turnNo":3,"n":5},
       "lastMove":{"seat":0,"by":"a","kind":"enter","pieceId":1,"from":-1,"to":0,"value":1,"captured":[],"entered":[1],"turnNo":1,"n":2},
       "winner":null,"turnNo":3,"throwNo":5,"moveNo":2,"undo":{"by":"a","seat":0,"at":123},"undoNo":0,
       "log":[{"seat":null,"by":null,"text":"Game started","turnNo":1},{"seat":0,"by":"Asha","text":"threw 6 — throws again!","turnNo":3}]}
    ''') as Map<String, dynamic>,
    );
    expect(g.pieces[0], [3, 0, -1, -1, -2, -1]);
    expect(g.throwerName, 'Asha');
    expect(g.teams[2]!.members.last.name, 'Dev');
    expect(g.opened, {'a'});
    expect(g.runValue, 6);
    expect(g.lastMove!.kind, MoveKind.enter);
    expect(g.undo!.by, 'a');
    expect(g.log.last.by, 'Asha');
    expect(usableValues(g, 0), [6]);
    expect(outsideCount(g, 0), 4);
  });
}
