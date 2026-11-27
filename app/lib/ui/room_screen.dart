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
    final enough = r.players.length >= 2;
    final seats = seatsFor(r.players.length < 2 ? 2 : r.players.length);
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
                      for (var i = 0; i < o.maxPlayers; i++)
                        Container(
                          constraints: const BoxConstraints(minHeight: 52),
                          alignment: Alignment.centerLeft,
                          decoration: BoxDecoration(
                            border: i == 0 ? null : const Border(top: BorderSide(color: Bk.line)),
                          ),
                          child: i < r.players.length
                              ? Row(
                                  children: [
                                    SeatDot(seatColors[i < seats.length ? seats[i] : i], size: 20),
                                    const SizedBox(width: 12),
                                    Flexible(
                                      child: Text(
                                        r.players[i].name,
                                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (r.players[i].id == c.you) ...[const SizedBox(width: 8), Tag(tr('you'))],
                                    if (r.players[i].id == r.hostId) ...[
                                      const SizedBox(width: 8),
                                      Tag(tr('host'), gold: true),
                                    ],
                                  ],
                                )
                              : Hint(tr('waitingPlayer')),
                        ),
                      const SizedBox(height: 8),
                      Hint(
                        [
                          tr('nPieces', [o.pieces]),
                          if (o.teams) tr('optPartners'),
                          if (!o.requireCapture) tr('optFreeEntry'),
                          if (!o.captureBonus) tr('optNoBonus'),
                        ].join(' · '),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                VoiceBar(controller: c),
                const SizedBox(height: 14),
                if (host)
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(68)),
                    onPressed: enough ? c.startGame : null,
                    child: Text(tr('startTheGame')),
                  ),
                const SizedBox(height: 10),
                Text(
                  host ? (enough ? tr('everyoneHere') : tr('waitMore')) : tr('waitHost', [_hostName(c)]),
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
