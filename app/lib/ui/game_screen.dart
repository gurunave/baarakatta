import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../game/board.dart';
import '../game/rules.dart';
import '../l10n.dart';
import '../net/transport.dart';
import '../net/voice.dart';
import 'board_view.dart';
import 'theme.dart';
import 'voice_bar.dart';

class GameScreen extends StatelessWidget {
  final GameController controller;
  const GameScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final g = c.game!;
    return Stack(
      children: [
        SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth >= 760 && box.maxWidth > box.maxHeight;
              if (wide) {
                // Desktop and landscape: board on the left, everything else beside it.
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ExcludeSemantics(child: BoardView(controller: c)),
                      ),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: math.min(420, box.maxWidth * .42),
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [_Players(c, columns: 1), const SizedBox(height: 14), _Panel(c)],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }
              // Phone: players, the board as large as fits, then the controls.
              final boardSide = math.min(box.maxWidth - 16, math.max(220.0, box.maxHeight * .5));
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8 + hostBadgeInset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Players(c, columns: 2),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: boardSide,
                      child: ExcludeSemantics(child: BoardView(controller: c)),
                    ),
                    const SizedBox(height: 10),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: _Panel(c)),
                  ],
                ),
              );
            },
          ),
        ),
        if (g.phase == 'over' && g.winner != null) _Over(c),
      ],
    );
  }
}

class _Players extends StatelessWidget {
  final GameController c;
  final int columns;
  const _Players(this.c, {required this.columns});

  @override
  Widget build(BuildContext context) {
    final g = c.game!;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 8.0;
        final w = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final seat in g.seats)
              SizedBox(
                width: w,
                child: _PlayerCard(c: c, seat: seat),
              ),
          ],
        );
      },
    );
  }
}

class _PlayerCard extends StatelessWidget {
  final GameController c;
  final int seat;
  const _PlayerCard({required this.c, required this.seat});

  @override
  Widget build(BuildContext context) {
    final g = c.game!;
    final team = g.teams[seat]!;
    final roomPlayers = c.room?.players ?? const <RoomPlayer>[];
    bool connected(String id) => roomPlayers.every((p) => p.id != id || p.connected);
    final away = team.members.every((m) => !connected(m.id));
    final turn = g.turn == seat && g.phase != 'over';
    final mine = !c.passAndPlay && seat == c.mySeat;
    final voice = c.voice;
    final inVoice =
        c.voiceStatus == VoiceStatus.on &&
        team.members.any(
          (m) => m.id == c.you ? !(voice?.muted ?? true) : (voice?.connectedPeers.contains(m.id) ?? false),
        );
    final name = c.nameOf(seat);
    final outside = outsideCount(g, seat);
    final String detail;
    if (away) {
      detail = tr('away');
    } else if (turn && team.members.length > 1) {
      // In a team of several, say whose throw it is.
      detail = tr('throwsNow', [g.throwerName]);
    } else {
      final home = finishedCount(g, seat);
      detail = outside > 0 ? tr('coinsLine', [home, outside]) : tr('homeLine', [home, coinCount]);
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: turn ? const Color(0xFF3A2E1C) : Bk.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: turn ? Bk.gold : Bk.line, width: turn ? 3 : 1),
      ),
      child: Opacity(
        opacity: away ? .55 : 1,
        child: Row(
          children: [
            SeatDot(seatColors[seat], size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          mine && name != tr('youName') ? tr('nameYou', [name]) : name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
                        ),
                      ),
                      if (inVoice) ...[const SizedBox(width: 4), const Icon(Icons.mic, size: 18, color: Bk.ok)],
                    ],
                  ),
                  Text(
                    detail,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Bk.muted, fontSize: 15),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What to do now, in one sentence, and the button that does it.
class _Panel extends StatelessWidget {
  final GameController c;
  const _Panel(this.c);

