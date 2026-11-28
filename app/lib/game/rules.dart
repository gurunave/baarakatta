// Game rules for Baarakatta. A Dart port of shared/rules.js.
//
// Online, the server is authoritative and this code only works out which
// moves are legal from the state it sends. On one device it runs the whole
// game. The JSON shape of [GameState] matches what the server stores.
//
// The rules, in short:
//   - 2 or 4 teams with the same number of players each. A team shares six
//     coins and its players take turns to throw.
//   - Six cowrie shells: the number lying mouth up is the throw (1-6); none up
//     is 12. A 1, 5, 6 or 12 earns another throw. The same number three times
//     running cancels the turn, unless a coin was moved in between.
//   - Coins start outside the board. A player cannot move anything until they
//     have thrown a 1 themselves. A 1 brings one coin in to the team's home
//     square; a 5 brings in every coin that is outside.
//   - A plain square holds one coin. Landing on another team's coin kills it:
//     it goes back outside. Crossed squares are safe and hold any number.
//   - A kill must be played when one is possible, and earns another throw. A
//     team must kill once before any of its coins may leave the outer ring.
//   - The centre needs an exact throw. The first team with all six coins in
//     the centre wins.

import 'dart:math';

import 'board.dart';

const int shellCount = 6;
const int coinCount = 6;

/// Where a coin is when it is not on the board.
const int waiting = -1; // has never come in
const int killed = -2; // was sent back out by a kill

/// Throws that earn another throw.
const List<int> bonusThrows = [1, 5, 6, 12];

/// How long after a move its player may still take it back.
const int undoWindowMs = 10000;

const int maxTeamSize = 4;

class GameError implements Exception {
  final String message;
  GameError(this.message);

  @override
  String toString() => message;
}

class GameOptions {
  final int teams; // 2 or 4
  final int teamSize; // players in each team

  const GameOptions({this.teams = 2, this.teamSize = 1});

  int get maxPlayers => teams * teamSize;

  /// Accepts loosely typed input, as normalizeOptions does on the server.
  factory GameOptions.fromJson(Map<String, dynamic>? raw) {
    raw ??= const {};
    final size = num.tryParse('${raw['teamSize']}');
    final ok = size != null && size == size.roundToDouble() && size >= 1 && size <= maxTeamSize;
    return GameOptions(teams: num.tryParse('${raw['teams']}') == 4 ? 4 : 2, teamSize: ok ? size.toInt() : 1);
  }

  Map<String, dynamic> toJson() => {'teams': teams, 'teamSize': teamSize, 'maxPlayers': maxPlayers};
}

class Member {
  final String id;
  final String name;
  const Member({required this.id, required this.name});
}

class Team {
  List<Member> members;
  int next; // whose throw it is the next time this team's turn comes
  Team({required this.members, this.next = 0});

  Team copy() => Team(members: [...members], next: next);
}

class Occupant {
  final int seat;
  final int pieceId;
  final int index;
  const Occupant(this.seat, this.pieceId, this.index);

  factory Occupant.fromJson(Map<String, dynamic> j) =>
      Occupant((j['seat'] as num).toInt(), (j['pieceId'] as num).toInt(), (j['index'] as num?)?.toInt() ?? 0);
}

/// What a move does: step a coin along the route, or bring coins in.
enum MoveKind { move, enter, enterAll }

class Move {
  final MoveKind kind;
  final int value; // the throw it uses
  final int pieceId;
  final int from;
  final int to;
  final Cell cell;
  final bool capture;
  final List<Occupant> captures;

  /// The coins that come in, for [MoveKind.enter] and [MoveKind.enterAll].
  final List<int> enters;

  const Move({
    required this.kind,
    required this.value,
    required this.pieceId,
    required this.from,
    required this.to,
    required this.cell,
    this.capture = false,
    this.captures = const [],
    this.enters = const [],
  });

  bool get entering => kind != MoveKind.move;
}

class ThrowInfo {
  final int seat;
  final String? by;
  final List<int> shells;
  final int value;
  final bool bonus;
  final int turnNo;
  final int n;
  const ThrowInfo({
    required this.seat,
    required this.by,
    required this.shells,
    required this.value,
    required this.bonus,
    required this.turnNo,
    required this.n,
  });

