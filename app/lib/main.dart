import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'l10n.dart';
import 'ui/game_screen.dart';
import 'ui/help_sheet.dart';
import 'ui/lobby_screen.dart';
import 'ui/room_screen.dart';
import 'ui/settings_sheet.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BaarakattaApp());
}

class BaarakattaApp extends StatelessWidget {
  final GameController? controller;
  const BaarakattaApp({super.key, this.controller});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Baarakatta',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: Shell(controller: controller),
  );
}

/// The frame every screen sits in: top bar, toasts, and back handling.
class Shell extends StatefulWidget {
  /// Tests supply their own controller; the app creates one.
  final GameController? controller;
  const Shell({super.key, this.controller});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  late final GameController c = widget.controller ?? GameController();
  StreamSubscription<Toast>? _toasts;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.addListener(_changed);
    _toasts = c.toasts.listen(_showToast);
    c.init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _toasts?.cancel();
    c.removeListener(_changed);
    c.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  // Coming back from the background: catch up on anything we missed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) c.refresh();
  }

  void _showToast(Toast t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            t.text,
            textAlign: TextAlign.center,
            style: TextStyle(color: t.bad ? Colors.white : Bk.onGold, fontSize: 18, fontWeight: FontWeight.w700),
          ),
          backgroundColor: t.bad ? Bk.danger : Bk.gold2,
          duration: const Duration(milliseconds: 3500),
          margin: const EdgeInsets.all(16),
        ),
      );
  }

  Future<void> _back() async {
    final g = c.game;
    final playing = c.screen == AppScreen.game && g != null && g.phase != 'over';
    if (playing) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(c.local ? tr('abandonQ') : tr('leaveQ')),
          content: c.local ? null : Text(tr('othersContinue')),
          actions: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(110, 54)),
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('stay')),
            ),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(110, 54), foregroundColor: Bk.danger),
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr('leave')),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    c.leave();
  }

  @override
  Widget build(BuildContext context) {
    final inLobby = c.screen == AppScreen.lobby;
    return PopScope(
      canPop: inLobby,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: inLobby
              ? null
              : IconButton(tooltip: tr('leave'), iconSize: 34, icon: const Icon(Icons.chevron_left), onPressed: _back),
          titleSpacing: inLobby ? 16 : 0,
          title: const Text('Baarakatta'),
          actions: [
            // Shown only when something is wrong, in words rather than a colour.
            if (!inLobby && !c.local && !c.connected)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  tr('reconnecting'),
                  style: const TextStyle(color: Bk.danger, fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            IconButton(
              tooltip: c.soundOn ? tr('soundOnTip') : tr('soundOffTip'),
              iconSize: 30,
              icon: Icon(c.soundOn ? Icons.volume_up : Icons.volume_off),
              onPressed: c.toggleSound,
            ),
            IconButton(
              tooltip: tr('howToPlay'),
              iconSize: 30,
              icon: const Icon(Icons.help_outline),
              onPressed: () => showHelp(context),
            ),
            IconButton(
              tooltip: tr('settings'),
              iconSize: 30,
              icon: const Icon(Icons.settings),
              onPressed: () => showSettings(context, c),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: switch (c.screen) {
          AppScreen.lobby => LobbyScreen(
            controller: c,
            initialCode: (Uri.base.queryParameters['room'] ?? '').toUpperCase(),
          ),
          AppScreen.room when c.room != null => RoomScreen(controller: c),
          AppScreen.game when c.game != null => GameScreen(controller: c),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}
