import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../net/voice.dart';
import 'theme.dart';

/// Voice chat controls: one button to start talking, then mute and stop.
class VoiceBar extends StatelessWidget {
  final GameController controller;
  const VoiceBar({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (!c.canUseVoice) return const SizedBox.shrink();
    final v = c.voice;
    final status = c.voiceStatus;
    if (status == VoiceStatus.off) {
      return OutlinedButton.icon(
        onPressed: c.joinVoice,
        icon: const Icon(Icons.mic, size: 26, color: Bk.gold2),
        label: const Text('Talk with the other players'),
      );
    }
    final others = (c.room?.players.length ?? 1) - 1;
    final connected = v?.connectedPeers.length ?? 0;
    final muted = v?.muted ?? false;
    final String line;
    if (status == VoiceStatus.connecting) {
      line = 'Starting voice chat…';
    } else if (connected == 0) {
      line = others == 0 ? 'Voice chat is on. Waiting for others.' : 'Voice chat is on. Waiting for others to join it.';
    } else {
      line = muted
          ? 'You are muted. $connected ${connected == 1 ? 'player' : 'players'} cannot hear you.'
          : 'Talking with $connected ${connected == 1 ? 'player' : 'players'}.';
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Bk.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: muted ? Bk.line : Bk.ok, width: muted ? 1 : 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(muted ? Icons.mic_off : Icons.mic, color: muted ? Bk.muted : Bk.ok, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Text(line, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.25)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: status == VoiceStatus.on ? c.toggleMute : null,
                  child: Text(muted ? 'Unmute' : 'Mute'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: c.leaveVoice,
                  child: const Text('Stop voice'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