  factory ThrowInfo.fromJson(Map<String, dynamic> j) => ThrowInfo(
    seat: (j['seat'] as num).toInt(),
    by: j['by'] as String?,
    shells: [for (final s in j['shells'] as List) (s as num).toInt()],
    value: (j['value'] as num).toInt(),
    bonus: j['bonus'] == true,
    turnNo: (j['turnNo'] as num).toInt(),
    n: (j['n'] as num).toInt(),
  );
}

class MoveInfo {
  final int seat;
  final String? by;
  final MoveKind kind;
  final int pieceId;
  final int from;
  final int to;
  final int value;
  final List<Occupant> captured;
  final int turnNo;
  final int n;
  const MoveInfo({
    required this.seat,
    required this.by,
    required this.kind,
    required this.pieceId,
    required this.from,
    required this.to,
    required this.value,
    required this.captured,
    required this.turnNo,
    required this.n,
  });

  factory MoveInfo.fromJson(Map<String, dynamic> j) => MoveInfo(
    seat: (j['seat'] as num).toInt(),
    by: j['by'] as String?,
    kind: MoveKind.values.asNameMap()['${j['kind']}'] ?? MoveKind.move,
    pieceId: (j['pieceId'] as num).toInt(),
    from: (j['from'] as num).toInt(),
    to: (j['to'] as num).toInt(),
    value: (j['value'] as num).toInt(),
    captured: [
      for (final c in (j['captured'] as List? ?? const [])) Occupant.fromJson(Map<String, dynamic>.from(c as Map)),
    ],
    turnNo: (j['turnNo'] as num).toInt(),
    n: (j['n'] as num).toInt(),
  );
}

class Winner {
  final int team;
  final List<int> seats;
  final List<String> names;
  final bool byDefault;
  const Winner({required this.team, required this.seats, required this.names, this.byDefault = false});

  factory Winner.fromJson(Map<String, dynamic> j) => Winner(
    team: (j['team'] as num?)?.toInt() ?? 0,
    seats: [for (final s in j['seats'] as List) (s as num).toInt()],
    names: [for (final s in j['names'] as List) '$s'],
    byDefault: j['byDefault'] == true,
  );
}

class LogEntry {
  final int? seat;

  /// The name of the player who did it, when there was one.
  final String? by;
  final String text;
  final int turnNo;
  const LogEntry(this.seat, this.by, this.text, this.turnNo);
}

/// The last move, while it can still be taken back.
class UndoInfo {
  final String? by;
  final int seat;
  final int at; // milliseconds since the epoch

  /// The position before the move. Only present when this device runs the
  /// rules; online the server keeps it.
  final GameSnapshot? prev;
  const UndoInfo({required this.by, required this.seat, required this.at, this.prev});
}

class GameState {
  GameOptions options;
  List<int> seats;
  Map<int, Team> teams;
  Map<int, List<int>> pieces;
  Map<int, int> captures;
  Set<String> opened; // ids of players who have thrown their 1
  int turn;
  String? thrower; // id of the player whose throw it is
  String phase; // 'throw' | 'move' | 'over'
  List<int> pending;
  int extraThrows;
  int? runValue; // the same number thrown in a row, with no move in between
  int runCount;
  ThrowInfo? lastThrow;
  MoveInfo? lastMove;
  Winner? winner;
  int turnNo;
  int throwNo;
  int moveNo;
  UndoInfo? undo;
  int undoNo;
  List<LogEntry> log;

  GameState({
    required this.options,
    required this.seats,
    required this.teams,
    required this.pieces,
    required this.captures,
    required this.turn,
    Set<String>? opened,
    this.thrower,
    this.phase = 'throw',
    List<int>? pending,
    this.extraThrows = 0,
    this.runValue,
    this.runCount = 0,
    this.lastThrow,
    this.lastMove,
    this.winner,
    this.turnNo = 1,
    this.throwNo = 0,
    this.moveNo = 0,
    this.undo,
    this.undoNo = 0,
    List<LogEntry>? log,
  }) : opened = opened ?? {},
       pending = pending ?? [],
       log = log ?? [];

