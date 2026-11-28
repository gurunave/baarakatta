import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../game/board.dart';
import '../game/rules.dart';
import '../l10n.dart';
import 'theme.dart';
import 'voice_bar.dart';

/// The waiting room: the code to share, who has joined, and the start button.
class RoomScreen extends StatelessWidget {
  final GameController controller;
  const RoomScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final r = c.room!;
    final o = r.options;
    final host = c.isHost;
    // Players are dealt round the teams in the order they joined.
    final seats = seatsFor(o.teams);
    final enough = r.players.length >= o.teams;
    final equal = r.players.length % o.teams == 0;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + hostBadgeInset + MediaQuery.viewPaddingOf(context).bottom),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BkCard(
                  child: Column(
                    children: [
                      Text(tr('gameCode'), style: const TextStyle(fontSize: 18, color: Bk.muted)),
                      Semantics(
                        label: '${tr('gameCode')} ${r.code.split('').join(' ')}',
                        excludeSemantics: true,
                        child: Text(
                          r.code,
                          style: const TextStyle(
                            fontSize: 56,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 14,
                            color: Bk.gold2,
                          ),
                        ),
                      ),
                      Hint(tr('tellCode'), align: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: c.shareInvite,
                        icon: const Icon(Icons.share),
                        label: Text(tr('share')),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: c.copyInvite,
                        icon: const Icon(Icons.copy, color: Bk.gold2),
                        label: Text(tr('copy')),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                BkCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('playersOf', [r.players.length, o.maxPlayers]),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      for (var t = 0; t < o.teams; t++) ...[
                        if (o.teamSize > 1)
                          Padding(
                            padding: const EdgeInsets.only(top: 10, bottom: 2),
                            child: Row(
                              children: [
                                SeatDot(seatColors[seats[t]], size: 20),
                                const SizedBox(width: 10),
                                Text(
                                  tr('teamN', [t + 1]),
                                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Bk.muted),
                                ),
                              ],
                            ),
                          ),
                        for (var k = 0; k < o.teamSize; k++)
                          _PlayerRow(
                            controller: c,
                            index: k * o.teams + t,
                            color: seatColors[seats[t]],
                            showDot: o.teamSize == 1,
                            first: t == 0 && k == 0 && o.teamSize == 1,
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                VoiceBar(controller: c),
                const SizedBox(height: 14),
                if (host)
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(68)),
                    onPressed: enough && equal ? c.startGame : null,
                    child: Text(tr('startTheGame')),
                  ),
                const SizedBox(height: 10),
                Text(
                  host
                      ? (!enough ? tr('waitMore') : (equal ? tr('everyoneHere') : tr('teamsUnequal')))
                      : tr('waitHost', [_hostName(c)]),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, height: 1.3),
                ),
                const SizedBox(height: 10),
                TextButton(onPressed: c.leave, child: Text(tr('leave'))),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _hostName(GameController c) {
    for (final p in c.room?.players ?? const []) {
      if (p.id == c.room?.hostId) return p.name;
    }
    return tr('host');
  }
}

/// One place in the waiting room: the player who took it, or an empty line.
class _PlayerRow extends StatelessWidget {
  final GameController controller;
  final int index; // position in joining order
  final Color color;
  final bool showDot;
  final bool first;
  const _PlayerRow({
    required this.controller,
    required this.index,
    required this.color,
    required this.showDot,
    required this.first,
  });

  @override
  Widget build(BuildContext context) {
    final r = controller.room!;
    final p = index < r.players.length ? r.players[index] : null;
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      alignment: Alignment.centerLeft,
      padding: EdgeInsets.only(left: showDot ? 0 : 30),
      decoration: BoxDecoration(
        border: first ? null : const Border(top: BorderSide(color: Bk.line)),
      ),
      child: p == null
          ? Hint(tr('waitingPlayer'))
          : Row(
              children: [
                if (showDot) ...[SeatDot(color, size: 20), const SizedBox(width: 12)],
                Flexible(
                  child: Text(
                    p.name,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (p.id == controller.you) ...[const SizedBox(width: 8), Tag(tr('you'))],
                if (p.id == r.hostId) ...[const SizedBox(width: 8), Tag(tr('host'), gold: true)],
              ],
            ),
    );
  }
}
