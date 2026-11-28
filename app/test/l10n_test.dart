import 'package:baarakatta/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => currentLang = Lang.en);

  test('every string exists in all three languages with the same placeholders', () {
    final placeholder = RegExp(r'\{\d\}');
    for (final key in allStringKeys) {
      final row = stringRow(key)!;
      expect(row.length, Lang.values.length, reason: key);
      final wanted = placeholder.allMatches(row.first).map((m) => m.group(0)).toSet();
      for (final text in row) {
        expect(text.trim(), isNotEmpty, reason: key);
        expect(placeholder.allMatches(text).map((m) => m.group(0)).toSet(), wanted, reason: key);
      }
    }
  });

  test('the language follows the device, falling back to English', () {
    expect(Lang.fromCode('te'), Lang.te);
    expect(Lang.fromCode('hi_IN'), Lang.hi);
    expect(Lang.fromCode('kn'), Lang.en);
    expect(Lang.fromCode(null), Lang.en);
  });

  test('game log lines written by the server are translated', () {
    const lines = [
      'Game started',
      'threw 4',
      'threw 12 — throws again!',
      'threw 6 — needs a 1 to start',
      'threw 5 three times — turn cancelled',
      'moved 3',
      'killed a coin',
      'brought a coin in',
      'brought 4 coins in',
      'brought a coin home (2/6)',
      'cannot use 3, 4',
      'earns an extra throw',
      'wins the game!',
      'wins — everyone else left',
      'was away — turn skipped',
      'left the game',
      'took back the move',
    ];
    for (final lang in [Lang.te, Lang.hi]) {
      currentLang = lang;
      for (final line in lines) {
        expect(localizeLog(line), isNot(line), reason: '$lang: $line');
      }
    }
    currentLang = Lang.te;
    expect(localizeLog('threw 4'), 'కి 4 పడింది');
    expect(localizeLog('brought 4 coins in'), '4 పావులను లోపలికి తెచ్చారు');
    currentLang = Lang.en;
    expect(localizeLog('threw 4'), 'threw 4');
  });

  test('server errors are translated, unknown ones pass through', () {
    currentLang = Lang.hi;
    expect(localizeError('No room with code ABCD'), 'ABCD कोड वाला कोई खेल नहीं है');
    expect(localizeError('That room is full'), 'उस खेल में जगह नहीं है');
    expect(localizeError('Something new'), 'Something new');
  });
}
