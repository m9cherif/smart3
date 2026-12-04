import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:smart_student_ai/ai_service.dart';
import 'package:smart_student_ai/app_controller.dart';
import 'package:smart_student_ai/app_strings.dart';
import 'package:smart_student_ai/stt_router_service.dart';

class SpeechService {
  SpeechService._internal();

  static final SpeechService instance = SpeechService._internal();

  // Factory constructor for backward compatibility
  factory SpeechService() => instance;

  final AudioRecorder _recorder = AudioRecorder();
  bool _isAiRecording = false;

  // Keyless on-device recognizer (Android/iOS/Windows/macOS). No account,
  // no API key and no server round-trip: realtime partials come straight
  // from the platform SpeechRecognizer.
  final SpeechToText _device = SpeechToText();
  bool _deviceReady = false;
  bool _deviceActive = false;
  Completer<String>? _deviceCompleter;

  // Realtime capture state.
  StreamSubscription<Uint8List>? _rtSub;
  final List<int> _rtChunk = <int>[];
  bool _rtActive = false;
  bool _rtVoiced = false;
  int _rtQuietSamples = 0;
  String _rtText = '';
  String? _rtError;
  ValueChanged<String>? _rtOnText;
  Future<void> _rtPending = Future<void>.value();
  Timer? _rtTimer;

  static String _langCode(Locale? locale) {
    final code = (locale?.languageCode ?? '').toLowerCase();
    if (code.startsWith('ar')) return 'ar';
    if (code.startsWith('fr')) return 'fr';
    return 'en';
  }

  static String _localeId(String language) {
    switch (language) {
      case 'ar':
        return 'ar_SA';
      case 'fr':
        return 'fr_FR';
      default:
        return 'en_US';
    }
  }

  Future<bool> _initDevice() async {
    if (_deviceReady) return true;
    try {
      _deviceReady = await _device.initialize(
        onError: (SpeechRecognitionError error) {
          debugPrint('Device STT error: ${error.errorMsg}');
          final completer = _deviceCompleter;
          if (completer != null && !completer.isCompleted) {
            completer.completeError(
              AiException('Device STT: ${error.errorMsg}'),
            );
          }
        },
        onStatus: (String status) => debugPrint('Device STT status: $status'),
      );
    } catch (error) {
      debugPrint('Device STT unavailable: $error');
      _deviceReady = false;
    }
    return _deviceReady;
  }

  /// Streams the platform recognizer's partial results. Throws when the
  /// device has no recognizer, so callers can fall back to the router.
  ///
  /// In [continuous] mode the platform session is restarted after every
  /// pause/final result instead of ending the dictation, and the new
  /// hypothesis is merged with the text already captured. This keeps a
  /// session alive when the reader pauses to think.
  Future<String> _recordWithDevice(
    Duration maxDuration,
    String language,
    ValueChanged<String> onText, {
    bool continuous = false,
  }) async {
    _rtActive = true;
    _deviceActive = true;
    _rtText = '';
    _rtOnText = onText;

    final deadline = DateTime.now().add(maxDuration);
    try {
      while (_deviceActive) {
        final remaining = deadline.difference(DateTime.now());
        if (remaining <= Duration.zero) break;

        final segment = await _listenDeviceSegment(remaining, language, onText);
        if (!_deviceActive || !continuous) break;

        if (segment.trim().isEmpty) {
          // The recognizer timed out without speech; wait briefly so a silent
          // stretch does not spin the platform recognizer.
          await Future<void>.delayed(const Duration(milliseconds: 400));
        }
      }
    } finally {
      _deviceActive = false;
      _rtActive = false;
      _deviceCompleter = null;
      try {
        await _device.stop();
      } catch (_) {
        // Recognizer may already be idle.
      }
    }
    return _rtText.trim();
  }

  Future<String> _listenDeviceSegment(
    Duration listenFor,
    String language,
    ValueChanged<String> onText,
  ) async {
    final before = _rtText;
    final completer = Completer<String>();
    _deviceCompleter = completer;

    void finish(String value) {
      if (!completer.isCompleted) completer.complete(value);
    }

    try {
      await _device.listen(
        onResult: (SpeechRecognitionResult result) {
          final text = result.recognizedWords.trim();
          if (text.isNotEmpty) {
            _rtText = _mergeTranscript(before, text);
            _rtOnText?.call(_rtText);
          }
          if (result.finalResult) finish(text);
        },
        listenOptions: SpeechListenOptions(
          localeId: _localeId(language),
          listenFor: listenFor,
          // A longer silence window means a short pause no longer ends the
          // session on Android.
          pauseFor: const Duration(seconds: 8),
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.dictation,
        ),
      );
    } catch (error) {
      debugPrint('Device STT listen failed: $error');
      finish('');
      return '';
    }

    final text = await completer.future.timeout(
      listenFor + const Duration(seconds: 2),
      onTimeout: () {
        _device.stop();
        return '';
      },
    );

    if (_deviceActive) {
      try {
        await _device.stop();
      } catch (_) {
        // Recognizer may already be idle.
      }
    }
    return text;
  }