  factory GameState.fromJson(Map<String, dynamic> j) {
    Map<int, T> bySeat<T>(Object? raw, T Function(Object? v) f) => {
      for (final e in (raw as Map? ?? const {}).entries) int.parse('${e.key}'): f(e.value),
    };
    Map<String, dynamic>? obj(Object? raw) => raw == null ? null : Map<String, dynamic>.from(raw as Map);
    final lt = obj(j['lastThrow']);
    final lm = obj(j['lastMove']);
    final w = obj(j['winner']);
    final u = obj(j['undo']);
    final run = obj(j['run']);
    return GameState(
      options: GameOptions.fromJson(obj(j['options'])),
      seats: [for (final s in j['seats'] as List) (s as num).toInt()],
      teams: bySeat(
        j['teams'],
        (v) => Team(
          members: [
            for (final m in ((v as Map)['members'] as List? ?? const []))
              Member(id: '${(m as Map)['id']}', name: '${m['name'] ?? ''}'),
          ],
          next: (v['next'] as num?)?.toInt() ?? 0,
        ),
      ),
      pieces: bySeat(j['pieces'], (v) => [for (final i in v as List) (i as num).toInt()]),
      captures: bySeat(j['captures'], (v) => (v as num).toInt()),
      opened: {
        for (final e in (j['opened'] as Map? ?? const {}).entries)
          if (e.value == true) '${e.key}',
      },
      turn: (j['turn'] as num).toInt(),
      thrower: j['thrower'] as String?,
      phase: '${j['phase']}',
      pending: [for (final v in (j['pending'] as List? ?? const [])) (v as num).toInt()],
      extraThrows: (j['extraThrows'] as num?)?.toInt() ?? 0,
      runValue: (run?['value'] as num?)?.toInt(),
      runCount: (run?['count'] as num?)?.toInt() ?? 0,
      lastThrow: lt == null ? null : ThrowInfo.fromJson(lt),
      lastMove: lm == null ? null : MoveInfo.fromJson(lm),
      winner: w == null ? null : Winner.fromJson(w),
      turnNo: (j['turnNo'] as num?)?.toInt() ?? 1,
      throwNo: (j['throwNo'] as num?)?.toInt() ?? 0,
      moveNo: (j['moveNo'] as num?)?.toInt() ?? 0,
      undo: u == null
          ? null
          : UndoInfo(by: u['by'] as String?, seat: (u['seat'] as num).toInt(), at: (u['at'] as num?)?.toInt() ?? 0),
      undoNo: (j['undoNo'] as num?)?.toInt() ?? 0,
      log: [
        for (final e in (j['log'] as List? ?? const []))
          LogEntry(
            ((e as Map)['seat'] as num?)?.toInt(),
            e['by'] as String?,
            '${e['text']}',
            (e['turnNo'] as num?)?.toInt() ?? 0,
          ),
      ],
    );
  }

  /// The name of the player whose throw it is.
  String get throwerName => nameOfMember(thrower) ?? '';

  String? nameOfMember(String? id) {
    for (final t in teams.values) {
      for (final m in t.members) {
        if (m.id == id) return m.name;
      }
    }
    return null;
  }
}

/// A copy of everything a move can change, kept so the move can be taken back.
class GameSnapshot {
  final Map<int, List<int>> pieces;
  final Map<int, int> captures;
  final Map<int, Team> teams;
  final int turn;
  final String? thrower;
  final String phase;
  final List<int> pending;
  final int extraThrows;
  final int? runValue;
  final int runCount;
  final int turnNo;
  final int moveNo;
  final MoveInfo? lastMove;
  final List<LogEntry> log;

  GameSnapshot(GameState s)
    : pieces = {
        for (final e in s.pieces.entries) e.key: [...e.value],
      },
      captures = {...s.captures},
      teams = {for (final e in s.teams.entries) e.key: e.value.copy()},
      turn = s.turn,
      thrower = s.thrower,
      phase = s.phase,
      pending = [...s.pending],
      extraThrows = s.extraThrows,
      runValue = s.runValue,
      runCount = s.runCount,
      turnNo = s.turnNo,
      moveNo = s.moveNo,
      lastMove = s.lastMove,
      log = [...s.log];

  void restore(GameState s) {
    s.pieces = pieces;
    s.captures = captures;
    s.teams = teams;
    s.turn = turn;
    s.thrower = thrower;
    s.phase = phase;
    s.pending = pending;
    s.extraThrows = extraThrows;
    s.runValue = runValue;
    s.runCount = runCount;
    s.turnNo = turnNo;
    s.moveNo = moveNo;
    s.lastMove = lastMove;
    s.log = log;
  }
}

/// Two teams sit opposite each other.
List<int> seatsFor(int teams) => teams == 4 ? [0, 1, 2, 3] : [0, 2];

// Cowrie shells: 1 = mouth up, 0 = mouth down.
int throwValue(List<int> shells) {
  final ups = shells.where((s) => s != 0).length;
  return ups == 0 ? 12 : ups;
}

