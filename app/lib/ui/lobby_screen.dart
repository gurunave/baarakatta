import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../game/rules.dart';
import '../l10n.dart';
import 'help_sheet.dart';
import 'settings_sheet.dart';
import 'theme.dart';

/// The first screen: your name and three clear choices.
class LobbyScreen extends StatefulWidget {
  final GameController controller;
  final String initialCode;
  const LobbyScreen({super.key, required this.controller, this.initialCode = ''});

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  late final _name = TextEditingController(text: widget.controller.savedName);
  final _nameFocus = FocusNode();

  int _players = 2;
  int _localPlayers = 2;
  int _computers = 1;
  int _pieces = 6;
  bool _teams = false;
  bool _requireCapture = true;
  bool _captureBonus = true;

  GameController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    // Opened from an invite link: go straight to entering the code.
    if (widget.initialCode.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openJoin());
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  GameOptions _options(int players) => GameOptions(
    maxPlayers: players,
    pieces: _pieces,
    teams: _teams && players == 4,
    requireCapture: _requireCapture,
    captureBonus: _captureBonus,
  );

  String? _playerName() {
    final n = _name.text.trim();
    if (n.isEmpty) {
      c.toast(tr('needName'), bad: true);
      _nameFocus.requestFocus();
      return null;
    }
    return n;
  }

