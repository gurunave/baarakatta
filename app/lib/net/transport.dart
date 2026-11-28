// The two ways a game can be driven: a room on the Supabase backend, or a
// whole game held in memory for pass-and-play. Both speak the same small
// message vocabulary as the web client ({t: 'throw'}, {t: 'move', ...}).

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase/supabase.dart';

import '../config.dart' as config;
import '../game/bot.dart';
import '../game/rules.dart';

class RoomPlayer {
  final String id;
  final String name;
  final int? seat;
  final bool connected;
  const RoomPlayer({required this.id, required this.name, required this.seat, required this.connected});
}

class RoomView {
  final String code;
  final String status; // 'lobby' | 'playing' | 'over'
  final GameOptions options;
  final String? hostId;
  final List<RoomPlayer> players;
  const RoomView({
    required this.code,
    required this.status,
    required this.options,
    required this.hostId,
    required this.players,
  });
}

/// What a transport reports back. The controller implements this.
abstract class TransportListener {
  String? get token;
  void onWelcome(String? token, String? playerId);
  void onRoom(RoomView room, String? you);
  void onState(GameState game);
  void onLeft();
  void onError(String message);
  void onConnected(bool connected);
}

abstract class Transport {
  void send(Map<String, dynamic> msg);
  void refresh() {}
  void close();
}

/// A player unseen for this long is shown as away (the server uses the same figure).
const int awayMs = 40000;

/// Runs a whole game on this device: pass-and-play, or against the computer.
class LocalTransport extends Transport {
  final TransportListener listener;
  final GameOptions options;

  /// In joining order; they are dealt round the teams.
  final List<Member> players;

  /// Ids of the players the computer plays. Empty for pass-and-play.
  final Set<String> bots;
  late GameState game;
  Timer? _botTimer;
  bool _closed = false;

  LocalTransport(this.listener, {required this.players, required this.options, this.bots = const {}}) {
    _start();
  }

  void _start() {
    game = createGame(options, players);
    _emit();
  }

  void _emit() {
    listener.onRoom(
      RoomView(
        code: 'LOCAL',
        status: game.phase == 'over' ? 'over' : 'playing',
        options: options,
        hostId: players.first.id,
        players: [
          for (final p in players) RoomPlayer(id: p.id, name: p.name, seat: seatOfPlayer(game, p.id), connected: true),
        ],
      ),
      players.first.id,
    );
    listener.onState(game);
    _scheduleBot();
  }

  // The computer plays at a pace a person can follow, and waits a little
  // longer while the person may still want to take their last move back.
  void _scheduleBot() {
    _botTimer?.cancel();
    if (_closed || game.phase == 'over' || !bots.contains(game.thrower)) return;
    final humanMayUndo = game.undo != null && !bots.contains(game.undo!.by);
    final wait = humanMayUndo ? 3500 : (game.phase == 'throw' ? 1200 : 1500);
    _botTimer = Timer(Duration(milliseconds: wait), _botAct);
  }

  void _botAct() {
    if (_closed || game.phase == 'over' || !bots.contains(game.thrower)) return;
    final seat = game.turn;
    try {
      if (botShouldThrow(game, seat)) {
        doThrow(game, game.thrower, randomShells());
      } else {
        final move = chooseBotMove(game, seat);
        if (move == null) return;
        applyMove(game, game.thrower, move.pieceId, move.value);
        game.undo = null; // the computer never takes a move back
      }
    } on GameError {
      return;
    }
    _emit();
  }

  @override
  void send(Map<String, dynamic> msg) {
    try {
      switch (msg['t']) {
        case 'throw':
          if (bots.contains(game.thrower)) return;
          doThrow(game, game.thrower, randomShells());
        case 'move':
          if (bots.contains(game.thrower)) return;
          applyMove(game, game.thrower, msg['pieceId'] as int, msg['value'] as int);
        case 'undo':
          final u = game.undo;
          if (u == null) throw GameError('There is no move to take back');
          undoMove(game, u.by);
        case 'rematch':
          return _start();
        case 'leave':
          return listener.onLeft();
        default:
          return;
      }
      _emit();
    } on GameError catch (e) {
      listener.onError(e.message);
    }
  }

  @override
  void close() {
    _closed = true;
    _botTimer?.cancel();
  }
}

/// Sends actions to the Supabase Edge Function and watches the room row over Realtime.
class SupabaseTransport extends Transport {
  final TransportListener listener;
  final http.Client _http = http.Client();
  late final SupabaseClient _sb = SupabaseClient(config.supabaseUrl, config.supabaseAnonKey);
  RealtimeChannel? _channel;
  String? _code;
  String? _playerId;
  bool _closed = false;
  Future<void> _busy = Future.value();
  Timer? _heartbeat;