  String _instruction(GameState g) {
    final name = g.throwerName;
    // On a shared device, say whose turn it is before saying what to do.
    String say(String text) => c.passAndPlay ? tr('nameSays', [name, text]) : text;
    if (g.phase == 'over') return tr('won', [c.winnerNames]);
    if (!c.isMyTurn) return g.phase == 'throw' ? tr('waitThrowing', [name]) : tr('waitMoving', [name]);
    final canPlay = c.canMove && c.selectedValue != null;
    if (g.phase == 'throw') {
      if (canPlay) return say(tr('throwOrMove'));
      if (!c.throwerHasStarted) return say(tr('needOne'));
      if (g.lastThrow?.turnNo == g.turnNo) return say(tr('anotherThrow'));
      return c.passAndPlay ? tr('nameTurn', [name]) : tr('yourTurn');
    }
    if (c.selectedMove == null) return say(tr('tapPiece'));
    final choices = c.movableCells.length + (c.enterMove == null ? 0 : 1);
    return say(choices == 1 ? tr('pressButton') : tr('pressOrTap'));
  }

  String _moveLabel(Move? m, int? value) {
    if (m == null) return value == 1 ? tr('moveOne') : tr('moveSteps', [value ?? '']);
    return switch (m.kind) {
      MoveKind.enter => tr('bringOne'),
      MoveKind.enterAll => tr('bringAll'),
      MoveKind.move => m.value == 1 ? tr('moveOne') : tr('moveSteps', [m.value]),
    };
  }

