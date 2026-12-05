import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

/// A text extraction returned by the keyless OCR router.
@immutable
class OcrRouterResult {
  const OcrRouterResult({
    required this.text,
    required this.provider,
    required this.score,
    required this.elapsedMs,
  });

  final String text;
  final String provider;
  final double score;
  final int elapsedMs;

  bool get hasText => text.trim().isNotEmpty;
}

/// Client for the smart.chrif.net `/ocr` router.
///
/// The router tries several free OCR engines (OCR.space, Tesseract, ...),
/// scores each result and returns the best one. The app never needs an OCR
/// key. When the router is unreachable the caller falls back to AI vision.
class OcrRouterService {
  OcrRouterService._();

  static final OcrRouterService instance = OcrRouterService._();

  static const String baseUrl = String.fromEnvironment(
    'OCR_BASE_URL',
    defaultValue: 'https://smart.chrif.net/ocr',
  );

  /// Keep uploads small: OCR.space's free tier rejects files over ~1 MB and
  /// smaller images are faster to scan.
  static const int _maxUploadBytes = 1000 * 1024;
  static const int _maxSide = 2400;
  static const int _shrinkThreshold = 900 * 1024;

  /// Why the last [readImage] call failed, when it did. Callers use this to
  /// show a useful message instead of a generic failure.
  String? lastError;
  int? lastStatus;

  /// Extracts text from an image. Returns `null` when the router cannot help,
  /// so callers can try their own offline / AI fallback.
  Future<OcrRouterResult?> readImage(
    String filePath, {
    String language = 'auto',
  }) async {
    lastError = null;
    lastStatus = null;
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        debugPrint('OcrRouter: file not found: $filePath');
        lastError = 'Image file not found.';
        return null;
      }

      var bytes = await file.readAsBytes();
      if (bytes.isEmpty) return null;

      var mime = _mimeFor(filePath);
      if (bytes.length > _shrinkThreshold) {
        final shrunk = await compute(_shrinkForUpload, bytes);
        if (shrunk != null) {
          bytes = shrunk;
          mime = 'image/jpeg';
        }
      }

      final started = DateTime.now();
      http.Response? response;
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          response = await http
              .post(
                Uri.parse(baseUrl),
                headers: const {
                  'Accept': 'application/json',
                  'Content-Type': 'application/json',
                },
                body: jsonEncode({
                  'image_base64': base64Encode(bytes),
                  'mime': mime,
                  'language': language,
                }),
              )
              .timeout(const Duration(seconds: 90));
        } catch (error) {
          debugPrint('OcrRouter: attempt ${attempt + 1} failed: $error');
          response = null;
        }

        final status = response?.statusCode;
        final transient =
            response == null ||
            status == 413 ||
            status == 429 ||
            status! >= 500;
        if (!transient || attempt == 1) break;

        // Retry once with a smaller image before giving up: oversized or
        // slow uploads are the most common cause of a failed scan.
        final smaller = await compute(_shrinkAggressive, bytes);
        if (smaller == null || smaller.isEmpty) break;
        bytes = smaller;
        mime = 'image/jpeg';
      }

      final elapsed = DateTime.now().difference(started).inMilliseconds;

      if (response == null) {
        lastError = 'OCR service is unreachable. Check your connection.';
        return null;
      }

      if (response.statusCode != 200) {
        debugPrint(
          'OcrRouter: HTTP ${response.statusCode} '
          '${response.body.length > 220 ? response.body.substring(0, 220) : response.body}',
        );
        lastStatus = response.statusCode;
        lastError =
            _errorFromBody(response.body) ??
            'OCR service returned HTTP ${response.statusCode}.';
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
        debugPrint('OcrRouter: router reported no result');
        lastStatus = response.statusCode;
        lastError =
            _errorFromBody(response.body) ?? 'OCR could not read this image.';
        return null;
      }

      final text = (decoded['text'] ?? '').toString().trim();
      if (text.isEmpty) return null;

      final result = OcrRouterResult(
        text: text,
        provider: (decoded['provider'] ?? 'router').toString(),
        score: (decoded['score'] as num?)?.toDouble() ?? 0,
        elapsedMs: (decoded['elapsed_ms'] as num?)?.toInt() ?? elapsed,
      );
      debugPrint(
        'OcrRouter: ${result.provider} won '
        '(score ${result.score}, ${result.elapsedMs} ms, ${text.length} chars)',
      );
      return result;
    } catch (e) {
      debugPrint('OcrRouter: request failed: $e');
      lastError = 'OCR service is unreachable. Check your connection.';
      return null;
    }
  }

  /// Pulls a human-readable message out of the router's error envelope.
  String? _errorFromBody(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map && error['message'] is String) {
          final message = (error['message'] as String).trim();
          if (message.isNotEmpty) return message;
        }
      }
    } catch (_) {
      // Not JSON; fall through.
    }
    return null;
  }

  String _mimeFor(String path) {
    switch (p.extension(path).toLowerCase()) {
      case '.png':
        return 'image/png';
      case '.webp':
        return 'image/webp';
      case '.bmp':
        return 'image/bmp';
      case '.gif':
        return 'image/gif';
      case '.heic':
        return 'image/heic';
      default:
        return 'image/jpeg';
    }
  }
}

/// Runs on a background isolate: a second, more aggressive pass used when the
/// first upload failed or timed out.
Uint8List? _shrinkAggressive(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    var image = decoded;
    const maxSide = 1200;
    if (image.width > maxSide || image.height > maxSide) {
      image = image.width >= image.height
          ? img.copyResize(image, width: maxSide)
          : img.copyResize(image, height: maxSide);
    }
    var quality = 74;
    var out = Uint8List.fromList(img.encodeJpg(image, quality: quality));
    while (out.length > 400 * 1024 && quality > 45) {
      quality -= 8;
      out = Uint8List.fromList(img.encodeJpg(image, quality: quality));
    }
    return out;
  } catch (_) {
    return null;
  }
}

/// Runs on a background isolate: downscales and re-encodes an oversized photo
/// so the upload stays under the router limit.
Uint8List? _shrinkForUpload(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;

    var image = decoded;
    if (image.width > OcrRouterService._maxSide ||
        image.height > OcrRouterService._maxSide) {
      image = image.width >= image.height
          ? img.copyResize(image, width: OcrRouterService._maxSide)
          : img.copyResize(image, height: OcrRouterService._maxSide);
    }

    var quality = 88;
    var out = Uint8List.fromList(img.encodeJpg(image, quality: quality));
    while (out.length > OcrRouterService._maxUploadBytes && quality > 50) {
      quality -= 8;
      out = Uint8List.fromList(img.encodeJpg(image, quality: quality));
    }
    return out;
  } catch (_) {
    return null;
  }
}
