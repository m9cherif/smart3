import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Binary delta ("only the changes") updater.
///
/// A patch built from an old APK and a new APK contains content-defined
/// chunks copied from the old file plus literal chunks of changed bytes, all
/// gzip-compressed. Applying a patch against the old file rebuilds the new
/// file byte-for-byte (verified with SHA-256), so the app can update by
/// downloading only the diff instead of the full APK.
///
/// Format (before gzip):
///   magic   4 bytes  "SSD1"
///   varint  new file length
///   32 bytes SHA-256 of the new file
///   ops until end of data:
///     varint cmd            (literal? 1 : 0) | (length << 1)
///     copy:     varint oldOffset
///     literal:  `length` raw bytes (from the new file)

const List<int> _magic = [0x53, 0x53, 0x44, 0x31]; // "SSD1"

const int _avgBits = 13; // ~8 KiB average chunk
const int _minChunk = 2 * 1024;
const int _maxChunk = 64 * 1024;

Uint32List? _gearTable;

/// Deterministic 256-entry gear-hash table (splitmix32 seeded).
Uint32List _gear() {
  final cached = _gearTable;
  if (cached != null) return cached;
  final table = Uint32List(256);
  var s = 0x2545F491;
  for (var i = 0; i < 256; i++) {
    s = (s + 0x9E3779B9) & 0xFFFFFFFF;
    var z = s;
    z = ((z ^ (z >> 16)) * 0x21F0AAAD) & 0xFFFFFFFF;
    z = ((z ^ (z >> 15)) * 0x735A2D97) & 0xFFFFFFFF;
    z = (z ^ (z >> 15)) & 0xFFFFFFFF;
    table[i] = z;
  }
  _gearTable = table;
  return table;
}

class _Chunk {
  const _Chunk(this.offset, this.length, this.hash);

  final int offset;
  final int length;
  final int hash;
}

/// Splits [data] into content-defined chunks (gear rolling hash). The same
/// content always chunks identically, so shared regions line up even after
/// insertions or deletions elsewhere in the file.
List<_Chunk> _chunks(Uint8List data) {
  final out = <_Chunk>[];
  if (data.isEmpty) return out;
  final table = _gear();
  const mask = (1 << _avgBits) - 1;
  var start = 0;
  var h = 0;
  for (var i = 0; i < data.length; i++) {
    h = ((h << 1) + table[data[i]]) & 0xFFFFFFFF;
    final len = i - start + 1;
    final boundary =
        (len >= _minChunk && (h & mask) == 0) || len >= _maxChunk;
    if (boundary || i == data.length - 1) {
      out.add(_Chunk(start, len, h));
      start = i + 1;
      h = 0;
    }
  }
  return out;
}

bool _bytesEqual(Uint8List a, int aOff, Uint8List b, int bOff, int len) {
  for (var i = 0; i < len; i++) {
    if (a[aOff + i] != b[bOff + i]) return false;
  }
  return true;
}

class _Op {
  _Op(this.literal, this.a, this.len);

  final bool literal; // literal ? new offset : old offset
  int a;
  int len;
}

void _writeVarint(BytesBuilder b, int value) {
  var v = value;
  final bytes = <int>[];
  do {
    var byte = v & 0x7F;
    v >>= 7;
    if (v != 0) byte |= 0x80;
    bytes.add(byte);
  } while (v != 0);
  b.add(bytes);
}

int _readVarint(Uint8List src, int pos, int end) {
  var result = 0;
  var shift = 0;
  while (true) {
    if (pos >= end) throw const FormatException('truncated varint');
    final byte = src[pos++];
    result |= (byte & 0x7F) << shift;
    if (byte & 0x80 == 0) break;
    shift += 7;
    if (shift > 63) throw const FormatException('varint too long');
  }
  return result;
}

/// Builds a gzip-compressed delta that turns [old] into [neu].
///
/// When the files are identical the patch is tiny; unchanged regions of [neu]
/// are referenced by their position in [old].
Uint8List buildDelta(Uint8List old, Uint8List neu) {
  final map = <int, _Chunk>{};
  for (final c in _chunks(old)) {
    map.putIfAbsent(c.hash, () => c);
  }

  final ops = <_Op>[];
  for (final c in _chunks(neu)) {
    final last = ops.isEmpty ? null : ops.last;
    final hit = map[c.hash];
    if (hit != null &&
        hit.length == c.length &&
        _bytesEqual(old, hit.offset, neu, c.offset, c.length)) {
      if (last != null &&
          !last.literal &&
          last.a + last.len == hit.offset) {
        last.len += c.length;
      } else {
        ops.add(_Op(false, hit.offset, c.length));
      }
    } else {
      if (last != null && last.literal && last.a + last.len == c.offset) {
        last.len += c.length;
      } else {
        ops.add(_Op(true, c.offset, c.length));
      }
    }
  }

  final body = BytesBuilder();
  body.add(_magic);
  _writeVarint(body, neu.length);
  body.add(sha256.convert(neu).bytes);
  for (final op in ops) {
    _writeVarint(body, (op.len << 1) | (op.literal ? 1 : 0));
    if (op.literal) {
      body.add(Uint8List.sublistView(neu, op.a, op.a + op.len));
    } else {
      _writeVarint(body, op.a);
    }
  }
  return Uint8List.fromList(gzip.encode(body.takeBytes()));
}

