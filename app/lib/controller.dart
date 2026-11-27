// App state: which screen is showing, the room and game, and the current
// selection. Screens listen to this and send actions through it.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart' as config;
import 'device.dart';
import 'game/board.dart';
import 'game/rules.dart';
import 'l10n.dart';
import 'net/transport.dart';
import 'net/voice.dart';
import 'sound.dart';
import 'speech.dart';
import 'update.dart';

enum AppScreen { lobby, room, game }

class Toast {
  final String text;
  final bool bad;
  const Toast(this.text, {this.bad = false});
}

/// How long the Take back button stays on screen after a move. The rules allow
/// a little longer, so a press at the last moment still counts.
const takeBackSeconds = 6;

class GameController extends ChangeNotifier implements TransportListener {
  static const _kToken = 'bk.token';
  static const _kName = 'bk.name';
  static const _kSound = 'bk.sound';
  static const _kSpeech = 'bk.speech';
  static const _kLang = 'bk.lang';

  /// Sound effects; tests pass [NoSound].
  final SoundPlayer sound;

  /// Spoken announcements; tests pass [NoSpeech].
  final Speaker speaker;

  /// Screen wake lock and the share sheet; tests pass [FakeDevice].
  final Device device;

  /// Builds the voice chat the first time a player asks for it.
  final VoiceChat Function() _voiceFactory;
  VoiceChat? _voice;

  /// Looks for newer versions of the app; tests pass [NoUpdater].
  final Updater updater;

  GameController({SoundPlayer? sound, Speaker? speaker, Device? device, VoiceChat Function()? voice, Updater? updater})
    : sound = sound ?? AssetSoundPlayer(),
      speaker = speaker ?? TtsSpeaker(),
      device = device ?? RealDevice(),
      _voiceFactory = voice ?? WebRtcVoiceChat.new,
      updater = updater ?? GitHubUpdater();

  SharedPreferences? _prefs;
  Transport? _transport;
  final _toasts = StreamController<Toast>.broadcast();

  AppScreen _screen = AppScreen.lobby;
  bool local = false; // the game runs on this device, not on the server
  bool solo = false; // ...and the other players are the computer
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
  int _lastUndoNo = 0;
  int _undoSeenAt = 0;
  bool _undoOpen = false; // the Take back button is on offer
  Timer? _undoTimer;
  bool _wasMyTurn = false;
  int? _lastTurnSpoken;

  Stream<Toast> get toasts => _toasts.stream;

  @override
  String? get token => _token;

  AppScreen get screen => _screen;
  set screen(AppScreen value) {
    if (_screen == value) return;
    _screen = value;
    // Nobody touches the screen while waiting for the others to play.
    device.keepAwake(value == AppScreen.game);
  }

