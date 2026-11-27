// In-app updates. Releases are published on GitHub by the App workflow when a
// tag like app-v1.2.0 is pushed; the app asks GitHub for the newest one and,
// if it is newer than the running build, offers to download it.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

const String releasesApi = 'https://api.github.com/repos/gurunave/baarakatta/releases?per_page=20';
const String releaseTagPrefix = 'app-v';

class UpdateInfo {
  final String version;

  /// The file for this device, or the release page when there is none.
  final Uri download;
  final String notes;
  const UpdateInfo({required this.version, required this.download, this.notes = ''});
}

/// Compares dotted versions such as 1.4.0 and 1.10.2. Positive when [a] is newer.
int compareVersions(String a, String b) {
  List<int> parts(String v) => [for (final p in v.split('+').first.split('.')) int.tryParse(p.trim()) ?? 0];
  final x = parts(a), y = parts(b);
  for (var i = 0; i < x.length || i < y.length; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d;
  }
  return 0;
}

/// Which release file suits this device: 'apk', 'windows', 'linux' or none.
String? assetKindForPlatform() {
  if (kIsWeb) return null;
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return 'apk';
    case TargetPlatform.windows:
      return 'windows';
    case TargetPlatform.linux:
      return 'linux';
    default:
      return null;
  }
}

/// Picks the newest app release from GitHub's release list that is newer than
/// [current]. Returns null when the app is up to date.
UpdateInfo? newestUpdate(List<dynamic> releases, String current, String? assetKind) {
  UpdateInfo? best;
  for (final r in releases) {
    if (r is! Map || r['draft'] == true || r['prerelease'] == true) continue;
    final tag = '${r['tag_name'] ?? ''}';
    if (!tag.startsWith(releaseTagPrefix)) continue;
    final version = tag.substring(releaseTagPrefix.length);
    if (compareVersions(version, current) <= 0) continue;
    if (best != null && compareVersions(version, best.version) <= 0) continue;
    Uri? file;
    for (final a in (r['assets'] as List? ?? const [])) {
      final name = '${(a as Map)['name'] ?? ''}'.toLowerCase();
      final url = Uri.tryParse('${a['browser_download_url'] ?? ''}');
      if (url == null || assetKind == null) continue;
      final match = switch (assetKind) {
        'apk' => name.endsWith('.apk'),
        'windows' => name.contains('windows'),
        'linux' => name.contains('linux'),
        _ => false,
      };
      if (match) file = url;
    }
    final page = Uri.tryParse('${r['html_url'] ?? ''}');
    final target = file ?? page;
    if (target == null) continue;
    best = UpdateInfo(version: version, download: target, notes: '${r['body'] ?? ''}'.trim());
  }
  return best;
}

abstract class Updater {
  /// The version of the running app, e.g. 1.0.0. Empty until known.
  Future<String> currentVersion();

  /// Null when up to date. Throws when the check could not be made.
  Future<UpdateInfo?> check();

  /// Starts the download. Returns false if nothing could open it.
  Future<bool> open(UpdateInfo update);

  /// The web app is always the newest version, so it has nothing to offer.
  bool get supported;
}

class GitHubUpdater extends Updater {
  @override
  bool get supported => !kIsWeb;

  @override
  Future<String> currentVersion() async => (await PackageInfo.fromPlatform()).version;

  @override
  Future<UpdateInfo?> check() async {
    final current = await currentVersion();
    final r = await http
        .get(Uri.parse(releasesApi), headers: {'Accept': 'application/vnd.github+json'})
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw Exception('GitHub answered ${r.statusCode}');
    return newestUpdate(jsonDecode(utf8.decode(r.bodyBytes)) as List, current, assetKindForPlatform());
  }

  @override
  Future<bool> open(UpdateInfo update) => launchUrl(update.download, mode: LaunchMode.externalApplication);
}

/// Used in tests: never online, never anything to install.
class NoUpdater extends Updater {
  @override
  bool get supported => false;
  @override
  Future<String> currentVersion() async => '';
  @override
  Future<UpdateInfo?> check() async => null;
  @override
  Future<bool> open(UpdateInfo update) async => false;
}
