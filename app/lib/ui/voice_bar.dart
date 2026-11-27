import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../l10n.dart';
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
        label: Text(tr('talk'), textAlign: TextAlign.center),
      );
    }
    final connected = v?.connectedPeers.length ?? 0;
    final muted = v?.muted ?? false;
    final String line;
    if (status == VoiceStatus.connecting) {
      line = tr('voiceStarting');
    } else if (connected == 0) {
      line = tr('voiceWaiting');
    } else if (muted) {
      line = tr('voiceMuted');
    } else {
      line = tr('voiceTalking', [
        connected == 1 ? tr('onePlayer') : tr('nPlayers', [connected]),
      ]);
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
                child: Text(line, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.3)),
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
                  child: FittedBox(child: Text(muted ? tr('unmute') : tr('mute'))),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: c.leaveVoice,
                  child: FittedBox(child: Text(tr('stopVoice'))),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