  @override
  Widget build(BuildContext context) {
    final g = c.game!;
    final my = c.isMyTurn;
    final seat = c.mySeat;
    final lt = g.lastThrow;
    final usable = (my && seat != null) ? usableValues(g, seat) : g.pending;
    final showValue = lt != null && lt.turnNo == g.turnNo;
    final value = c.selectedValue;
    final canThrow = my && g.phase == 'throw';
    final canPlay = c.canMove && value != null;
    final selected = c.selectedMove;
    final enter = c.enterMove;
    const big = TextStyle(fontSize: 26, fontWeight: FontWeight.w800);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SeatDot(seatColors[g.turn], size: 20),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  _instruction(g),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: my ? Bk.gold2 : Bk.text,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Scaled down on a narrow phone rather than running off the edge.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Shells(faces: lt?.shells ?? const [1, 0, 1, 1, 0, 1], throwNo: lt?.n ?? 0),
              if (showValue) ...[
                const SizedBox(width: 16),
                Semantics(
                  label: tr('thrown', [lt.value]),
                  excludeSemantics: true,
                  child: Text(
                    '${lt.value}',
                    style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w800, color: Bk.gold2, height: 1),
                  ),
                ),
              ],
            ],
          ),
        ),
        // More than one throw in hand: let the player pick which to use.
        if (g.pending.length > 1 && g.phase != 'over') ...[
          const SizedBox(height: 12),
          Text(
            my ? tr('chooseThrow') : tr('throwsToUse'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Bk.muted, fontSize: 16),
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < g.pending.length; i++)
                _Chip(
                  label: '${g.pending[i]}',
                  selected: my && g.pending[i] == value && i == g.pending.indexOf(g.pending[i]),
                  dead: my && !usable.contains(g.pending[i]),
                  onTap: my && usable.contains(g.pending[i]) ? () => c.selectValue(g.pending[i]) : null,
                ),
            ],
          ),
        ],
        if (canThrow) ...[
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(76), textStyle: big),
            onPressed: c.throwing ? null : c.throwShells,
            child: FittedBox(child: Text(canPlay ? tr('throwAgain') : tr('throw'))),
          ),
        ],
        if (canPlay) ...[
          const SizedBox(height: 12),
          // While a throw is still owed, moving is the second choice.
          if (canThrow)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
                side: const BorderSide(color: Bk.gold2, width: 2),
                textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              onPressed: selected == null ? null : c.confirmMove,
              child: FittedBox(child: Text(_moveLabel(selected, value))),
            )
          else
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(76), textStyle: big),
              onPressed: selected == null ? null : c.confirmMove,
              child: FittedBox(child: Text(_moveLabel(selected, value))),
            ),
          // Coins on the board are chosen by tapping them; coins outside have no
          // square to tap, so bringing them in gets a button of its own.
          if (enter != null && !c.selectedEnter) ...[
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: c.selectEnter,
              icon: const Icon(Icons.login, color: Bk.gold2),
              label: FittedBox(child: Text(_moveLabel(enter, value))),
            ),
          ],
        ],
        if (c.canTakeBack) ...[const SizedBox(height: 12), _TakeBack(c)],
        const SizedBox(height: 14),
        VoiceBar(controller: c),
        const SizedBox(height: 12),
        for (final e in g.log.skip(math.max(0, g.log.length - 4)))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text.rich(
              TextSpan(
                children: [
                  if (e.seat != null)
                    TextSpan(
                      text: '${e.by ?? c.nameOf(e.seat!)} ',
                      style: TextStyle(color: seatColors[e.seat!], fontWeight: FontWeight.w700),
                    ),
                  TextSpan(text: localizeLog(e.text)),
                ],
              ),
              style: const TextStyle(color: Bk.muted, fontSize: 16),
            ),
          ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool dead;
  final VoidCallback? onTap;
  const _Chip({required this.label, required this.selected, required this.dead, this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    enabled: onTap != null,
    child: Opacity(
      opacity: dead ? .4 : 1,
      child: Material(
        color: selected ? Bk.gold : Bk.bg2,
        shape: StadiumBorder(side: BorderSide(color: selected ? Bk.gold : Bk.line, width: 2)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 72, minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: selected ? Bk.onGold : Bk.text,
                    decoration: dead ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Six cowrie shells. A new throw gives them a short tumble.
class _Shells extends StatelessWidget {
  final List<int> faces;
  final int throwNo;
  const _Shells({required this.faces, required this.throwNo});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: TweenAnimationBuilder<double>(
      key: ValueKey(throwNo),
      tween: Tween(begin: throwNo == 0 ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutBack,
      builder: (context, t, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < faces.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Transform.translate(
                offset: Offset(0, -14 * (1 - t) * (i.isEven ? 1 : .6)),
                child: Transform.rotate(
                  angle: (1 - t) * (i.isEven ? 2.4 : -2.4),
                  child: _Shell(up: faces[i] != 0),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Shell extends StatelessWidget {
  final bool up;
  const _Shell({required this.up});

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 44,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      borderRadius: const BorderRadius.all(Radius.elliptical(16, 22)),
      gradient: RadialGradient(
        center: const Alignment(-.3, -.4),
        radius: 1,
        colors: up ? const [Color(0xFFFFF6E0), Color(0xFFE2CDA2)] : const [Color(0xFFD0B182), Color(0xFF8E6A3C)],
      ),
      boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 3, offset: Offset(0, 2))],
    ),
    child: up
        ? Container(
            width: 6,
            height: 26,
            decoration: BoxDecoration(color: const Color(0xFF4A3015), borderRadius: BorderRadius.circular(3)),
          )
        : null,
  );
}

class _Over extends StatelessWidget {
  final GameController c;
  const _Over(this.c);

  @override
  Widget build(BuildContext context) {
    final g = c.game!;
    final w = g.winner!;
    final iWon = !c.passAndPlay && w.seats.contains(c.mySeat);
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0xCC000000),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: BkCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.emoji_events, size: 64, color: Bk.gold2),
                    const SizedBox(height: 8),
                    Text(
                      iWon ? tr('youWon') : tr('won', [c.winnerNames]),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: Bk.gold2),
                    ),
                    const SizedBox(height: 6),
                    Hint(w.byDefault ? tr('everyoneLeft') : tr('allHome'), align: TextAlign.center),
                    const SizedBox(height: 18),
                    if (c.isHost)
                      FilledButton(onPressed: c.rematch, child: Text(tr('playAgain')))
                    else
                      Hint(tr('hostCanStart'), align: TextAlign.center),
                    const SizedBox(height: 8),
                    TextButton(onPressed: c.leave, child: Text(tr('leave'))),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Offered for a few seconds after a move, with a bar that runs down.
class _TakeBack extends StatelessWidget {
  final GameController c;
  const _TakeBack(this.c);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(60),
          side: const BorderSide(color: Bk.gold2, width: 2),
        ),
        onPressed: c.takeBack,
        icon: const Icon(Icons.undo, color: Bk.gold2, size: 28),
        label: FittedBox(child: Text(tr('takeBack'))),
      ),
      const SizedBox(height: 6),
      ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          key: ValueKey(c.takeBackKey),
          tween: Tween(begin: 1, end: 0),
          duration: const Duration(seconds: takeBackSeconds),
          builder: (context, t, _) => ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(value: t, minHeight: 6, color: Bk.gold2, backgroundColor: Bk.line),
          ),
        ),
      ),
    ],
  );
}