  /// Joins a new hypothesis to the text captured so far, removing the words
  /// the recognizer repeats when it restarts.
  static String _mergeTranscript(String base, String addition) {
    final b = base.trim();
    final a = addition.trim();
    if (b.isEmpty) return a;
    if (a.isEmpty) return b;

    final baseWords = b.split(RegExp(r'\s+'));
    final addWords = a.split(RegExp(r'\s+'));
    final limit = math.min(math.min(baseWords.length, addWords.length), 12);
    for (var overlap = limit; overlap > 0; overlap--) {
      var same = true;
      for (var i = 0; i < overlap; i++) {
        if (_normalizeWord(baseWords[baseWords.length - overlap + i]) !=
            _normalizeWord(addWords[i])) {
          same = false;
          break;
        }
      }
      if (same) {
        return <String>[...baseWords, ...addWords.sublist(overlap)].join(' ');
      }
    }
    return '$b $a';
  }

  static String _normalizeWord(String word) => word
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

  static String _currentLangCode() {
    switch (AppController.currentLanguage) {
      case AppLanguage.arabic:
        return 'ar';
      case AppLanguage.french:
        return 'fr';
      case AppLanguage.english:
        return 'en';
    }
  }

  static AppLanguage _appLanguage(Locale? locale) {
    switch (_langCode(locale)) {
      case 'ar':
        return AppLanguage.arabic;
      case 'fr':
        return AppLanguage.french;
      default:
        return AppLanguage.english;
    }
  }

  /// Records one clip and returns its transcription.
  ///
  /// The realtime STT router is tried first; the direct Groq fallback runs
  /// only when the router cannot help.
  Future<String> record({
    Duration duration = const Duration(seconds: 5),
    Locale? locale,
  }) async {
    final language = _langCode(locale);
    if (await _initDevice()) {
      try {
        final text = await _recordWithDevice(duration, language, (_) {});
        return text.trim();
      } catch (error) {
        debugPrint('Device STT failed ($error); using server router.');
      }
    }
    debugPrint('Using router speech recognition...');
    return await _recordWithAiSpeech(duration: duration, locale: locale);
  }

  /// True while a realtime capture is running.
  bool get isRealtimeActive => _rtActive;

