// Game rules for Baarakatta. A Dart port of shared/rules.js.
//
// Online, the server is authoritative and this code only previews legal moves
// from the state it sends. In pass-and-play it runs the whole game. The JSON
// shape of [GameState] matches what the server stores, key for key.

import 'dart:math';

import 'board.dart';

const int shellCount = 6;

/// How long after a move its player may still take it back.
const int undoWindowMs = 10000;

class GameError implements Exception {
  final String message;
  GameError(this.message);

  @override
  String toString() => message;
}

class GameOptions {
  final int maxPlayers; // 2, 3 or 4
  final int pieces; // pieces per player
  final bool teams; // 4 players only: South+North vs East+West
  final bool requireCapture; // must capture before leaving the outer ring
  final bool captureBonus; // a capture earns an extra throw

  const GameOptions({
    this.maxPlayers = 2,
    this.pieces = 6,
    this.teams = false,
    this.requireCapture = true,
    this.captureBonus = true,
  });

  /// Accepts loosely typed input, as normalizeOptions does on the server.
  factory GameOptions.fromJson(Map<String, dynamic>? raw) {
    raw ??= const {};
    final mp = num.tryParse('${raw['maxPlayers']}')?.toInt();
    final maxPlayers = const [2, 3, 4].contains(mp) ? mp! : 2;
    final pc = num.tryParse('${raw['pieces']}');
    final pieces = (pc != null && pc == pc.roundToDouble() && pc >= 1 && pc <= 6) ? pc.toInt() : 6;
    return GameOptions(
      maxPlayers: maxPlayers,
      pieces: pieces,
      teams: raw['teams'] == true && maxPlayers == 4,
      requireCapture: raw['requireCapture'] is bool ? raw['requireCapture'] as bool : true,
      captureBonus: raw['captureBonus'] is bool ? raw['captureBonus'] as bool : true,
    );
  }

  GameOptions copyWith({int? maxPlayers, int? pieces, bool? teams, bool? requireCapture, bool? captureBonus}) {
    final mp = maxPlayers ?? this.maxPlayers;
    return GameOptions(
      maxPlayers: mp,
      pieces: pieces ?? this.pieces,
      teams: (teams ?? this.teams) && mp == 4,
      requireCapture: requireCapture ?? this.requireCapture,
      captureBonus: captureBonus ?? this.captureBonus,
    );
  }

  Map<String, dynamic> toJson() => {
    'maxPlayers': maxPlayers,
    'pieces': pieces,
    'teams': teams,
    'requireCapture': requireCapture,
    'captureBonus': captureBonus,
  };
}

class SeatPlayer {
  final int seat;
  final String id;
  final String name;
  const SeatPlayer({required this.seat, required this.id, required this.name});
}

class Occupant {
  final int seat;
  final int pieceId;
  final int index;
  const Occupant(this.seat, this.pieceId, this.index);

  factory Occupant.fromJson(Map<String, dynamic> j) =>
      Occupant(j['seat'] as int, j['pieceId'] as int, (j['index'] as num?)?.toInt() ?? 0);
}

class Move {
  final int pieceId;
  final int from;
  final int to;
  final Cell cell;
  final bool capture;
  final List<Occupant> captures;
  const Move({
    required this.pieceId,
    required this.from,
    required this.to,
    required this.cell,
    required this.capture,
    required this.captures,
  });
}

class ThrowInfo {
  final int seat;
  final List<int> shells;
  final int value;
  final bool bonus;
  final int turnNo;
  final int n;
  const ThrowInfo({
    required this.seat,
    required this.shells,
    required this.value,
    required this.bonus,
    required this.turnNo,
    required this.n,
  });

  factory ThrowInfo.fromJson(Map<String, dynamic> j) => ThrowInfo(
    seat: j['seat'] as int,
    shells: [for (final s in j['shells'] as List) (s as num).toInt()],
    value: j['value'] as int,
    bonus: j['bonus'] == true,
    turnNo: j['turnNo'] as int,
    n: j['n'] as int,
  );
}

class MoveInfo {
  final int seat;
  final int pieceId;
  final int from;
  final int to;
  final int value;
  final List<Occupant> captured;
  final int turnNo;
  final int n;
  const MoveInfo({
    required this.seat,
    required this.pieceId,
    required this.from,
    required this.to,
    required this.value,
    required this.captured,
    required this.turnNo,
    required this.n,
  });

