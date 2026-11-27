// Spoken announcements ("Your turn", "Asha threw 4"), for players who would
// rather listen than read the screen.

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

abstract class Speaker {
  bool enabled = true;

  /// Whether this device can speak at all.
  bool get supported;
  void say(String text, String locale);
  void stop() {}
}

/// Used in tests and on devices with no speech engine.
class NoSpeech extends Speaker {
  @override
  bool get supported => false;
  @override
  void say(String text, String locale) {}
}

class TtsSpeaker extends Speaker {
  FlutterTts? _tts;
  String? _locale;

  // flutter_tts has no Linux implementation.
  @override
  bool get supported => kIsWeb || defaultTargetPlatform != TargetPlatform.linux;

  @override
  void say(String text, String locale) {
    if (!enabled || !supported) return;
    _say(text, locale);
  }

  Future<void> _say(String text, String locale) async {
    try {
      final tts = _tts ??= FlutterTts();
      if (_locale != locale) {
        // A device without a voice for this language stays silent rather than
        // reading Telugu or Hindi with an English voice.
        final available = await tts.isLanguageAvailable(locale);
        if (available != true && available != 1) return;
        await tts.setLanguage(locale);
        await tts.setSpeechRate(kIsWeb ? .9 : .45);
        _locale = locale;
      }
      await tts.stop();
      await tts.speak(text);
    } catch (_) {
      // Speech is a nicety; a device that cannot speak should not break the game.
    }
  }

  @override
  void stop() {
    try {
      _tts?.stop();
    } catch (_) {}
  }
}