bool isBonusValue(int value) => bonusThrows.contains(value);

List<int> randomShells([Random? random]) {
  final rnd = random ?? Random.secure();
  return List.generate(shellCount, (_) => rnd.nextBool() ? 1 : 0);
}

/// [players] in joining order. They are dealt round the teams in turn, so with
/// two teams the 1st and 3rd to join play together.
GameState createGame(GameOptions options, List<Member> players) {
  final teamCount = options.teams == 4 ? 4 : 2;
  if (players.length < teamCount) throw GameError('Need at least one player in each team');
  if (players.length % teamCount != 0) throw GameError('Each team needs the same number of players');
  final seats = seatsFor(teamCount);
  final teams = {for (final s in seats) s: Team(members: [])};
  for (var i = 0; i < players.length; i++) {
    teams[seats[i % teamCount]]!.members.add(players[i]);
  }
  final state = GameState(
    options: GameOptions(teams: teamCount, teamSize: players.length ~/ teamCount),
    seats: seats,
    teams: teams,
    pieces: {for (final s in seats) s: List.filled(coinCount, waiting)},
    captures: {for (final s in seats) s: 0},
    turn: seats.first,
  );
  _beginTurn(state, seats.first);
  _log(state, null, 'Game started');
  return state;
}

void _log(GameState state, int? seat, String text) {
  state.log.add(LogEntry(seat, seat == null ? null : state.nameOfMember(state.thrower), text, state.turnNo));
  if (state.log.length > 40) state.log.removeRange(0, state.log.length - 40);
}

int? seatOfPlayer(GameState state, String? playerId) {
  for (final seat in state.seats) {
    if (state.teams[seat]!.members.any((m) => m.id == playerId)) return seat;
  }
  return null;
}

List<String> teamNames(GameState state, int seat) => [for (final m in state.teams[seat]!.members) m.name];

bool hasFinished(GameState state, int seat) => state.pieces[seat]!.every((i) => i == finalIndex);

int finishedCount(GameState state, int seat) => state.pieces[seat]!.where((i) => i == finalIndex).length;

int outsideCount(GameState state, int seat) => state.pieces[seat]!.where((i) => i < 0).length;

/// Every coin standing on (r, c).
List<Occupant> occupants(GameState state, int r, int c) {
  final out = <Occupant>[];
  final target = Cell(r, c);
  for (final seat in state.seats) {
    final list = state.pieces[seat]!;
    for (var pieceId = 0; pieceId < list.length; pieceId++) {
      if (list[pieceId] >= 0 && cellOf(seat, list[pieceId]) == target) out.add(Occupant(seat, pieceId, list[pieceId]));
    }
  }
  return out;
}

// A team's last coin may not be left one step from the centre, where only a 1
// could finish it. The exception is when every coin still playing is already
// there, so that the team is never stuck.
bool _strandsLastCoin(List<int> pieces, int pieceId, int to) {
  if (pieces.where((i) => i != finalIndex).every((i) => i == finalIndex - 1)) return false;
  final after = [
    for (var id = 0; id < pieces.length; id++)
      if ((id == pieceId ? to : pieces[id]) != finalIndex) id == pieceId ? to : pieces[id],
  ];
  return after.length == 1 && after.first == finalIndex - 1;
}

// Everything [seat] could do with one throw of [value], before the rules about
// what must be played first.
List<Move> _candidateMoves(GameState state, int seat, int value) {
  final pieces = state.pieces[seat]!;
  final out = <Move>[];
  final outside = [
    for (var id = 0; id < pieces.length; id++)
      if (pieces[id] < 0) id,
  ];
  final home = cellOf(seat, 0);
  if (value == 1) {
    for (final id in outside) {
      out.add(Move(kind: MoveKind.enter, value: value, pieceId: id, from: pieces[id], to: 0, cell: home, enters: [id]));
    }
  }
  if (value == 5 && outside.isNotEmpty) {
    out.add(
      Move(
        kind: MoveKind.enterAll,
        value: value,
        pieceId: outside.first,
        from: pieces[outside.first],
        to: 0,
        cell: home,
        enters: outside,
      ),
    );
  }
  for (var pieceId = 0; pieceId < pieces.length; pieceId++) {
    final from = pieces[pieceId];
    if (from < 0 || from == finalIndex) continue;
    final to = from + value;
    if (to > finalIndex) continue;
    if (to >= middleEntry && (state.captures[seat] ?? 0) == 0) continue;
    if (_strandsLastCoin(pieces, pieceId, to)) continue;
    final cell = cellOf(seat, to);
    var captures = const <Occupant>[];
    if (to != finalIndex && !isSafe(cell.r, cell.c)) {
      final there = occupants(state, cell.r, cell.c);
      if (there.any((o) => o.seat == seat)) continue; // one coin to a plain square
      captures = there;
    }
    out.add(
      Move(
        kind: MoveKind.move,
        value: value,
        pieceId: pieceId,
        from: from,
        to: to,
        cell: cell,
        capture: captures.isNotEmpty,
        captures: captures,
      ),
    );
  }
  return out;
}

