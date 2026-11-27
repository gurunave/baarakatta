// App state: which screen is showing, the room and game, and the current
// selection. Screens listen to this and send actions through it.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'game/board.dart';
import 'game/rules.dart';
import 'net/transport.dart';
import 'net/voice.dart';
import 'sound.dart';
import 'update.dart';

enum AppScreen { lobby, room, game }

class Toast {
  final String text;
  final bool bad;
  const Toast(this.text, {this.bad = false});
}

class GameController extends ChangeNotifier implements TransportListener {
  static const _kToken = 'bk.token';
  static const _kName = 'bk.name';
  static const _kSound = 'bk.sound';

  /// Sound effects; tests pass [NoSound].
  final SoundPlayer sound;

  /// Builds the voice chat the first time a player asks for it.
  final VoiceChat Function() _voiceFactory;
  VoiceChat? _voice;

  /// Looks for newer versions of the app; tests pass [NoUpdater].
  final Updater updater;

  GameController({SoundPlayer? sound, VoiceChat Function()? voice, Updater? updater})
    : sound = sound ?? AssetSoundPlayer(),
      _voiceFactory = voice ?? WebRtcVoiceChat.new,
      updater = updater ?? GitHubUpdater();

  SharedPreferences? _prefs;
  Transport? _transport;
  final _toasts = StreamController<Toast>.broadcast();

  AppScreen screen = AppScreen.lobby;
  bool local = false;
  bool connected = false;
  bool busy = false; // an online create/join is in flight
  String? _token;
  String? you;
  String savedName = '';
  RoomView? room;
  GameState? game;
  int? selectedValue;
  Cell? selectedFrom;
  bool throwing = false;
  int _lastMoveNo = 0;
  int _lastThrowNo = 0;
  bool _wasMyTurn = false;

  Stream<Toast> get toasts => _toasts.stream;

  @override
  String? get token => _token;