  factory MoveInfo.fromJson(Map<String, dynamic> j) => MoveInfo(
    seat: j['seat'] as int,
    pieceId: j['pieceId'] as int,
    from: j['from'] as int,
    to: j['to'] as int,
    value: j['value'] as int,
    captured: [
      for (final c in (j['captured'] as List? ?? const [])) Occupant.fromJson(Map<String, dynamic>.from(c as Map)),
    ],
    turnNo: j['turnNo'] as int,
    n: j['n'] as int,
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
  final String text;
  final int turnNo;
  const LogEntry(this.seat, this.text, this.turnNo);
}

/// The last move, while it can still be taken back.
class UndoInfo {
  final int seat;
  final int at; // milliseconds since the epoch

  /// The position before the move. Only present in pass-and-play, where this
  /// device runs the rules; online the server keeps it.
  final Map<String, Object?>? prev;
  const UndoInfo({required this.seat, required this.at, this.prev});
}

class GameState {
  GameOptions options;
  List<int> seats;
  Map<int, String> names;
  Map<int, List<int>> pieces;
  Map<int, int> captures;
  int turn;
  String phase; // 'throw' | 'move' | 'over'
  List<int> pending;
  int extraThrows;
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
    required this.names,
    required this.pieces,
    required this.captures,
    required this.turn,
    this.phase = 'throw',
    List<int>? pending,
    this.extraThrows = 0,
    this.lastThrow,
    this.lastMove,
    this.winner,
    this.turnNo = 1,
    this.throwNo = 0,
    this.moveNo = 0,
    this.undo,
    this.undoNo = 0,
    List<LogEntry>? log,
  }) : pending = pending ?? [],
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
    return GameState(
      options: GameOptions.fromJson(obj(j['options'])),
      seats: [for (final s in j['seats'] as List) (s as num).toInt()],
      names: bySeat(j['players'], (v) => '${(v as Map)['name'] ?? ''}'),
      pieces: bySeat(j['pieces'], (v) => [for (final i in v as List) (i as num).toInt()]),
      captures: bySeat(j['captures'], (v) => (v as num).toInt()),
      turn: (j['turn'] as num).toInt(),
      phase: '${j['phase']}',
      pending: [for (final v in (j['pending'] as List? ?? const [])) (v as num).toInt()],
      extraThrows: (j['extraThrows'] as num?)?.toInt() ?? 0,
      lastThrow: lt == null ? null : ThrowInfo.fromJson(lt),
      lastMove: lm == null ? null : MoveInfo.fromJson(lm),
      winner: w == null ? null : Winner.fromJson(w),
      turnNo: (j['turnNo'] as num?)?.toInt() ?? 1,
      throwNo: (j['throwNo'] as num?)?.toInt() ?? 0,
      moveNo: (j['moveNo'] as num?)?.toInt() ?? 0,
      undo: u == null ? null : UndoInfo(seat: (u['seat'] as num).toInt(), at: (u['at'] as num?)?.toInt() ?? 0),
      undoNo: (j['undoNo'] as num?)?.toInt() ?? 0,
      log: [
        for (final e in (j['log'] as List? ?? const []))
          LogEntry(((e as Map)['seat'] as num?)?.toInt(), '${e['text']}', (e['turnNo'] as num?)?.toInt() ?? 0),
      ],
    );
  }

  String nameOf(int seat) {
    final n = names[seat];
    return (n == null || n.isEmpty) ? seatNames[seat] : n;
  }
}

/// Seats for n players: two players sit opposite each other.
List<int> seatsFor(int n) {
  if (n == 2) return [0, 2];
  if (n == 3) return [0, 1, 2];
  return [0, 1, 2, 3];
}

// Cowrie shells: 1 = mouth up, 0 = mouth down.
int throwValue(List<int> shells) {
  final ups = shells.where((s) => s != 0).length;
  return ups == 0 ? 12 : ups;
}

bool isBonusThrow(List<int> shells) {
  final ups = shells.where((s) => s != 0).length;
  return ups == 0 || ups == shellCount;
}

List<int> randomShells([Random? random]) {
  final rnd = random ?? Random.secure();
  return List.generate(shellCount, (_) => rnd.nextBool() ? 1 : 0);
}

GameState createGame(GameOptions options, List<SeatPlayer> players) {
  final seats = [for (final p in players) p.seat]..sort();
  if (seats.length < 2) throw GameError('Need at least two players');
  var opts = options;
  if (opts.teams && seats.length != 4) opts = opts.copyWith(teams: false);
  final state = GameState(
    options: opts,
    seats: seats,
    names: {for (final p in players) p.seat: p.name},
    pieces: {for (final s in seats) s: List.filled(opts.pieces, 0)},
    captures: {for (final s in seats) s: 0},
    turn: seats.first,
  );
  _log(state, null, 'Game started');
  return state;
}

