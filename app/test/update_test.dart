import 'package:baarakatta/update.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> build(
  String version, {
  List<String> kinds = const ['android', 'android-arm32', 'windows', 'linux'],
}) => {
  'version': version,
  'date': '2026-11-28T00:00:00Z',
  'files': {for (final k in kinds) k: 'https://example.test/builds/$version/$k'},
};

Map<String, dynamic> manifest(List<Map<String, dynamic>> builds) => {
  'latest': builds.isEmpty ? null : builds.first['version'],
  'builds': builds,
};

void main() {
  test('versions compare number by number, not as text', () {
    expect(compareVersions('1.10.0', '1.9.3'), greaterThan(0));
    expect(compareVersions('1.0.0', '1.0'), 0);
    expect(compareVersions('1.0.0+7', '1.0.0'), 0);
    expect(compareVersions('0.9.9', '1.0.0'), lessThan(0));
  });

  test('the newest newer build is chosen, with the file for this device', () {
    final m = manifest([build('1.1.0'), build('1.3.0'), build('1.2.0')]);
    expect(newestUpdate(m, '1.0.0', 'android')!.download.path, '/builds/1.3.0/android');
    expect(newestUpdate(m, '1.0.0', 'android-arm32')!.download.path, '/builds/1.3.0/android-arm32');
    expect(newestUpdate(m, '1.0.0', 'windows')!.download.path, '/builds/1.3.0/windows');
    expect(newestUpdate(m, '1.2.0', 'linux')!.version, '1.3.0');
  });

  test('nothing is offered when the app is already the newest, or nothing is published', () {
    expect(newestUpdate(manifest([build('1.0.0')]), '1.0.0', 'android'), isNull);
    expect(newestUpdate(manifest([]), '1.0.0', 'android'), isNull);
    expect(newestUpdate(null, '1.0.0', 'android'), isNull);
    expect(newestUpdate('not a manifest', '1.0.0', 'android'), isNull);
  });

  test('a device with no matching file is sent to the download page', () {
    final m = manifest([
      build('1.1.0', kinds: ['android']),
    ]);
    expect(newestUpdate(m, '1.0.0', 'windows')!.download.toString(), downloadPageUrl);
    expect(newestUpdate(m, '1.0.0', null)!.download.toString(), downloadPageUrl);
  });
}