/// Every move [seat] may make now, each tagged with the throw it uses.
///   1. If a kill is possible, a kill must be played.
///   2. Otherwise, while coins that have never come in are waiting and a 1 or 5
///      is in hand, bringing them in comes first.
List<Move> legalMoves(GameState state, int seat) {
  if (!state.seats.contains(seat)) return const [];
  final all = [for (final value in state.pending.toSet()) ..._candidateMoves(state, seat, value)];
  final kills = [
    for (final m in all)
      if (m.capture) m,
  ];
  if (kills.isNotEmpty) return kills;
  final pieces = state.pieces[seat]!;
  if (pieces.contains(waiting)) {
    final entering = [
      for (final m in all)
        if (m.entering && m.enters.any((id) => pieces[id] == waiting)) m,
    ];
    if (entering.isNotEmpty) return entering;
  }
  return all;
}

List<Move> movesFor(GameState state, int seat, int value) => [
  for (final m in legalMoves(state, seat))
    if (m.value == value) m,
];

List<int> usableValues(GameState state, int seat) {
  final usable = {for (final m in legalMoves(state, seat)) m.value};
  return [
    for (final v in state.pending)
      if (usable.contains(v)) v,
  ];
}

// Hands the turn to [seat]; its players throw in rotation.
void _beginTurn(GameState state, int seat) {
  final team = state.teams[seat]!;
  state.turn = seat;
  state.thrower = team.members[team.next % team.members.length].id;
  team.next = (team.next + 1) % team.members.length;
  state.phase = 'throw';
  state.pending = [];
  state.extraThrows = 0;
  state.runValue = null;
  state.runCount = 0;
}

void _advanceTurn(GameState state) {
  final order = state.seats;
  final i = order.indexOf(state.turn);
  var next = state.turn;
  for (var k = 1; k <= order.length; k++) {
    final s = order[(i + k) % order.length];
    if (!hasFinished(state, s)) {
      next = s;
      break;
    }
  }
  _beginTurn(state, next);
  state.turnNo += 1;
}

// Decide what happens next once every throw of the turn has been made.
void _settle(GameState state) {
  final seat = state.turn;
  if (state.winner != null) {
    state.phase = 'over';
    return;
  }
  if (state.pending.isNotEmpty && legalMoves(state, seat).isNotEmpty) {
    state.phase = 'move';
    return;
  }
  if (state.pending.isNotEmpty) {
    _log(state, seat, 'cannot use ${state.pending.join(', ')}');
    state.pending = [];
  }
  if (state.extraThrows > 0) {
    state.extraThrows -= 1;
    state.phase = 'throw';
    _log(state, seat, 'earns an extra throw');
    return;
  }
  _advanceTurn(state);
}

/// Returns true when the throw cancelled the turn (the same number three times).
bool doThrow(GameState state, String? playerId, List<int> shells) {
  if (state.phase == 'over') throw GameError('The game is over');
  if (state.thrower != playerId) throw GameError('Not your turn');
  if (state.phase != 'throw') throw GameError('Move a coin first');
  if (shells.length != shellCount) throw GameError('Bad throw');
  final seat = state.turn;
  final value = throwValue(shells);
  final bonus = isBonusValue(value);
  state.undo = null; // a new throw settles the move before it
  state.throwNo += 1;
  state.lastThrow = ThrowInfo(
    seat: seat,
    by: playerId,
    shells: [for (final s in shells) s != 0 ? 1 : 0],
    value: value,
    bonus: bonus,
    turnNo: state.turnNo,
    n: state.throwNo,
  );
  state.runCount = state.runValue == value ? state.runCount + 1 : 1;
  state.runValue = value;

  if (state.runCount >= 3) {
    _log(state, seat, 'threw $value three times — turn cancelled');
    _advanceTurn(state);
    return true;
  }

  if (!state.opened.contains(playerId)) {
    if (value != 1) {
      _log(state, seat, 'threw $value — needs a 1 to start');
      if (!bonus) _settle(state);
      return false;
    }
    state.opened.add(playerId!);
  }

  state.pending.add(value);
  _log(state, seat, bonus ? 'threw $value — throws again!' : 'threw $value');
  if (bonus) return false; // may move a coin now, or throw first
  state.phase = 'move';
  _settle(state);
  return false;
}