  Future<void> init() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      _token = _prefs!.getString(_kToken);
      savedName = _prefs!.getString(_kName) ?? '';
      sound.enabled = _prefs!.getBool(_kSound) ?? true;
      speaker.enabled = _prefs!.getBool(_kSpeech) ?? true;
    } catch (_) {
      // Storage is a convenience; the app works without it.
    }
    // Start in the phone's language when it is one of ours.
    final saved = _prefs?.getString(_kLang);
    currentLang = Lang.fromCode(saved ?? PlatformDispatcher.instance.locale.languageCode);
    // Look for a newer version quietly; the lobby shows a banner if there is one.
    if (updater.supported) unawaited(checkForUpdate(silent: true));
    // Pick up a game we were in when the app was last closed.
    if (_token != null) _ensureOnline();
    notifyListeners();
  }

  void toast(String text, {bool bad = false}) => _toasts.add(Toast(text, bad: bad));

  // ---- derived state

  /// Several people sharing this device, each taking their own turn on it.
  bool get passAndPlay => local && !solo;

  bool get isHost => local || (room != null && room!.hostId == you);

  int? get mySeat {
    final g = game;
    if (g == null) return null;
    if (passAndPlay) return g.turn;
    for (final p in room?.players ?? const <RoomPlayer>[]) {
      if (p.id == you) return p.seat;
    }
    return null;
  }

  bool get isMyTurn {
    final g = game;
    if (g == null || g.phase == 'over') return false;
    return passAndPlay || g.turn == mySeat;
  }

  /// The name to show for [seat]. Games on this device use stock names
  /// ("Player 2", "Computer"), which follow the chosen language.
  String nameOf(int seat) {
    final g = game;
    if (g == null) return '';
    if (!local) return g.nameOf(seat);
    final i = g.seats.indexOf(seat);
    if (passAndPlay) return tr('playerName', [i + 1]);
    if (seat == mySeat) return savedName.trim().isEmpty ? tr('youName') : savedName.trim();
    return g.seats.length == 2 ? tr('computer') : tr('computerName', [i]);
  }

  String get winnerNames => [for (final s in game?.winner?.seats ?? const <int>[]) nameOf(s)].join(tr('and'));

  /// Quarter turns that put the local player's home at the bottom of the screen.
  int get rotation => passAndPlay ? 0 : (mySeat ?? 0);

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

  /// Whether the Take back button should be showing.
  bool get canTakeBack {
    final g = game;
    final u = g?.undo;
    if (g == null || u == null || !_undoOpen || g.phase == 'over') return false;
    return passAndPlay || u.seat == mySeat;
  }

  /// Identifies the move the Take back button belongs to, so its countdown restarts per move.
  int get takeBackKey => game?.undo?.at ?? 0;

  // ---- language, sound and speech

  Lang get lang => currentLang;

  void setLang(Lang value) {
    if (currentLang == value) return;
    currentLang = value;
    _prefs?.setString(_kLang, value.name);
    notifyListeners();
  }

  bool get soundOn => sound.enabled;

  void toggleSound() {
    sound.enabled = !sound.enabled;
    _prefs?.setBool(_kSound, sound.enabled);
    if (sound.enabled) sound.play('tap');
    notifyListeners();
  }

  bool get speechOn => speaker.enabled;

  void toggleSpeech() {
    speaker.enabled = !speaker.enabled;
    _prefs?.setBool(_kSpeech, speaker.enabled);
    if (!speaker.enabled) speaker.stop();
    notifyListeners();
  }

  // Not while the voice chat is on: the microphone would pick the speech up
  // and play it to everyone else.
  void _say(String text) {
    if (voiceStatus != VoiceStatus.off) return;
    speaker.say(text, currentLang.speechLocale);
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
      if (!silent && update == null) toast(tr('newestVersion'));
    } catch (_) {
      if (!silent) toast(tr('updateCheckFailed'), bad: true);
    }
    checkingUpdate = false;
    notifyListeners();
  }

  /// On the website: opens the page listing the builds to install.
  Future<void> openDownloadPage() async {
    var ok = false;
    try {
      ok = await updater.openPage();
    } catch (_) {}
    if (!ok) toast(tr('openFailed'), bad: true);
  }

  Future<void> installUpdate() async {
    final u = update;
    if (u == null) return;
    var ok = false;
    try {
      ok = await updater.open(u);
    } catch (_) {}
    if (!ok) toast(tr('openFailed'), bad: true);
  }

  // ---- voice chat

  VoiceChat? get voice => _voice;
  VoiceStatus get voiceStatus => _voice?.status ?? VoiceStatus.off;
  bool get canUseVoice => !local && room != null && you != null;

  Future<void> joinVoice() async {
    final r = room;
    final me = you;
    if (local || r == null || me == null) return;
    speaker.stop();
    final v = _voice ??= _voiceFactory()..addListener(_voiceChanged);
    await v.join(r.code, me);
    final err = v.error;
    if (err != null) toast(tr(err), bad: true);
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

  // ---- invitations

  String get inviteText {
    final code = room?.code ?? '';
    return tr('inviteText', [code, '${config.inviteBaseUrl}?room=$code']);
  }

  /// Opens the share sheet (WhatsApp, SMS…); copies instead where there is none.
  Future<void> shareInvite() async {
    if (device.canShare && await device.share(inviteText)) return;
    await copyInvite();
  }

  Future<void> copyInvite() async {
    await Clipboard.setData(ClipboardData(text: inviteText));
    toast(tr('inviteCopied'));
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
    solo = false;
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

  /// Pass-and-play: [players] people share this device.
  void startLocal(int players, GameOptions options) {
    final seats = seatsFor(players);
    _startOnDevice(
      solo: false,
      options: options,
      players: [
        for (var i = 0; i < seats.length; i++) SeatPlayer(seat: seats[i], id: 'p$i', name: tr('playerName', [i + 1])),
      ],
    );
  }

  /// One person against [computers] computer players.
  void startSolo(int computers, GameOptions options) {
    final seats = seatsFor(computers + 1);
    final name = savedName.trim().isEmpty ? tr('youName') : savedName.trim();
    _startOnDevice(
      solo: true,
      options: options,
      bots: {...seats.skip(1)},
      players: [
        SeatPlayer(seat: seats.first, id: 'p0', name: name),
        for (var i = 1; i < seats.length; i++)
          SeatPlayer(seat: seats[i], id: 'p$i', name: computers == 1 ? tr('computer') : tr('computerName', [i])),
      ],
    );
  }

  void _startOnDevice({
    required bool solo,
    required GameOptions options,
    required List<SeatPlayer> players,
    Set<int> bots = const {},
  }) {
    _transport?.close();
    local = true;
    this.solo = solo;
    game = null;
    room = null;
    _resetTracking();
    connected = true;
    _transport = LocalTransport(this, players: players, options: options, bots: bots);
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

  /// Takes back the move just made, while [canTakeBack].
  void takeBack() {
    if (!canTakeBack) return;
    _undoOpen = false;
    _transport?.send({'t': 'undo'});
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
    if (selectedFrom == null && sources.length == 1) selectedFrom = sources.first;
  }

  void _resetTracking() {
    _lastMoveNo = 0;
    _lastThrowNo = 0;
    _lastUndoNo = 0;
    _undoSeenAt = 0;
    _undoOpen = false;
    _undoTimer?.cancel();
    _wasMyTurn = false;
    _lastTurnSpoken = null;
  }

  void _toLobby() {
    _transport?.close();
    _transport = null;
    local = false;
    solo = false;
    room = null;
    game = null;
    you = null;
    selectedValue = null;
    selectedFrom = null;
    throwing = false;
    busy = false;
    _resetTracking();
    connected = false;
    _voice?.leave();
    speaker.stop();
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
      _resetTracking();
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
      if (prev != null) {
        sound.play('throw');
        // Everyone's throws are read out except your own, which you just watched.
        if (passAndPlay || t.seat != mySeat) _say(tr('sayThrew', [nameOf(t.seat), t.value]));
      }
    }
    if (t == null) _lastThrowNo = 0;

    final m = game.lastMove;
    final moved = m != null && m.n > _lastMoveNo; // a move taken back lowers n: nothing new to announce
    _lastMoveNo = m?.n ?? 0;
    if (moved && prev != null) _announceMove(game, m);

    if (game.undoNo > _lastUndoNo && prev != null) {
      final who = prev.undo?.seat;
      if (who != null && who != mySeat) toast(tr('tookBack', [nameOf(who)]));
      sound.play('tap');
    }
    _lastUndoNo = game.undoNo;
    _trackTakeBack(game);

    if (prev != null && prev.winner == null && game.winner != null) {
      sound.play('win');
      _say(tr('sayWon', [winnerNames]));
    }

    if (!game.pending.contains(selectedValue)) selectedValue = null;
    _ensureSelection();
    screen = AppScreen.game;
    _announceTurn(game, prev);
    notifyListeners();
  }

  // The button is offered for a few seconds from when this device first sees the move.
  void _trackTakeBack(GameState game) {
    final u = game.undo;
    if (u == null) {
      _undoSeenAt = 0;
      _undoOpen = false;
      _undoTimer?.cancel();
      return;
    }
    if (u.at == _undoSeenAt) return;
    _undoSeenAt = u.at;
    _undoOpen = true;
    _undoTimer?.cancel();
    _undoTimer = Timer(const Duration(seconds: takeBackSeconds), () {
      _undoOpen = false;
      notifyListeners();
    });
  }

  // A bell, a buzz and a spoken line tell a player who looked away that it is their go.
  void _announceTurn(GameState game, GameState? prev) {
    if (game.phase == 'over') {
      _wasMyTurn = false;
      return;
    }
    if (passAndPlay) {
      if (prev != null && game.turn != _lastTurnSpoken && game.phase == 'throw' && game.pending.isEmpty) {
        _say(tr('sayNameTurn', [nameOf(game.turn)]));
      }
      _lastTurnSpoken = game.turn;
      return;
    }
    final mine = isMyTurn;
    if (mine && !_wasMyTurn && prev != null) {
      sound.play('turn');
      HapticFeedback.mediumImpact();
      _say(tr('sayYourTurn'));
    }
    _wasMyTurn = mine;
  }

  void _announceMove(GameState game, MoveInfo m) {
    if (m.captured.isEmpty) {
      sound.play(m.to == finalIndex ? 'home' : 'move');
      return;
    }
    sound.play('capture');
    HapticFeedback.heavyImpact();
    final who = nameOf(m.seat);
    if (passAndPlay) {
      toast(tr('capturedOther', [who]));
    } else if (m.captured.any((c) => c.seat == mySeat)) {
      toast(tr('capturedYours', [who]), bad: true);
    } else if (m.seat == mySeat) {
      toast(tr('capturedMine'));
    } else {
      toast(tr('capturedOther', [who]));
    }
  }

  @override
  void onLeft() => _toLobby();

  @override
  void onError(String message) {
    busy = false;
    throwing = false;
    toast(localizeError(message), bad: true);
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
    _undoTimer?.cancel();
    _voice?.removeListener(_voiceChanged);
    _voice?.dispose();
    sound.dispose();
    speaker.stop();
    device.keepAwake(false);
    _toasts.close();
    super.dispose();
  }
}