void _log(GameState state, int? seat, String text) {
  state.log.add(LogEntry(seat, text, state.turnNo));
  if (state.log.length > 40) state.log.removeRange(0, state.log.length - 40);
}

int teamOf(GameState state, int seat) => state.options.teams ? seat % 2 : seat;

bool sameSide(GameState state, int a, int b) => teamOf(state, a) == teamOf(state, b);

List<int> sideSeats(GameState state, int seat) => [
  for (final s in state.seats)
    if (sameSide(state, s, seat)) s,
];

int sideCaptures(GameState state, int seat) => sideSeats(state, seat).fold(0, (n, s) => n + (state.captures[s] ?? 0));

bool hasFinished(GameState state, int seat) => state.pieces[seat]!.every((i) => i == finalIndex);

bool sideFinished(GameState state, int seat) => sideSeats(state, seat).every((s) => hasFinished(state, s));

int finishedCount(GameState state, int seat) => state.pieces[seat]!.where((i) => i == finalIndex).length;

/// Every piece standing on (r, c).
List<Occupant> occupants(GameState state, int r, int c) {
  final out = <Occupant>[];
  final target = Cell(r, c);
  for (final seat in state.seats) {
    final list = state.pieces[seat]!;
    for (var pieceId = 0; pieceId < list.length; pieceId++) {
      if (cellOf(seat, list[pieceId]) == target) {
        out.add(Occupant(seat, pieceId, list[pieceId]));
      }
    }
  }
  return out;
}

/// All legal moves for [seat] using throw [value].
List<Move> movesFor(GameState state, int seat, int value) {
  if (!state.seats.contains(seat)) return const [];
  final out = <Move>[];
  final list = state.pieces[seat]!;
  for (var pieceId = 0; pieceId < list.length; pieceId++) {
    final from = list[pieceId];
    if (from == finalIndex) continue;
    final to = from + value;
    if (to > finalIndex) continue;
    if (state.options.requireCapture && to >= middleEntry && sideCaptures(state, seat) == 0) {
      continue;
    }
    final cell = cellOf(seat, to);
    final enemies = [
      for (final o in occupants(state, cell.r, cell.c))
        if (!sameSide(state, o.seat, seat)) o,
    ];
    final capture = enemies.isNotEmpty && !isSafe(cell.r, cell.c);
    out.add(
      Move(pieceId: pieceId, from: from, to: to, cell: cell, capture: capture, captures: capture ? enemies : const []),
    );
  }
  return out;
}

List<int> usableValues(GameState state, int seat) => [
  for (final v in state.pending)
    if (movesFor(state, seat, v).isNotEmpty) v,
];

void _advanceTurn(GameState state) {
  final order = state.seats;
  final i = order.indexOf(state.turn);
  for (var k = 1; k <= order.length; k++) {
    final s = order[(i + k) % order.length];
    if (!hasFinished(state, s)) {
      state.turn = s;
      break;
    }
  }
  state.phase = 'throw';
  state.pending = [];
  state.extraThrows = 0;
  state.turnNo += 1;
}

