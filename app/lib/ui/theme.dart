import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

/// Space kept clear at the bottom of the screen on the web. The free Netlify
/// plan draws a "Powered by Netlify" badge in the bottom corner, and without
/// this it sits on top of the main button of a sheet.
const double hostBadgeInset = kIsWeb ? 76 : 0;

// The palette of the web client, so both look like the same game.
class Bk {
  static const bg = Color(0xFF1B1614);
  static const bg2 = Color(0xFF262019);
  static const card = Color(0xFF2E2620);
  static const line = Color(0xFF4A3B30);
  static const text = Color(0xFFF3E6CC);
  static const muted = Color(0xFFB39F85);
  static const gold = Color(0xFFE0A83A);
  static const gold2 = Color(0xFFF2C15C);
  static const onGold = Color(0xFF2A1D08);
  static const danger = Color(0xFFE63946);
  static const board = Color(0xFFF3E6CC);
  static const boardSafe = Color(0xFFE8DBBF);
  static const boardLine = Color(0xFF6B4A2B);
  static const ok = Color(0xFF3CCF6A);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: Bk.gold, brightness: Brightness.dark).copyWith(
    primary: Bk.gold,
    onPrimary: Bk.onGold,
    surface: Bk.bg,
    onSurface: Bk.text,
    error: Bk.danger,
    outline: Bk.line,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    colorScheme: scheme,
    // Telugu and Hindi are drawn with the bundled Noto fonts.
    fontFamilyFallback: const ['NotoSansTelugu', 'NotoSansDevanagari'],
    scaffoldBackgroundColor: Bk.bg,
    textTheme: Typography.whiteMountainView.apply(bodyColor: Bk.text, displayColor: Bk.text),
    appBarTheme: const AppBarTheme(
      backgroundColor: Bk.bg2,
      foregroundColor: Bk.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: Bk.line)),
      titleTextStyle: TextStyle(color: Bk.text, fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: .3),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Bk.gold,
        foregroundColor: Bk.onGold,
        disabledBackgroundColor: Bk.gold.withValues(alpha: .4),
        disabledForegroundColor: Bk.onGold.withValues(alpha: .7),
        minimumSize: const Size.fromHeight(60),
        shape: shape,
        textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Bk.text,
        backgroundColor: Bk.bg2,
        side: const BorderSide(color: Bk.line),
        minimumSize: const Size.fromHeight(60),
        shape: shape,
        textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Bk.text,
        minimumSize: const Size.fromHeight(54),
        shape: shape,
        textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Bk.bg2,
      hintStyle: const TextStyle(color: Bk.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Bk.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Bk.gold),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Bk.gold : Colors.transparent,
      ),
      checkColor: const WidgetStatePropertyAll(Bk.onGold),
      side: const BorderSide(color: Bk.muted, width: 1.5),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Bk.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Bk.line),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// A bordered panel, the app's one grouping surface.
class BkCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const BkCard({super.key, required this.child, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: Bk.card,
      border: Border.all(color: Bk.line),
      borderRadius: BorderRadius.circular(14),
      boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 24, offset: Offset(0, 8))],
    ),
    child: child,
  );
}

class Hint extends StatelessWidget {
  final String text;
  final TextAlign? align;
  const Hint(this.text, {super.key, this.align});

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: align,
    style: const TextStyle(color: Bk.muted, fontSize: 16, height: 1.4),
  );
}

class SeatDot extends StatelessWidget {
  final Color color;
  final double size;
  const SeatDot(this.color, {super.key, this.size = 14});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: const Color(0x66000000)),
    ),
  );
}

class Tag extends StatelessWidget {
  final String text;
  final bool gold;
  const Tag(this.text, {super.key, this.gold = false});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
    decoration: BoxDecoration(
      border: Border.all(color: gold ? Bk.gold : Bk.line),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 14, color: gold ? Bk.gold2 : Bk.muted, fontWeight: FontWeight.w600),
    ),
  );
}

/// A row of mutually exclusive choices, e.g. the number of players.
class Segmented extends StatelessWidget {
  final List<int> values;
  final int value;
  final ValueChanged<int> onChanged;
  const Segmented({super.key, required this.values, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border.all(color: Bk.line),
      borderRadius: BorderRadius.circular(10),
    ),
    clipBehavior: Clip.antiAlias,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final v in values)
          Semantics(
            button: true,
            selected: v == value,
            child: InkWell(
              onTap: () => onChanged(v),
              child: Container(
                constraints: const BoxConstraints(minWidth: 60, minHeight: 52),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: v == value ? Bk.gold : Bk.bg2,
                  border: v == values.first ? null : const Border(left: BorderSide(color: Bk.line)),
                ),
                child: Text(
                  '$v',
                  style: TextStyle(
                    color: v == value ? Bk.onGold : Bk.text,
                    fontWeight: v == value ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 20,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// A large, labelled choice with an icon: the main way to start something.
class BigAction extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool primary;
  final VoidCallback? onTap;
  const BigAction({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.primary = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = primary ? Bk.onGold : Bk.text;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: '$title. $subtitle',
      excludeSemantics: true,
      child: Opacity(
        opacity: onTap == null ? .5 : 1,
        child: Material(
          color: primary ? Bk.gold : Bk.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: primary ? Bk.gold : Bk.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(icon, size: 32, color: primary ? Bk.onGold : Bk.gold2),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(fontSize: 20, height: 1.25, fontWeight: FontWeight.w700, color: fg),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(fontSize: 15, height: 1.3, color: primary ? Bk.onGold : Bk.muted),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, size: 24, color: fg),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
