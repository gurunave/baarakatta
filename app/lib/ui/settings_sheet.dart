import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../l10n.dart';
import 'theme.dart';

/// The three languages as large buttons, each written in its own script so
/// anyone can find theirs.
class LanguagePicker extends StatelessWidget {
  final GameController controller;
  const LanguagePicker({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final l in Lang.values) ...[
          if (l != Lang.values.first) const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              button: true,
              selected: l == controller.lang,
              child: Material(
                color: l == controller.lang ? Bk.gold : Bk.bg2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: l == controller.lang ? Bk.gold : Bk.line),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => controller.setLang(l),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 52),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      l.label,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: l == controller.lang ? Bk.onGold : Bk.text,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

void showSettings(BuildContext context, GameController c) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Bk.card,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => ListenableBuilder(
      listenable: c,
      builder: (context, _) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20 + hostBadgeInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr('settings'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              Text(tr('language'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              LanguagePicker(controller: c),
              const SizedBox(height: 12),
              _Switch(label: tr('soundSetting'), value: c.soundOn, onChanged: c.toggleSound),
              if (c.speaker.supported)
                _Switch(label: tr('speechSetting'), value: c.speechOn, onChanged: c.toggleSpeech),
              if (c.updater.supported) ...[
                const Divider(color: Bk.line, height: 1),
                TextButton.icon(
                  onPressed: c.checkingUpdate ? null : c.checkForUpdate,
                  icon: const Icon(Icons.system_update, color: Bk.gold2),
                  label: Text(c.checkingUpdate ? tr('checking') : tr('checkUpdates')),
                ),
              ],
              if (c.appVersion.isNotEmpty) Hint(tr('version', [c.appVersion]), align: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('done'))),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Switch extends StatelessWidget {
  final String label;
  final bool value;
  final VoidCallback onChanged;
  const _Switch({required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      onTap: onChanged,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Bk.line)),
        ),
        child: Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 18, height: 1.3))),
            Switch(value: value, onChanged: (_) => onChanged(), activeThumbColor: Bk.onGold, activeTrackColor: Bk.gold),
          ],
        ),
      ),
    ),
  );
}