  SupabaseTransport(this.listener) {
    if (listener.token != null) send({'t': 'hello'});
    _heartbeat = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_code != null) send({'t': 'ping'});
    });
  }

  // Requests are serialised so a fast double-tap cannot race the server.
  @override
  void send(Map<String, dynamic> msg) {
    _busy = _busy.then((_) => _request(msg)).catchError((_) {});
  }

  @override
  void refresh() => send({'t': 'get'});

  Future<void> _request(Map<String, dynamic> msg) async {
    if (_closed) return;
    final silent = msg['t'] == 'ping';
    Map<String, dynamic> res;
    try {
      final r = await _http
          .post(
            Uri.parse(config.functionUrl),
            headers: {
              'Content-Type': 'application/json',
              'apikey': config.supabaseAnonKey,
              'Authorization': 'Bearer ${config.supabaseAnonKey}',
            },
            body: jsonEncode({...msg, 'token': listener.token}),
          )
          .timeout(const Duration(seconds: 20));
      res = Map<String, dynamic>.from(jsonDecode(utf8.decode(r.bodyBytes)) as Map);
    } catch (_) {
      if (_closed) return;
      if (!silent) listener.onError('Network error, please try again');
      listener.onConnected(false);
      return;
    }
    if (_closed) return;
    listener.onConnected(true);
    _handle(res, msg);
  }

  void _handle(Map<String, dynamic> res, Map<String, dynamic> msg) {
    if (res['error'] != null) {
      listener.onError('${res['error']}');
      if (msg['t'] != 'ping' && msg['t'] != 'get') refresh();
      return;
    }
    if (res['left'] == true) {
      _unsubscribe();
      listener.onLeft();
      return;
    }
    if (res.containsKey('token')) {
      _playerId = res['playerId'] as String?;
      listener.onWelcome(res['token'] as String?, _playerId);
      if (res['token'] == null) return;
    }
    final room = res['room'];
    if (room is Map) {
      final view = _roomFromFunction(Map<String, dynamic>.from(room));
      if (view.code != _code) _subscribe(view.code);
      listener.onRoom(view, _playerId);
    }
    final game = res['game'];
    if (game is Map) {
      listener.onState(GameState.fromJson(Map<String, dynamic>.from(game)));
    }
  }

  RoomView _roomFromFunction(Map<String, dynamic> j) => RoomView(
    code: '${j['code']}',
    status: '${j['status']}',
    options: GameOptions.fromJson(Map<String, dynamic>.from(j['options'] as Map? ?? const {})),
    hostId: j['hostId'] as String?,
    players: [
      for (final p in (j['players'] as List? ?? const []))
        RoomPlayer(
          id: '${(p as Map)['id']}',
          name: '${p['name']}',
          seat: (p['seat'] as num?)?.toInt(),
          connected: p['connected'] != false,
        ),
    ],
  );

  void _subscribe(String code) {
    _unsubscribe();
    _code = code;
    _channel = _sb
        .channel('room:$code')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'rooms',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'code', value: code),
          callback: (payload) {
            if (_closed) return;
            if (payload.eventType == PostgresChangeEvent.delete) {
              _unsubscribe();
              listener.onLeft();
              return;
            }
            _onRow(payload.newRecord);
          },
        )
        .subscribe((status, error) {
          if (_closed) return;
          listener.onConnected(status == RealtimeSubscribeStatus.subscribed);
          if (status == RealtimeSubscribeStatus.subscribed) refresh();
        });
  }

  // The raw row carries last_seen stamps rather than a connected flag.
  void _onRow(Map<String, dynamic> row) {
    if (row['code'] == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final players = [
      for (final p in (row['players'] as List? ?? const []))
        RoomPlayer(
          id: '${(p as Map)['id']}',
          name: '${p['name']}',
          seat: (p['seat'] as num?)?.toInt(),
          connected: now - ((p['last_seen'] as num?)?.toInt() ?? 0) < awayMs,
        ),
    ];
    if (!players.any((p) => p.id == _playerId)) {
      return; // we are no longer in this room
    }
    listener.onRoom(
      RoomView(
        code: '${row['code']}',
        status: '${row['status']}',
        options: GameOptions.fromJson(Map<String, dynamic>.from(row['options'] as Map? ?? const {})),
        hostId: row['host_id'] as String?,
        players: players,
      ),
      _playerId,
    );
    final state = row['state'];
    if (state is Map) {
      listener.onState(GameState.fromJson(Map<String, dynamic>.from(state)));
    }
  }

  void _unsubscribe() {
    final ch = _channel;
    _channel = null;
    _code = null;
    if (ch != null) unawaited(_sb.removeChannel(ch));
  }

  @override
  void close() {
    _closed = true;
    _heartbeat?.cancel();
    _unsubscribe();
    _http.close();
    unawaited(_sb.dispose());
  }
}
