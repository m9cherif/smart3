import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// One transcription returned by the smart.chrif.net `/stt` router.
@immutable
class SttRouterResult {
  const SttRouterResult({
    required this.text,
    required this.provider,
    required this.latencyMs,
  });

  final String text;
  final String provider;
  final int latencyMs;

  bool get hasText => text.trim().isNotEmpty;
}

/// Client for the realtime speech-to-text router.
///
/// The router tries the self-hosted Tarteel Whisper model first for Arabic,
/// then multilingual Whisper backends, so the app never needs an STT key.
/// When the router is unreachable the caller keeps its direct fallback.
class SttRouterService {
  SttRouterService._();

  static final SttRouterService instance = SttRouterService._();

  static const String baseUrl = String.fromEnvironment(
    'STT_BASE_URL',
    defaultValue: 'https://smart.chrif.net/stt',
  );

  /// Transcribes a recorded file (WAV/MP3/OGG) through the router.
  Future<SttRouterResult?> transcribeFile(
    File file, {
    String language = 'ar',
    Duration timeout = const Duration(seconds: 60),
  }) async {
    try {
      if (!await file.exists()) return null;
      final request = http.MultipartRequest('POST', Uri.parse(baseUrl))
        ..fields['language'] = language
        ..files.add(await http.MultipartFile.fromPath('file', file.path));
      final streamed = await request.send().timeout(timeout);
      final response = await http.Response.fromStream(streamed);
      return _parse(response);
    } catch (e) {
      debugPrint('SttRouter: file request failed: $e');
      return null;
    }
  }

  /// Transcribes one realtime segment. [pcm16] is raw 16-bit little-endian
  /// mono PCM at [sampleRate]; it is converted to float32 (the app.py format)
  /// before upload.
  Future<SttRouterResult?> transcribePcm16(
    Uint8List pcm16, {
    int sampleRate = 16000,
    String language = 'ar',
    Duration timeout = const Duration(seconds: 25),
  }) async {
    if (pcm16.length < 640) return null;
    try {
      final f32 = pcm16ToFloat32Bytes(pcm16);
      final response = await http
          .post(
            Uri.parse(baseUrl),
            headers: {
              'Content-Type': 'application/octet-stream',
              'X-Audio-Format': 'pcm_f32',
              'X-Sample-Rate': '$sampleRate',
              'X-Language': language,
              'Accept': 'application/json',
            },
            body: f32,
          )
          .timeout(timeout);
      return _parse(response);
    } catch (e) {
      debugPrint('SttRouter: segment request failed: $e');
      return null;
    }
  }

  SttRouterResult? _parse(http.Response response) {
    if (response.statusCode != 200) {
      debugPrint('SttRouter: HTTP ${response.statusCode}');
      return null;
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      return null;
    }
    final text = (decoded['text'] ?? '').toString().trim();
    final router = decoded['x_router'];
    final latency = router is Map
        ? ((router['latency_ms'] as num?)?.toInt() ?? 0)
        : 0;
    final result = SttRouterResult(
      text: text,
      provider: (decoded['provider'] ?? 'router').toString(),
      latencyMs: latency,
    );
    debugPrint(
      'SttRouter: ${result.provider} ${result.latencyMs} ms '
      '(${result.text.length} chars)',
    );
    return result;
  }
}

/// Converts raw little-endian 16-bit PCM to little-endian float32 PCM,
/// the format the Tarteel worker and the original app.py speak.
Uint8List pcm16ToFloat32Bytes(Uint8List pcm16) {
  final count = pcm16.length ~/ 2;
  final out = Float32List(count);
  final view = ByteData.sublistView(pcm16);
  for (var i = 0; i < count; i++) {
    out[i] = view.getInt16(i * 2, Endian.little) / 32768.0;
  }
  return out.buffer.asUint8List(0, count * 4);
}
