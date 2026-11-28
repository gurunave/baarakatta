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
  bool selectedEnter = false; // bringing coins in is chosen, rather than a coin on the board
  bool throwing = false;
  int _lastMoveNo = 0;
  int _lastThrowNo = 0;
  int _lastUndoNo = 0;
  int _undoSeenAt = 0;
  bool _undoOpen = false; // the Take back button is on offer
  Timer? _undoTimer;
  bool _wasMyTurn = false;
  String? _lastThrowerSpoken;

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
    return passAndPlay || g.thrower == you;
  }

  /// Whether the player to throw has thrown their own 1 yet.
  bool get throwerHasStarted => game?.opened.contains(game?.thrower) ?? false;

  /// The name to show for the team at [seat]: its player's name when it has
  /// one player, otherwise "Team 2".
  String nameOf(int seat) {
    final g = game;
    final team = g?.teams[seat];
    if (g == null || team == null) return '';
    if (team.members.length == 1) return team.members.first.name;
    return tr('teamN', [g.seats.indexOf(seat) + 1]);
  }

  /// The name of the player whose throw it is.
  String get throwerName => game?.throwerName ?? '';

  String get winnerNames => (game?.winner?.names ?? const <String>[]).join(tr('and'));

  /// Quarter turns that put the local player's home at the bottom of the screen.
  int get rotation => passAndPlay ? 0 : (mySeat ?? 0);

  /// Whether a coin can be moved now: in the move phase, or before throwing
  /// again when a throw that earned another is still in hand.
  bool get canMove {
    final g = game;
    return g != null && isMyTurn && (g.phase == 'move' || g.phase == 'throw') && g.pending.isNotEmpty;
  }

  /// The legal moves for the selected throw.
  List<Move> get _moves {
    final g = game;
    final seat = mySeat;
    final value = selectedValue;
    if (g == null || seat == null || value == null || !canMove) return const [];
    return movesFor(g, seat, value);
  }

  /// Cells holding a coin that can use the selected throw.
  Set<Cell> get movableCells {
    final seat = mySeat;
    if (seat == null) return const {};
    return {
      for (final m in _moves)
        if (!m.entering) cellOf(seat, m.from),
    };
  }

  /// The move that brings coins in with the selected throw, if there is one.
  Move? get enterMove {
    for (final m in _moves) {
      if (m.entering) return m;
    }
    return null;
  }

  /// What the Move button would play: the coin tapped, or bringing coins in.
  Move? get selectedMove {
    final seat = mySeat;
    if (seat == null) return null;
    if (selectedEnter) return enterMove;
    final from = selectedFrom;
    if (from == null) return null;
    for (final m in _moves) {
      if (!m.entering && cellOf(seat, m.from) == from) return m;
    }
    return null;
  }

  /// Whether the Take back button should be showing.
  bool get canTakeBack {
    final g = game;
    final u = g?.undo;
    if (g == null || u == null || !_undoOpen || g.phase == 'over') return false;
    return passAndPlay || u.by == you;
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

  /// Pass-and-play: everyone shares this device.
  void startLocal(GameOptions options) {
    _startOnDevice(
      solo: false,
      options: options,
      players: [
        for (var i = 0; i < options.maxPlayers; i++) Member(id: 'p$i', name: tr('playerName', [i + 1])),
      ],
    );
  }

  /// One person against [computers] computer players, each a team of one.
  void startSolo(int computers) {
    final name = savedName.trim().isEmpty ? tr('youName') : savedName.trim();
    _startOnDevice(
      solo: true,
      options: GameOptions(teams: computers + 1),
      bots: {for (var i = 1; i <= computers; i++) 'p$i'},
      players: [
        Member(id: 'p0', name: name),
        for (var i = 1; i <= computers; i++)
          Member(id: 'p$i', name: computers == 1 ? tr('computer') : tr('computerName', [i])),
      ],
    );
  }

  void _startOnDevice({
    required bool solo,
    required GameOptions options,
    required List<Member> players,
    Set<String> bots = const {},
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
    selectedEnter = false;
    _ensureSelection();
    sound.play('tap');
    notifyListeners();
  }

  /// Chooses bringing coins in, rather than a coin on the board.
  void selectEnter() {
    if (enterMove == null) return;
    selectedEnter = true;
    selectedFrom = null;
    sound.play('tap');
    notifyListeners();
  }

  /// Plays the selected move. The big Move button calls this.
  void confirmMove() {
    final m = selectedMove;
    if (m == null) return;
    _play(m);
  }

  void _play(Move m) {
    selectedFrom = null;
    selectedEnter = false;
    _transport?.send({'t': 'move', 'pieceId': m.pieceId, 'value': m.value});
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
    final seat = mySeat;
    final moves = _moves;
    if (seat == null || moves.isEmpty) return;
    final chosen = selectedMove;
    // Tapping the square the selected move leads to plays it.
    if (chosen != null && chosen.cell == cell && !(chosen.entering && movableCells.contains(cell))) {
      return _play(chosen);
    }
    // Tapping a coin that can move selects it; anything else changes nothing,
    // so a stray tap never loses the selection.
    if (movableCells.contains(cell) && selectedFrom != cell) {
      selectedFrom = cell;
      selectedEnter = false;
      sound.play('tap');
      notifyListeners();
    }
  }

  void _ensureSelection() {
    final g = game;
    final seat = mySeat;
    if (g == null || seat == null || !canMove) {
      selectedValue = null;
      selectedFrom = null;
      selectedEnter = false;
      return;
    }
    final usable = usableValues(g, seat);
    if (!usable.contains(selectedValue)) {
      selectedValue = usable.isEmpty ? null : usable.first;
      selectedFrom = null;
      selectedEnter = false;
    }
    final cells = movableCells;
    final enter = enterMove;
    if (!cells.contains(selectedFrom)) selectedFrom = null;
    if (enter == null) selectedEnter = false;
    // With only one thing that can be done there is nothing to choose.
    if (selectedFrom == null && !selectedEnter) {
      if (cells.isEmpty && enter != null) {
        selectedEnter = true;
      } else if (cells.length == 1 && enter == null) {
        selectedFrom = cells.first;
      }
    }
  }

  void _resetTracking() {
    _lastMoveNo = 0;
    _lastThrowNo = 0;
    _lastUndoNo = 0;
    _undoSeenAt = 0;
    _undoOpen = false;
    _undoTimer?.cancel();
    _wasMyTurn = false;
    _lastThrowerSpoken = null;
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
    selectedEnter = false;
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
        final who = game.nameOfMember(t.by) ?? nameOf(t.seat);
        final mine = !passAndPlay && t.by == you;
        // Everyone's throws are read out except your own, which you just watched.
        if (!mine) _say(tr('sayThrew', [who, t.value]));
        final last = game.log.isEmpty ? '' : game.log.last.text;
        if (last.contains('three times')) toast(tr('turnCancelled', [who, t.value]), bad: true);
      }
    }
    if (t == null) _lastThrowNo = 0;

    final m = game.lastMove;
    final moved = m != null && m.n > _lastMoveNo; // a move taken back lowers n: nothing new to announce
    _lastMoveNo = m?.n ?? 0;
    if (moved && prev != null) _announceMove(game, m);

    if (game.undoNo > _lastUndoNo && prev != null) {
      final who = prev.undo?.by;
      if (who != null && (passAndPlay || who != you)) toast(tr('tookBack', [game.nameOfMember(who) ?? '']));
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
      if (prev != null && game.thrower != _lastThrowerSpoken && game.phase == 'throw' && game.pending.isEmpty) {
        _say(tr('sayNameTurn', [game.throwerName]));
      }
      _lastThrowerSpoken = game.thrower;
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
    final who = game.nameOfMember(m.by) ?? nameOf(m.seat);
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
