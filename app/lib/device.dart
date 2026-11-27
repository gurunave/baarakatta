// Small things the app asks of the device: keep the screen on, and hand text
// to another app (WhatsApp, SMS, email) through the system share sheet.

import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

abstract class Device {
  /// Stops the screen dimming and locking while [on].
  void keepAwake(bool on);

  /// Whether sharing opens a chooser of apps here. Desktop Linux has none.
  bool get canShare;

  /// Returns false if the share sheet could not be shown.
  Future<bool> share(String text);
}

class RealDevice extends Device {
  @override
  void keepAwake(bool on) {
    WakelockPlus.toggle(enable: on).catchError((_) {});
  }

  @override
  bool get canShare => kIsWeb || defaultTargetPlatform != TargetPlatform.linux;

  @override
  Future<bool> share(String text) async {
    try {
      final result = await SharePlus.instance.share(ShareParams(text: text));
      return result.status != ShareResultStatus.unavailable;
    } catch (_) {
      return false;
    }
  }
}

/// Used in tests.
class FakeDevice extends Device {
  bool awake = false;
  final shared = <String>[];
  @override
  void keepAwake(bool on) => awake = on;
  @override
  bool get canShare => true;
  @override
  Future<bool> share(String text) async {
    shared.add(text);
    return true;
  }
}
