import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../game/rules.dart';
import 'help_sheet.dart';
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
      c.toast('Please type your name first', bad: true);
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
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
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
          title: const Text('Change the rules', style: TextStyle(fontSize: 18, color: Bk.text)),
          subtitle: const Hint('The usual rules are already chosen'),
          children: [
            _OptRow(
              label: 'Pieces each',
              trailing: Segmented(values: const [4, 5, 6], value: _pieces, onChanged: (v) => set(() => _pieces = v)),
            ),
            if (players == 4)
              _CheckRow(
                label: 'Play as partners (South+North against East+West)',
                value: _teams,
                onChanged: (v) => set(() => _teams = v),
              ),
            _CheckRow(
              label: 'Must capture a piece before going to the inner squares',
              value: _requireCapture,
              onChanged: (v) => set(() => _requireCapture = v),
            ),
            _CheckRow(
              label: 'Extra throw after a capture',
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
          const _SheetTitle('How many players?'),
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
            child: const Text('Create the game'),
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
        c.toast('The code has 4 letters or numbers', bad: true);
        return;
      }
      Navigator.pop(context);
      if (name != null) c.joinRoom(name, value);
    }

    _sheet<void>(
      (context, setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SheetTitle('Enter the game code'),
          const Hint('Ask the person who started the game for the 4-letter code.', align: TextAlign.center),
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
          FilledButton(onPressed: () => go(context), child: const Text('Join the game')),
        ],
      ),
    ).whenComplete(code.dispose);
  }

  void _openLocal() {
    _sheet<void>(
      (context, setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SheetTitle('How many players?'),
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
            child: const Text('Start playing'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = c.busy;
    return ListView(
      padding: const EdgeInsets.all(16),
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
                const Hint('The cowrie-shell race game', align: TextAlign.center),
                if (c.update != null) ...[const SizedBox(height: 16), _UpdateBanner(controller: c)],
                const SizedBox(height: 20),
                const Text('Your name', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                TextField(
                  controller: _name,
                  focusNode: _nameFocus,
                  maxLength: 16,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.nickname],
                  style: const TextStyle(fontSize: 22),
                  decoration: const InputDecoration(hintText: 'Type your name', counterText: ''),
                  onChanged: (v) => c.rememberName(v.trim()),
                ),
                const SizedBox(height: 20),
                BigAction(
                  primary: true,
                  icon: Icons.group_add,
                  title: 'Start a new game',
                  subtitle: 'Invite family and friends with a code',
                  onTap: busy ? null : _openCreate,
                ),
                const SizedBox(height: 12),
                BigAction(
                  icon: Icons.login,
                  title: 'Join a game',
                  subtitle: 'Enter the code someone gave you',
                  onTap: busy ? null : _openJoin,
                ),
                const SizedBox(height: 12),
                BigAction(
                  icon: Icons.smartphone,
                  title: 'Play on this device',
                  subtitle: 'Pass it around the room. No internet needed',
                  onTap: _openLocal,
                ),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: () => showHelp(context),
                  icon: const Icon(Icons.help_outline, color: Bk.gold2),
                  label: const Text('How to play'),
                ),
                if (c.updater.supported)
                  TextButton.icon(
                    onPressed: c.checkingUpdate ? null : c.checkForUpdate,
                    icon: const Icon(Icons.system_update, color: Bk.gold2),
                    label: Text(c.checkingUpdate ? 'Checking…' : 'Check for updates'),
                  ),
                if (c.appVersion.isNotEmpty) Hint('Version ${c.appVersion}', align: TextAlign.center),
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
                  'A new version is ready (${u.version})',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.25),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Hint('Press Update, then open the downloaded file to install it.'),
          const SizedBox(height: 12),
          FilledButton(onPressed: controller.installUpdate, child: const Text('Update')),
        ],
      ),
    );
  }
}
