import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:smart_student_ai/dictation_monitor.dart';

/// Plays the short sound and vibration that tell the reader to correct
/// themselves: a double buzz for a wrong or skipped word, a single buzz for an
/// added word.
class DictationFeedback {
  DictationFeedback._();

  static const MethodChannel _channel = MethodChannel(
    'smart_student_ai/feedback',
  );

  static bool enabled = true;

  static Future<void> play(DictationCue cue) async {
    if (!enabled || kIsWeb) return;
    await Future.wait<void>(<Future<void>>[_sound(cue), _haptics(cue)]);
  }

  static Future<void> _sound(DictationCue cue) async {
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>('play', <String, String>{
          'cue': cue.name,
        });
      } catch (error) {
        debugPrint('DictationFeedback: sound failed: $error');
      }
      return;
    }

    if (Platform.isIOS || Platform.isMacOS) {
      try {
        await SystemSound.play(
          cue == DictationCue.error
              ? SystemSoundType.alert
              : SystemSoundType.click,
        );
      } catch (error) {
        debugPrint('DictationFeedback: sound failed: $error');
      }
    }
  }

  static Future<void> _haptics(DictationCue cue) async {
    if (!(Platform.isAndroid || Platform.isIOS)) return;
    try {
      if (cue == DictationCue.error) {
        await HapticFeedback.heavyImpact();
        await Future<void>.delayed(const Duration(milliseconds: 130));
        await HapticFeedback.heavyImpact();
      } else {
        await HapticFeedback.mediumImpact();
      }
    } catch (error) {
      debugPrint('DictationFeedback: haptics failed: $error');
    }
  }
}