/// Applies a patch produced by [buildDelta] to [old], returning the new file.
/// Throws [StateError] if the patch does not match [old] or its result fails
/// the embedded SHA-256 check.
Uint8List applyDelta(Uint8List old, Uint8List patch) {
  final raw = _decodePatch(patch);
  final newLen = _readVarint(raw, 4, raw.length);
  var pos = 4 + _varintSize(raw, 4, raw.length) + 32;
  final out = Uint8List(newLen);
  var w = 0;
  while (pos < raw.length) {
    final cmd = _readVarint(raw, pos, raw.length);
    pos += _varintSize(raw, pos, raw.length);
    final len = cmd >> 1;
    if (len < 0 || w + len > newLen) {
      throw StateError('patch overruns output');
    }
    if (cmd & 1 == 1) {
      if (pos + len > raw.length) throw StateError('literal runs past patch end');
      out.setRange(w, w + len, raw, pos);
      pos += len;
    } else {
      final off = _readVarint(raw, pos, raw.length);
      pos += _varintSize(raw, pos, raw.length);
      if (off < 0 || off + len > old.length) {
        throw StateError('copy references bytes outside the current app');
      }
      out.setRange(w, w + len, old, off);
    }
    w += len;
  }
  if (w != newLen) throw StateError('patch produced wrong length');
  _verifySha256(out, _embeddedSha256(raw));
  return out;
}

/// Streams the rebuilt APK to [newPath] instead of holding it in memory.
///
/// The old APK is read on demand via [RandomAccessFile] and the new APK is
/// written incrementally, so patching a ~25 MB APK costs a few hundred KB of
/// Dart heap rather than ~75 MB (which can get the process silently killed on
/// low-memory phones). The written file is verified by streaming SHA-256.
Future<void> applyDeltaToFile({
  required String oldPath,
  required Uint8List patch,
  required String newPath,
}) async {
  final raw = _decodePatch(patch);
  final newLen = _readVarint(raw, 4, raw.length);
  var pos = 4 + _varintSize(raw, 4, raw.length) + 32;
  final expected = _embeddedSha256(raw);

  final old = await File(oldPath).open();
  final newFile = await File(newPath).open(mode: FileMode.write);
  final sink = newFile;
  final buf = Uint8List(64 * 1024);
  var w = 0;
  try {
    while (pos < raw.length) {
      final cmd = _readVarint(raw, pos, raw.length);
      pos += _varintSize(raw, pos, raw.length);
      final len = cmd >> 1;
      if (len < 0 || w + len > newLen) {
        throw StateError('patch overruns output');
      }
      if (cmd & 1 == 1) {
        if (pos + len > raw.length) {
          throw StateError('literal runs past patch end');
        }
        var off = 0;
        while (off < len) {
          final n = len - off < buf.length ? len - off : buf.length;
          buf.setRange(0, n, raw, pos + off);
          await sink.writeFrom(buf, 0, n);
          off += n;
        }
        pos += len;
      } else {
        final srcOff = _readVarint(raw, pos, raw.length);
        pos += _varintSize(raw, pos, raw.length);
        final oldLen = await old.length();
        if (srcOff < 0 || srcOff + len > oldLen) {
          throw StateError('copy references bytes outside the current app');
        }
        await old.setPosition(srcOff);
        var off = 0;
        while (off < len) {
          final n = len - off < buf.length ? len - off : buf.length;
          final got = old.readIntoSync(buf, 0, n);
          if (got <= 0) throw StateError('unexpected end of old APK');
          await sink.writeFrom(buf, 0, got);
          off += got;
        }
      }
      w += len;
    }
    if (w != newLen) throw StateError('patch produced wrong length');
    await sink.flush();
  } finally {
    await old.close();
    await newFile.close();
  }

  // Streaming SHA-256 of the written file against the embedded checksum.
  final digest = await sha256.bind(File(newPath).openRead()).first;
  final actual = digest.bytes;
  for (var i = 0; i < 32; i++) {
    if (actual[i] != expected[i]) {
      throw StateError('checksum mismatch after applying update');
    }
  }
}

/// Decodes and validates a patch: gzip-decompressed, correct magic.
Uint8List _decodePatch(Uint8List patch) {
  final Uint8List raw;
  try {
    raw = Uint8List.fromList(gzip.decode(patch));
  } catch (e) {
    throw StateError('corrupt patch: $e');
  }
  if (raw.length < 4 + 32 ||
      raw[0] != _magic[0] ||
      raw[1] != _magic[1] ||
      raw[2] != _magic[2] ||
      raw[3] != _magic[3]) {
    throw StateError('not a Smart Student AI update patch');
  }
  return raw;
}

/// The 32-byte SHA-256 embedded at the start of a decoded patch.
Uint8List _embeddedSha256(Uint8List raw) {
  final start = 4 + _varintSize(raw, 4, raw.length);
  return Uint8List.sublistView(raw, start, start + 32);
}

void _verifySha256(Uint8List bytes, List<int> expected) {
  final actual = sha256.convert(bytes).bytes;
  for (var i = 0; i < 32; i++) {
    if (actual[i] != expected[i]) {
      throw StateError('checksum mismatch after applying update');
    }
  }
}

int _varintSize(Uint8List src, int pos, int end) {
  var start = pos;
  while (true) {
    if (pos >= end) throw const FormatException('truncated varint');
    if (src[pos++] & 0x80 == 0) break;
  }
  return pos - start;
}