  /// Starts a realtime dictation session.
  ///
  /// Audio is streamed as 16-bit PCM, segmented by silence (the same VAD the
  /// Tarteel app.py demo uses), and each segment is transcribed by the router.
  /// [onText] receives the accumulated text after every finished segment.
  Future<String> recordRealtime({
    Duration maxDuration = const Duration(seconds: 60),
    Locale? locale,
    required ValueChanged<String> onText,
  }) async {
    if (_rtActive) {
      await stop();
    }
    if (await _recorder.isRecording()) {
      await _recorder.stop();
    }
    if (!await _recorder.hasPermission()) {
      throw AppStrings(AppController.currentLanguage).micPermissionDenied;
    }

    final language = _currentLangCode();
    if (await _initDevice()) {
      try {
        return await _recordWithDevice(
          maxDuration,
          language,
          onText,
          continuous: true,
        );
      } catch (error) {
        debugPrint('Device STT failed ($error); using server router.');
        if (_rtText.trim().isNotEmpty) return _rtText.trim();
      }
    }

    _rtActive = true;
    _rtVoiced = false;
    _rtQuietSamples = 0;
    _rtText = '';
    _rtError = null;
    _rtOnText = onText;
    _rtChunk.clear();
    _rtPending = Future<void>.value();

    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      ),
    );
    _rtSub = stream.listen(
      _onRealtimeData,
      onError: (Object error) => _rtError = '$error',
    );
    _rtTimer = Timer(maxDuration, () {
      if (_rtActive) stop();
    });

    while (_rtActive) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await _rtPending;
    if (_rtError != null && _rtText.trim().isEmpty) {
      throw AiException(_rtError!);
    }
    return _rtText.trim();
  }

  void _onRealtimeData(Uint8List data) {
    if (!_rtActive) return;
    final samples = data.length ~/ 2;
    if (samples == 0) return;

    final view = ByteData.sublistView(data);
    var sum = 0.0;
    for (var i = 0; i < samples; i++) {
      final value = view.getInt16(i * 2, Endian.little) / 32768.0;
      sum += value * value;
    }
    final rms = math.sqrt(sum / samples);

    _rtChunk.addAll(data);
    if (rms > 0.01) {
      _rtVoiced = true;
      _rtQuietSamples = 0;
    } else if (_rtVoiced) {
      _rtQuietSamples += samples;
    }

    if (!_rtVoiced) {
      // Keep at most ~1 s of leading silence as pre-roll.
      if (_rtChunk.length > 32000) {
        _rtChunk.removeRange(0, _rtChunk.length - 32000);
      }
      return;
    }

    final total = _rtChunk.length ~/ 2;
    if (_rtQuietSamples > 12000 || total > 16000 * 15) {
      _cutRealtimeSegment();
    }
  }

  void _cutRealtimeSegment() {
    if (_rtChunk.length < 640) {
      _rtChunk.clear();
      _rtQuietSamples = 0;
      _rtVoiced = false;
      return;
    }
    var bytes = Uint8List.fromList(_rtChunk);
    _rtChunk.clear();
    _rtQuietSamples = 0;
    _rtVoiced = false;

    // Drop half a second of lead-in silence, like the original app.py.
    if (bytes.length > 32000) {
      bytes = Uint8List.sublistView(bytes, 16000);
    }

    final language = _currentLangCode();
    _rtPending = _rtPending.then((_) async {
      final result = await SttRouterService.instance.transcribePcm16(
        bytes,
        language: language,
      );
      if (result == null || !result.hasText) return;
      _rtText = _rtText.isEmpty ? result.text : '$_rtText ${result.text}';
      _rtOnText?.call(_rtText.trim());
    });
  }

  Future<void> stop() async {
    if (_deviceActive) {
      _deviceActive = false;
      _rtActive = false;
      try {
        await _device.stop();
      } catch (_) {
        // Recognizer may already be idle.
      }
      final completer = _deviceCompleter;
      if (completer != null && !completer.isCompleted) {
        completer.complete(_rtText.trim());
      }
      return;
    }

    if (_rtActive) {
      _rtActive = false;
      _rtTimer?.cancel();
      _rtTimer = null;
      await _rtSub?.cancel();
      _rtSub = null;
      try {
        if (await _recorder.isRecording()) {
          await _recorder.stop();
        }
      } catch (_) {
        // The stream may already be closed.
      }
      _cutRealtimeSegment();
      await _rtPending;
      return;
    }

    if (_isAiRecording) {
      await _recorder.stop();
      _isAiRecording = false;
    }
  }

  Future<String> _recordWithAiSpeech({
    required Duration duration,
    required Locale? locale,
  }) async {
    if (await _recorder.isRecording()) {
      await _recorder.stop();
    }

    if (!await _recorder.hasPermission()) {
      throw AppStrings(AppController.currentLanguage).micPermissionDenied;
    }

    final tempDir = await getTemporaryDirectory();
    final String path = p.join(
      tempDir.path,
      'dictation_${DateTime.now().millisecondsSinceEpoch}.wav',
    );

    const config = RecordConfig(
      encoder: AudioEncoder.wav,
      sampleRate: 16000,
      bitRate: 128000,
    );

    _isAiRecording = true;
    await _recorder.start(config, path: path);

    debugPrint('AI Recording started: $path');

    // Auto-stop after duration
    Timer(duration, () async {
      if (_isAiRecording) {
        await stop();
      }
    });

    // Wait for the recording to finish (either by stop() or timer)
    while (_isAiRecording) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }

    debugPrint('AI Recording finished. Transcribing...');

    final file = File(path);
    String transcription = '';

    final routed = await SttRouterService.instance.transcribeFile(
      file,
      language: _langCode(locale),
    );
    if (routed != null && routed.hasText) {
      transcription = routed.text;
    } else {
      transcription = await AIService.transcribeAudio(
        file,
        language: _appLanguage(locale),
      );
    }
    debugPrint('AI Transcription: $transcription');

    // Clean up
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('Error deleting temp audio file: $e');
    }

    return transcription;
  }
}
