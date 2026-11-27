import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import 'theme.dart';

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
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24 + hostBadgeInset),
        children: [
          Text(tr('howToPlay'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          for (var i = 1; i <= 7; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$i. ${tr('help${i}t')} ',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: tr('help$i')),
                  ],
                ),
                style: const TextStyle(height: 1.5, fontSize: 18),
              ),
            ),
          const SizedBox(height: 4),
          Hint(tr('helpHow')),
        ],
      ),
    ),
  );
}
