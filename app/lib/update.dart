// In-app updates. The App workflow uploads each new version to the "builds"
// bucket of the Supabase project and lists it in builds.json there. The app
// reads that list and, if a build is newer than the running one, offers to
// download it.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'abi_stub.dart' if (dart.library.ffi) 'abi_io.dart';
import 'config.dart' as config;

const String buildsManifestUrl = '${config.supabaseUrl}/storage/v1/object/public/builds/builds.json';

/// Where anyone can get the app; also the fallback when a build has no file for this device.
const String downloadPageUrl = '${config.inviteBaseUrl}download.html';

class UpdateInfo {
  final String version;

  /// The file for this device, or the release page when there is none.
  final Uri download;
  const UpdateInfo({required this.version, required this.download});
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

/// Which published file suits this device, as named in builds.json.
String? assetKindForPlatform() {
  if (kIsWeb) return null;
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return isAndroidArm32 ? 'android-arm32' : 'android';
    case TargetPlatform.windows:
      return 'windows';
    case TargetPlatform.linux:
      return 'linux';
    default:
      return null;
  }
}

/// Picks the newest build in builds.json that is newer than [current].
/// Returns null when the app is up to date.
UpdateInfo? newestUpdate(Object? manifest, String current, String? assetKind) {
  final builds = manifest is Map ? manifest['builds'] : null;
  if (builds is! List) return null;
  UpdateInfo? best;
  for (final b in builds) {
    if (b is! Map) continue;
    final version = '${b['version'] ?? ''}';
    if (version.isEmpty || compareVersions(version, current) <= 0) continue;
    if (best != null && compareVersions(version, best.version) <= 0) continue;
    final files = b['files'];
    final file = files is Map && assetKind != null ? Uri.tryParse('${files[assetKind] ?? ''}') : null;
    final hasFile = file != null && file.hasScheme;
    best = UpdateInfo(version: version, download: hasFile ? file : Uri.parse(downloadPageUrl));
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

  /// Opens the page where the app can be downloaded.
  Future<bool> openPage() async => false;
}

class GitHubUpdater extends Updater {
  @override
  bool get supported => !kIsWeb;

  @override
  Future<String> currentVersion() async => (await PackageInfo.fromPlatform()).version;

  @override
  Future<UpdateInfo?> check() async {
    final current = await currentVersion();
    final r = await http.get(Uri.parse(buildsManifestUrl)).timeout(const Duration(seconds: 15));
    // Nothing has been published yet: there is nothing newer.
    if (r.statusCode == 400 || r.statusCode == 404) return null;
    if (r.statusCode != 200) throw Exception('The server answered ${r.statusCode}');
    return newestUpdate(jsonDecode(utf8.decode(r.bodyBytes)), current, assetKindForPlatform());
  }

  @override
  Future<bool> open(UpdateInfo update) => launchUrl(update.download, mode: LaunchMode.externalApplication);

  @override
  Future<bool> openPage() => launchUrl(Uri.parse(downloadPageUrl), mode: LaunchMode.externalApplication);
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
