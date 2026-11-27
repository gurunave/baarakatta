import 'package:baarakatta/update.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> release(String tag, {bool draft = false, bool pre = false, List<String> files = const []}) => {
  'tag_name': tag,
  'draft': draft,
  'prerelease': pre,
  'html_url': 'https://example.test/releases/$tag',
  'body': 'notes for $tag',
  'assets': [
    for (final f in files) {'name': f, 'browser_download_url': 'https://example.test/dl/$tag/$f'},
  ],
};

void main() {
  test('versions compare number by number, not as text', () {
    expect(compareVersions('1.10.0', '1.9.3'), greaterThan(0));
    expect(compareVersions('1.0.0', '1.0'), 0);
    expect(compareVersions('1.0.0+7', '1.0.0'), 0);
    expect(compareVersions('0.9.9', '1.0.0'), lessThan(0));
  });

  const files = ['baarakatta-android.apk', 'baarakatta-windows.zip', 'baarakatta-linux.tar.gz'];

  test('the newest newer release is chosen, with the file for this device', () {
    final list = [
      release('app-v1.1.0', files: files),
      release('app-v1.3.0', files: files),
      release('app-v1.2.0', files: files),
    ];
    expect(newestUpdate(list, '1.0.0', 'apk')!.download.path, endsWith('app-v1.3.0/baarakatta-android.apk'));
    expect(newestUpdate(list, '1.0.0', 'windows')!.download.path, endsWith('baarakatta-windows.zip'));
    expect(newestUpdate(list, '1.0.0', 'linux')!.version, '1.3.0');
  });

  test('nothing is offered when the app is already the newest', () {
    expect(newestUpdate([release('app-v1.0.0', files: files)], '1.0.0', 'apk'), isNull);
    expect(newestUpdate([], '1.0.0', 'apk'), isNull);
  });

  test('drafts, pre-releases and unrelated tags are ignored', () {
    final list = [
      release('app-v2.0.0', draft: true, files: files),
      release('app-v1.9.0', pre: true, files: files),
      release('v5.0.0', files: files),
    ];
    expect(newestUpdate(list, '1.0.0', 'apk'), isNull);
  });

  test('a device with no matching file is sent to the release page', () {
    final u = newestUpdate([release('app-v1.1.0', files: files)], '1.0.0', null)!;
    expect(u.download.toString(), 'https://example.test/releases/app-v1.1.0');
  });
}
