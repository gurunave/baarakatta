import 'package:material_ui/material_ui.dart';

import 'theme.dart';

const _rules = [
  (
    'The board.',
    '7×7 squares in three rings. Your pieces start on your home square, the crossed square in the middle of your edge.',
  ),
  (
    'The route.',
    'Run one lap of the outer ring, return home, step in to the middle ring and lap it the other way, step in again and lap the inner ring, then step into the centre. 51 steps in all.',
  ),
  (
    'Throwing.',
    'Six cowrie shells are thrown. Count the shells with the mouth up: that is your move (1 to 6). If none are up it is bara: 12. A 6 or a 12 lets you throw again, and you may use each value on a different piece.',
  ),
  (
    'Capturing.',
    "Land exactly on an opponent's piece on an ordinary square to send it back to its home. A capture earns an extra throw.",
  ),
  ('Safe squares.', 'The thirteen crossed squares are safe: nobody can be captured there, and pieces may share them.'),
  ('Getting inside.', 'You must capture at least one piece before any of your pieces may leave the outer ring.'),
  (
    'Winning.',
    'The centre needs an exact throw. The first player to bring every piece to the centre wins. With partners, both must finish.',
  ),
];

void showHelp(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Bk.card,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .75,
      maxChildSize: .95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          const Text('How to play', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          for (var i = 0; i < _rules.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${i + 1}. ${_rules[i].$1} ',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: _rules[i].$2),
                  ],
                ),
                style: const TextStyle(height: 1.45, fontSize: 15),
              ),
            ),
          const SizedBox(height: 4),
          const Hint('Tap a throw value, tap one of your pieces, then tap the highlighted square to move.'),
        ],
      ),
    ),
  );
}