  Future<T?> _sheet<T>(Widget Function(BuildContext, StateSetter) builder) => showModalBottomSheet<T>(
    context: context,
    backgroundColor: Bk.card,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => StatefulBuilder(
      builder: (context, setSheet) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + hostBadgeInset + MediaQuery.viewInsetsOf(context).bottom),
          child: builder(context, setSheet),
        ),
      ),
    ),
  );

  // Shared by the online and local sheets. Changes are kept for next time.
  List<Widget> _settings(StateSetter setSheet, int players) {
    void set(VoidCallback f) {
      setState(f);
      setSheet(() {});
    }

    return [
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          iconColor: Bk.gold2,
          collapsedIconColor: Bk.gold2,
          title: Text(tr('changeRules'), style: const TextStyle(fontSize: 18, color: Bk.text)),
          subtitle: Hint(tr('usualRules')),
          children: [
            _OptRow(
              label: tr('piecesEach'),
              trailing: Segmented(values: const [4, 5, 6], value: _pieces, onChanged: (v) => set(() => _pieces = v)),
            ),
            if (players == 4) _CheckRow(label: tr('partners'), value: _teams, onChanged: (v) => set(() => _teams = v)),
            _CheckRow(
              label: tr('mustCapture'),
              value: _requireCapture,
              onChanged: (v) => set(() => _requireCapture = v),
            ),
            _CheckRow(
              label: tr('extraThrowRule'),
              value: _captureBonus,
              onChanged: (v) => set(() => _captureBonus = v),
            ),
          ],
        ),
      ),
    ];
  }

  void _openCreate() {
    final name = _playerName();
    if (name == null) return;
    _sheet<void>(
      (context, setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SheetTitle(tr('howManyPlayers')),
          Center(
            child: Segmented(
              values: const [2, 3, 4],
              value: _players,
              onChanged: (v) {
                setState(() => _players = v);
                setSheet(() {});
              },
            ),
          ),
          const SizedBox(height: 8),
          ..._settings(setSheet, _players),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              c.createRoom(name, _options(_players));
            },
            child: Text(tr('createGame')),
          ),
        ],
      ),
    );
  }

  void _openJoin() {
    final code = TextEditingController(text: widget.initialCode);
    void go(BuildContext context) {
      final name = _playerName();
      final value = code.text.trim().toUpperCase();
      if (value.length != 4) {
        c.toast(tr('codeLength'), bad: true);
        return;
      }
      Navigator.pop(context);
      if (name != null) c.joinRoom(name, value);
    }

    _sheet<void>(
      (context, setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SheetTitle(tr('enterCode')),
          Hint(tr('askCode'), align: TextAlign.center),
          const SizedBox(height: 14),
          TextField(
            controller: code,
            autofocus: true,
            maxLength: 4,
            textAlign: TextAlign.center,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9]')), _UpperCase()],
            style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 14, fontSize: 34, color: Bk.gold2),
            decoration: const InputDecoration(hintText: '····', counterText: ''),
            onSubmitted: (_) => go(context),
          ),
          const SizedBox(height: 14),
          FilledButton(onPressed: () => go(context), child: Text(tr('joinTheGame'))),
        ],
      ),
    ).whenComplete(code.dispose);
  }

  void _openSolo() {
    _sheet<void>(
      (context, setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SheetTitle(tr('howManyComputers')),
          Center(
            child: Segmented(
              values: const [1, 2, 3],
              value: _computers,
              onChanged: (v) {
                setState(() => _computers = v);
                setSheet(() {});
              },
            ),
          ),
          const SizedBox(height: 8),
          ..._settings(setSheet, _computers + 1),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              c.startSolo(_computers, _options(_computers + 1));
            },
            child: Text(tr('startPlaying')),
          ),
        ],
      ),
    );
  }

  void _openLocal() {
    _sheet<void>(
      (context, setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SheetTitle(tr('howManyPlayers')),
          Center(
            child: Segmented(
              values: const [2, 3, 4],
              value: _localPlayers,
              onChanged: (v) {
                setState(() => _localPlayers = v);
                setSheet(() {});
              },
            ),
          ),
          const SizedBox(height: 8),
          ..._settings(setSheet, _localPlayers),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              c.startLocal(_localPlayers, _options(_localPlayers));
            },
            child: Text(tr('startPlaying')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = c.busy;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16 + hostBadgeInset),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 4),
                const Text(
                  'Baarakatta',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 38, fontWeight: FontWeight.w800, color: Bk.gold2),
                ),
                Hint(tr('tagline'), align: TextAlign.center),
                const SizedBox(height: 16),
                LanguagePicker(controller: c),
                if (c.update != null) ...[const SizedBox(height: 16), _UpdateBanner(controller: c)],
                const SizedBox(height: 20),
                Text(tr('yourName'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                TextField(
                  controller: _name,
                  focusNode: _nameFocus,
                  maxLength: 16,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.nickname],
                  style: const TextStyle(fontSize: 22),
                  decoration: InputDecoration(hintText: tr('typeName'), counterText: ''),
                  onChanged: (v) => c.rememberName(v.trim()),
                ),
                const SizedBox(height: 20),
                BigAction(
                  primary: true,
                  icon: Icons.group_add,
                  title: tr('startNew'),
                  subtitle: tr('startNewSub'),
                  onTap: busy ? null : _openCreate,
                ),
                const SizedBox(height: 12),
                BigAction(
                  icon: Icons.login,
                  title: tr('joinGame'),
                  subtitle: tr('joinGameSub'),
                  onTap: busy ? null : _openJoin,
                ),
                const SizedBox(height: 12),
                BigAction(
                  icon: Icons.computer,
                  title: tr('playComputer'),
                  subtitle: tr('playComputerSub'),
                  onTap: _openSolo,
                ),
                const SizedBox(height: 12),
                BigAction(icon: Icons.groups, title: tr('playHere'), subtitle: tr('playHereSub'), onTap: _openLocal),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: () => showHelp(context),
                  icon: const Icon(Icons.help_outline, color: Bk.gold2),
                  label: Text(tr('howToPlay')),
                ),
                if (kIsWeb)
                  TextButton.icon(
                    onPressed: c.openDownloadPage,
                    icon: const Icon(Icons.download, color: Bk.gold2),
                    label: Text(tr('getApp'), textAlign: TextAlign.center),
                  ),
                if (c.updater.supported)
                  TextButton.icon(
                    onPressed: c.checkingUpdate ? null : c.checkForUpdate,
                    icon: const Icon(Icons.system_update, color: Bk.gold2),
                    label: Text(c.checkingUpdate ? tr('checking') : tr('checkUpdates')),
                  ),
                if (c.appVersion.isNotEmpty) Hint(tr('version', [c.appVersion]), align: TextAlign.center),
                if (busy)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(child: CircularProgressIndicator()),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final upper = newValue.text.toUpperCase();
    if (upper == newValue.text) return newValue;
    return TextEditingValue(text: upper, selection: newValue.selection);
  }
}

class _SheetTitle extends StatelessWidget {
  final String text;
  const _SheetTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
    ),
  );
}

class _OptRow extends StatelessWidget {
  final String label;
  final Widget trailing;
  const _OptRow({required this.label, required this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 18))),
        const SizedBox(width: 12),
        trailing,
      ],
    ),
  );
}

class _CheckRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _CheckRow({required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      onTap: () => onChanged(!value),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Bk.line)),
        ),
        child: Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 18, height: 1.3))),
            Transform.scale(
              scale: 1.3,
              child: Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Shown on the first screen when a newer version has been published.
class _UpdateBanner extends StatelessWidget {
  final GameController controller;
  const _UpdateBanner({required this.controller});

  @override
  Widget build(BuildContext context) {
    final u = controller.update!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Bk.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Bk.ok, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.system_update, color: Bk.ok, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  tr('updateReady', [u.version]),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.25),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Hint(tr('updateHint')),
          const SizedBox(height: 12),
          FilledButton(onPressed: controller.installUpdate, child: Text(tr('update'))),
        ],
      ),
    );
  }
}