  Future<void> init() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      _token = _prefs!.getString(_kToken);
      savedName = _prefs!.getString(_kName) ?? '';
      sound.enabled = _prefs!.getBool(_kSound) ?? true;
    } catch (_) {
      // Storage is a convenience; the app works without it.
    }
    // Look for a newer version quietly; the lobby shows a banner if there is one.
    if (updater.supported) unawaited(checkForUpdate(silent: true));
    // Pick up a game we were in when the app was last closed.
    if (_token != null) _ensureOnline();
    notifyListeners();
  }

  void toast(String text, {bool bad = false}) => _toasts.add(Toast(text, bad: bad));

  // ---- derived state

  bool get isHost => local || (room != null && room!.hostId == you);

  int? get mySeat {
    final g = game;
    if (g == null) return null;
    if (local) return g.turn;
    for (final p in room?.players ?? const <RoomPlayer>[]) {
      if (p.id == you) return p.seat;
    }
    return null;
  }

  bool get isMyTurn {
    final g = game;
    if (g == null || g.phase == 'over') return false;
    return local || g.turn == mySeat;
  }

  /// Quarter turns that put the local player's home at the bottom of the screen.
  int get rotation => local ? 0 : (mySeat ?? 0);

  /// Cells holding a piece that can use the selected throw.
  Set<Cell> get movableCells {
    final g = game;
    final seat = mySeat;
    final value = selectedValue;
    if (g == null || seat == null || value == null || !isMyTurn || g.phase != 'move') {
      return const {};
    }
    return {for (final m in movesFor(g, seat, value)) cellOf(seat, m.from)};
  }

  // ---- updates

  String appVersion = '';
  UpdateInfo? update;
  bool checkingUpdate = false;

  /// With [silent], failures and "already up to date" say nothing.
  Future<void> checkForUpdate({bool silent = false}) async {
    if (checkingUpdate) return;
    checkingUpdate = true;
    notifyListeners();
    try {
      appVersion = await updater.currentVersion();
      update = await updater.check();
      if (!silent && update == null) toast('You have the newest version');
    } catch (_) {
      if (!silent) toast('Could not check for updates. Is the internet on?', bad: true);
    }
    checkingUpdate = false;
    notifyListeners();
  }

  Future<void> installUpdate() async {
    final u = update;
    if (u == null) return;
    var ok = false;
    try {
      ok = await updater.open(u);
    } catch (_) {}
    if (!ok) toast('Could not open the download', bad: true);
  }

  // ---- sound and voice

  bool get soundOn => sound.enabled;

  void toggleSound() {
    sound.enabled = !sound.enabled;
    _prefs?.setBool(_kSound, sound.enabled);
    if (sound.enabled) sound.play('tap');
    notifyListeners();
  }

  VoiceChat? get voice => _voice;
  VoiceStatus get voiceStatus => _voice?.status ?? VoiceStatus.off;
  bool get canUseVoice => !local && room != null && you != null;

  Future<void> joinVoice() async {
    final r = room;
    final me = you;
    if (local || r == null || me == null) return;
    final v = _voice ??= _voiceFactory()..addListener(_voiceChanged);
    await v.join(r.code, me);
    final err = v.error;
    if (err != null) toast(err, bad: true);
  }

  void leaveVoice() => _voice?.leave();
  void toggleMute() => _voice?.toggleMute();

  int _voicePeers = 0;
  void _voiceChanged() {
    final n = _voice?.connectedPeers.length ?? 0;
    if (n > _voicePeers) sound.play('join');
    _voicePeers = n;
    notifyListeners();
  }

  // ---- actions from the UI

  void rememberName(String name) {
    savedName = name;
    _prefs?.setString(_kName, name);
  }

  Transport _ensureOnline() {
    final t = _transport;
    if (t is SupabaseTransport) return t;
    t?.close();
    local = false;
    return _transport = SupabaseTransport(this);
  }

  void createRoom(String name, GameOptions options) {
    rememberName(name);
    busy = true;
    notifyListeners();
    _ensureOnline().send({'t': 'create', 'name': name, 'options': options.toJson()});
  }

  void joinRoom(String name, String code) {
    rememberName(name);
    busy = true;
    notifyListeners();
    _ensureOnline().send({'t': 'join', 'name': name, 'code': code});
  }

  void startLocal(int players, GameOptions options) {
    _transport?.close();
    local = true;
    game = null;
    room = null;
    _lastMoveNo = 0;
    _lastThrowNo = 0;
    connected = true;
    _transport = LocalTransport(this, playerCount: players, options: options);
  }

  void startGame() => _transport?.send({'t': 'start'});
  void rematch() => _transport?.send({'t': 'rematch'});
  void refresh() => _transport?.refresh();

  void leave() {
    final t = _transport;
    if (t == null) return _toLobby();
    t.send({'t': 'leave'});
  }

  void throwShells() {
    final g = game;
    if (g == null || !isMyTurn || g.phase != 'throw' || throwing) return;
    throwing = true;
    notifyListeners();
    _transport?.send({'t': 'throw'});
  }

  void selectValue(int value) {
    selectedValue = value;
    selectedFrom = null;
    _ensureSelection();
    sound.play('tap');
    notifyListeners();
  }

  /// Moves the selected piece. The big Move button calls this.
  void confirmMove() {
    final g = game;
    final seat = mySeat;
    final value = selectedValue;
    final from = selectedFrom;
    if (g == null || seat == null || value == null || from == null || !isMyTurn || g.phase != 'move') {
      return;
    }
    final candidates = [
      for (final m in movesFor(g, seat, value))
        if (cellOf(seat, m.from) == from) m,
    ];
    if (candidates.isEmpty) return;
    selectedFrom = null;
    _transport?.send({'t': 'move', 'pieceId': candidates.first.pieceId, 'value': value});
    notifyListeners();
  }

  void tapCell(Cell cell) {
    final g = game;
    final seat = mySeat;
    final value = selectedValue;
    if (g == null || seat == null || value == null || !isMyTurn || g.phase != 'move') {
      return;
    }
    final moves = movesFor(g, seat, value);
    final from = selectedFrom;
    if (from != null) {
      final candidates = [
        for (final m in moves)
          if (cellOf(seat, m.from) == from && m.cell == cell) m,
      ];
      if (candidates.isNotEmpty) {
        final m = candidates.firstWhere((x) => x.capture, orElse: () => candidates.first);
        selectedFrom = null;
        _transport?.send({'t': 'move', 'pieceId': m.pieceId, 'value': value});
        notifyListeners();
        return;
      }
    }
    // Tapping a piece that can move selects it; anything else changes nothing,
    // so a stray tap never loses the selection.
    if (moves.any((m) => cellOf(seat, m.from) == cell) && from != cell) {
      selectedFrom = cell;
      sound.play('tap');
      notifyListeners();
    }
  }

  void _ensureSelection() {
    final g = game;
    final seat = mySeat;
    if (g == null || seat == null || !isMyTurn || g.phase != 'move') {
      selectedValue = null;
      selectedFrom = null;
      return;
    }
    final usable = usableValues(g, seat);
    if (!usable.contains(selectedValue)) {
      selectedValue = usable.isEmpty ? null : usable.first;
      selectedFrom = null;
    }
    final value = selectedValue;
    if (value == null) return;
    final sources = {for (final m in movesFor(g, seat, value)) cellOf(seat, m.from)};
    if (!sources.contains(selectedFrom)) selectedFrom = null;
    // With only one piece able to move there is nothing to choose.
    if (selectedFrom == null && sources.length == 1) {
      selectedFrom = sources.first;
    }
  }

  void _toLobby() {
    _transport?.close();
    _transport = null;
    local = false;
    room = null;
    game = null;
    you = null;
    selectedValue = null;
    selectedFrom = null;
    throwing = false;
    busy = false;
    _lastMoveNo = 0;
    _lastThrowNo = 0;
    _wasMyTurn = false;
    connected = false;
    _voice?.leave();
    _setToken(null);
    screen = AppScreen.lobby;
    notifyListeners();
  }

  void _setToken(String? value) {
    _token = value;
    if (value == null) {
      _prefs?.remove(_kToken);
    } else {
      _prefs?.setString(_kToken, value);
    }
  }

  // ---- TransportListener

  @override
  void onWelcome(String? token, String? playerId) {
    if (token != null) {
      _setToken(token);
      you = playerId;
    } else if (_token != null) {
      // Our old token is no longer valid.
      _setToken(null);
      you = null;
      busy = false;
      if (screen != AppScreen.lobby) screen = AppScreen.lobby;
    }
    notifyListeners();
  }

  @override
  void onRoom(RoomView room, String? you) {
    final before = this.room;
    if (before != null && before.code == room.code && room.players.length > before.players.length) {
      sound.play('join');
    }
    this.room = room;
    if (you != null) this.you = you;
    busy = false;
    if (room.status == 'lobby') {
      game = null;
      _lastMoveNo = 0;
      _lastThrowNo = 0;
      _wasMyTurn = false;
      screen = AppScreen.room;
    } else {
      screen = AppScreen.game;
    }
    notifyListeners();
  }

  @override
  void onState(GameState game) {
    final prev = this.game;
    this.game = game;
    throwing = false;

    final t = game.lastThrow;
    if (t != null && t.n != _lastThrowNo) {
      _lastThrowNo = t.n;
      if (prev != null) sound.play('throw');
    }
    if (t == null) _lastThrowNo = 0;

    final m = game.lastMove;
    if (m != null && m.n != _lastMoveNo) {
      _lastMoveNo = m.n;
      if (prev != null) _announceMove(game, m);
    }
    if (m == null) _lastMoveNo = 0;

    if (prev != null && prev.winner == null && game.winner != null) {
      sound.play('win');
    }

    if (!game.pending.contains(selectedValue)) selectedValue = null;
    _ensureSelection();
    screen = AppScreen.game;

    // Online, a bell and a buzz tell a player who looked away that it is their go.
    final mine = !local && isMyTurn;
    if (mine && !_wasMyTurn && prev != null) {
      sound.play('turn');
      HapticFeedback.mediumImpact();
    }
    _wasMyTurn = mine;
    notifyListeners();
  }

  void _announceMove(GameState game, MoveInfo m) {
    if (m.captured.isEmpty) {
      sound.play(m.to == finalIndex ? 'home' : 'move');
      return;
    }
    sound.play('capture');
    HapticFeedback.heavyImpact();
    final who = game.nameOf(m.seat);
    if (local) {
      toast('$who captured a piece');
    } else if (m.captured.any((c) => c.seat == mySeat)) {
      toast('$who captured your piece!', bad: true);
    } else if (m.seat == mySeat) {
      toast('Captured!');
    } else {
      toast('$who captured a piece');
    }
  }

  @override
  void onLeft() => _toLobby();

  @override
  void onError(String message) {
    busy = false;
    throwing = false;
    toast(message, bad: true);
    notifyListeners();
  }

  @override
  void onConnected(bool connected) {
    if (this.connected == connected) return;
    this.connected = connected;
    notifyListeners();
  }

  @override
  void dispose() {
    _transport?.close();
    _voice?.removeListener(_voiceChanged);
    _voice?.dispose();
    sound.dispose();
    _toasts.close();
    super.dispose();
  }
}
