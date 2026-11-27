import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart' as config;
import '../controller.dart';
import '../game/board.dart';
import '../game/rules.dart';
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
      padding: const EdgeInsets.all(16),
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
                      const Text('Game code', style: TextStyle(fontSize: 18, color: Bk.muted)),
                      Semantics(
                        label: 'Game code ${r.code.split('').join(' ')}',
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
                      const Hint('Tell this code to the people you want to play with.', align: TextAlign.center),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final link = '${config.inviteBaseUrl}?room=${r.code}';
                          await Clipboard.setData(
                            ClipboardData(text: 'Come and play Baarakatta with me. The game code is ${r.code}. $link'),
                          );
                          c.toast('Invitation copied. Paste it in a message.');
                        },
                        icon: const Icon(Icons.copy, color: Bk.gold2),
                        label: const Text('Copy invitation'),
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
                        'Players  ${r.players.length} of ${o.maxPlayers}',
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
                                    if (r.players[i].id == c.you) ...[const SizedBox(width: 8), const Tag('you')],
                                    if (r.players[i].id == r.hostId) ...[
                                      const SizedBox(width: 8),
                                      const Tag('host', gold: true),
                                    ],
                                  ],
                                )
                              : const Hint('Waiting for a player…'),
                        ),
                      const SizedBox(height: 8),
                      Hint(
                        '${o.pieces} pieces each'
                        '${o.teams ? ' · partners' : ''}'
                        '${o.requireCapture ? '' : ' · free entry to the inner squares'}'
                        '${o.captureBonus ? '' : ' · no extra throw for a capture'}',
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
                    child: const Text('Start the game'),
                  ),
                const SizedBox(height: 10),
                Text(
                  host
                      ? (enough
                            ? 'Everyone here? Press Start the game.'
                            : 'Waiting for at least one more player to join.')
                      : 'Waiting for ${_hostName(c)} to start the game…',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, height: 1.3),
                ),
                const SizedBox(height: 10),
                TextButton(onPressed: c.leave, child: const Text('Leave')),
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
    return 'the host';
  }
}