// Decide what happens next once we are in the move phase.
void _settle(GameState state) {
  final seat = state.turn;
  if (state.winner != null) {
    state.phase = 'over';
    return;
  }
  if (state.pending.isNotEmpty && usableValues(state, seat).isNotEmpty) {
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

void doThrow(GameState state, int seat, List<int> shells) {
  if (state.phase == 'over') throw GameError('The game is over');
  if (state.turn != seat) throw GameError('Not your turn');
  if (state.phase != 'throw') throw GameError('Move a piece first');
  if (shells.length != shellCount) throw GameError('Bad throw');
  final value = throwValue(shells);
  final bonus = isBonusThrow(shells);
  state.undo = null; // a new throw settles the move before it
  state.throwNo += 1;
  state.lastThrow = ThrowInfo(
    seat: seat,
    shells: [for (final s in shells) s != 0 ? 1 : 0],
    value: value,
    bonus: bonus,
    turnNo: state.turnNo,
    n: state.throwNo,
  );
  state.pending.add(value);
  _log(state, seat, bonus ? 'threw $value — throws again!' : 'threw $value');
  if (bonus) return; // stay in the throw phase
  state.phase = 'move';
  _settle(state);
}

Move? findMove(GameState state, int seat, int pieceId, int value) {
  for (final m in movesFor(state, seat, value)) {
    if (m.pieceId == pieceId) return m;
  }
  return null;
}

void applyMove(GameState state, int seat, int pieceId, int value, {int? now}) {
  if (state.phase == 'over') throw GameError('The game is over');
  if (state.turn != seat) throw GameError('Not your turn');
  if (state.phase != 'move') throw GameError('Throw the shells first');
  final vi = state.pending.indexOf(value);
  if (vi < 0) throw GameError('That throw is not available');
  final move = findMove(state, seat, pieceId, value);
  if (move == null) throw GameError('That piece cannot move $value');

  // A plain move can be taken back for a short while. A capture, or a piece
  // reaching the centre, cannot: other players have already seen and felt it.
  final undoable = move.captures.isEmpty && move.to != finalIndex;
  state.undo = undoable
      ? UndoInfo(seat: seat, at: now ?? DateTime.now().millisecondsSinceEpoch, prev: _snapshot(state))
      : null;

  state.pending.removeAt(vi);
  for (final o in move.captures) {
    state.pieces[o.seat]![o.pieceId] = 0;
    state.captures[seat] = (state.captures[seat] ?? 0) + 1;
  }
  final captured = move.captures;
  state.pieces[seat]![pieceId] = move.to;
  state.moveNo += 1;
  state.lastMove = MoveInfo(
    seat: seat,
    pieceId: pieceId,
    from: move.from,
    to: move.to,
    value: value,
    captured: captured,
    turnNo: state.turnNo,
    n: state.moveNo,
  );

  if (captured.isNotEmpty) {
    final victims = <String>{for (final c in captured) state.nameOf(c.seat)};
    final what = captured.length == 1 ? 'a piece' : '${captured.length} pieces';
    _log(state, seat, 'captured $what of ${victims.join(' & ')}');
    if (state.options.captureBonus) state.extraThrows += 1;
  } else {
    _log(state, seat, 'moved $value');
  }

  if (move.to == finalIndex) {
    _log(state, seat, 'brought a piece home (${finishedCount(state, seat)}/${state.options.pieces})');
    if (sideFinished(state, seat)) {
      final seats = sideSeats(state, seat);
      state.winner = Winner(team: teamOf(state, seat), seats: seats, names: [for (final s in seats) state.nameOf(s)]);
      _log(state, seat, 'wins the game!');
      state.phase = 'over';
      state.pending = [];
      return;
    }
  }
  _settle(state);
}

// Everything a move can change, copied so the move can be taken back.
Map<String, Object?> _snapshot(GameState state) => {
  'pieces': {
    for (final e in state.pieces.entries) e.key: [...e.value],
  },
  'captures': {...state.captures},
  'turn': state.turn,
  'phase': state.phase,
  'pending': [...state.pending],
  'extraThrows': state.extraThrows,
  'turnNo': state.turnNo,
  'moveNo': state.moveNo,
  'lastMove': state.lastMove,
  'log': [...state.log],
};

bool canUndo(GameState state, int seat, {int? now}) {
  final u = state.undo;
  if (u == null || state.phase == 'over' || u.seat != seat) return false;
  return (now ?? DateTime.now().millisecondsSinceEpoch) - u.at <= undoWindowMs;
}

/// Takes back the last move: the piece returns and its player chooses again
/// with the same throw.
void undoMove(GameState state, int seat, {int? now}) {
  final u = state.undo;
  final prev = u?.prev;
  if (u == null || prev == null || state.phase == 'over') throw GameError('There is no move to take back');
  if (u.seat != seat) throw GameError('Only the player who moved can take it back');
  if ((now ?? DateTime.now().millisecondsSinceEpoch) - u.at > undoWindowMs) {
    throw GameError('It is too late to take that move back');
  }
  state.pieces = prev['pieces'] as Map<int, List<int>>;
  state.captures = prev['captures'] as Map<int, int>;
  state.turn = prev['turn'] as int;
  state.phase = prev['phase'] as String;
  state.pending = prev['pending'] as List<int>;
  state.extraThrows = prev['extraThrows'] as int;
  state.turnNo = prev['turnNo'] as int;
  state.moveNo = prev['moveNo'] as int;
  state.lastMove = prev['lastMove'] as MoveInfo?;
  state.log = prev['log'] as List<LogEntry>;
  state.undo = null;
  state.undoNo += 1;
  _log(state, seat, 'took back the move');
}

/// Used when the player to move has gone away.
void skipTurn(GameState state) {
  if (state.phase == 'over') return;
  state.undo = null;
  _log(state, state.turn, 'was away — turn skipped');
  _advanceTurn(state);
}