Move? findMove(GameState state, int seat, int pieceId, int value) {
  for (final m in movesFor(state, seat, value)) {
    if (m.pieceId == pieceId || m.enters.contains(pieceId)) return m;
  }
  return null;
}

void applyMove(GameState state, String? playerId, int pieceId, int value, {int? now}) {
  if (state.phase == 'over') throw GameError('The game is over');
  if (state.thrower != playerId) throw GameError('Not your turn');
  final seat = state.turn;
  final vi = state.pending.indexOf(value);
  if (vi < 0) throw GameError(state.pending.isNotEmpty ? 'That throw is not available' : 'Throw the shells first');
  final move = findMove(state, seat, pieceId, value);
  if (move == null) throw GameError('That coin cannot move $value');
  final owesThrow = state.phase == 'throw';

  // A plain move can be taken back for a short while. A kill, or a coin
  // reaching the centre, cannot: other players have already seen and felt it.
  final undoable = !move.capture && move.to != finalIndex;
  state.undo = undoable
      ? UndoInfo(by: playerId, seat: seat, at: now ?? DateTime.now().millisecondsSinceEpoch, prev: GameSnapshot(state))
      : null;

  state.pending.removeAt(vi);
  state.runValue = null; // a coin was moved: the run of equal throws starts again
  state.runCount = 0;
  for (final o in move.captures) {
    state.pieces[o.seat]![o.pieceId] = killed;
    state.captures[seat] = (state.captures[seat] ?? 0) + 1;
  }
  if (move.kind == MoveKind.move) {
    state.pieces[seat]![move.pieceId] = move.to;
  } else {
    for (final id in move.enters) {
      state.pieces[seat]![id] = 0;
    }
  }
  state.moveNo += 1;
  state.lastMove = MoveInfo(
    seat: seat,
    by: playerId,
    kind: move.kind,
    pieceId: move.pieceId,
    from: move.from,
    to: move.to,
    value: value,
    captured: move.captures,
    turnNo: state.turnNo,
    n: state.moveNo,
  );

  if (move.entering) {
    _log(state, seat, move.enters.length == 1 ? 'brought a coin in' : 'brought ${move.enters.length} coins in');
  } else if (move.capture) {
    _log(state, seat, 'killed a coin');
    state.extraThrows += 1;
  } else {
    _log(state, seat, 'moved $value');
  }

  if (move.to == finalIndex) {
    _log(state, seat, 'brought a coin home (${finishedCount(state, seat)}/$coinCount)');
    if (hasFinished(state, seat)) {
      state.winner = Winner(team: seat, seats: [seat], names: teamNames(state, seat));
      _log(state, seat, 'wins the game!');
      state.phase = 'over';
      state.pending = [];
      return;
    }
  }

  if (!owesThrow) _settle(state); // otherwise the player still has a throw to make
}

bool canUndo(GameState state, String? playerId, {int? now}) {
  final u = state.undo;
  if (u == null || state.phase == 'over' || u.by != playerId) return false;
  return (now ?? DateTime.now().millisecondsSinceEpoch) - u.at <= undoWindowMs;
}

/// Takes back the last move: the coin returns and its player chooses again
/// with the same throw.
void undoMove(GameState state, String? playerId, {int? now}) {
  final u = state.undo;
  final prev = u?.prev;
  if (u == null || prev == null || state.phase == 'over') throw GameError('There is no move to take back');
  if (u.by != playerId) throw GameError('Only the player who moved can take it back');
  if ((now ?? DateTime.now().millisecondsSinceEpoch) - u.at > undoWindowMs) {
    throw GameError('It is too late to take that move back');
  }
  prev.restore(state);
  state.undo = null;
  state.undoNo += 1;
  _log(state, u.seat, 'took back the move');
}

/// Used when the player to throw has gone away.
void skipTurn(GameState state) {
  if (state.phase == 'over') return;
  state.undo = null;
  _log(state, state.turn, 'was away — turn skipped');
  _advanceTurn(state);
}
