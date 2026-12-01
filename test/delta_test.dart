import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_student_ai/update/delta.dart';

Uint8List randomBytes(int length, int seed) {
  final rnd = Random(seed);
  return Uint8List.fromList(List<int>.generate(length, (_) => rnd.nextInt(256)));
}

void main() {
  test('identical files produce a tiny patch that rebuilds them', () {
    final old = randomBytes(200 * 1024, 1);
    final patch = buildDelta(old, Uint8List.fromList(old));
    expect(patch.length, lessThan(2048));
    expect(applyDelta(old, patch), equals(old));
  });

  test('small change in a large file downloads only the change', () {
    final old = randomBytes(4 * 1024 * 1024, 2);
    final neu = Uint8List.fromList(old);
    // Flip a 4 KB region in the middle.
    for (var i = 1000 * 1024; i < 1004 * 1024; i++) {
      neu[i] = (neu[i] + 1) & 0xFF;
    }
    final patch = buildDelta(old, neu);
    expect(applyDelta(old, patch), equals(neu));
    expect(patch.length, lessThan(old.length ~/ 4));
  });

  test('inserted and deleted blocks still match surrounding content', () {
    final old = randomBytes(3 * 1024 * 1024, 3);
    final shifted = BytesBuilder()
      ..add(Uint8List.sublistView(old, 0, 700 * 1024))
      ..add(randomBytes(50 * 1024, 4))
      ..add(Uint8List.sublistView(old, 700 * 1024));
    final neu = shifted.takeBytes();
    final patch = buildDelta(old, neu);
    expect(applyDelta(old, patch), equals(neu));
    expect(patch.length, lessThan(neu.length ~/ 3));
  });

  test('new file that shares nothing with the old one still round-trips', () {
    final old = randomBytes(100 * 1024, 5);
    final neu = randomBytes(120 * 1024, 6);
    final patch = buildDelta(old, neu);
    expect(applyDelta(old, patch), equals(neu));
  });

  test('empty and single-byte edge cases', () {
    final empty = Uint8List(0);
    final one = Uint8List.fromList([42]);

    expect(applyDelta(empty, buildDelta(empty, empty)), isEmpty);
    expect(applyDelta(empty, buildDelta(empty, one)), equals(one));
    expect(applyDelta(one, buildDelta(one, empty)), isEmpty);
    expect(applyDelta(one, buildDelta(one, one)), equals(one));
  });

  test('a patch against the wrong old file is rejected', () {
    final old = randomBytes(300 * 1024, 7);
    final other = randomBytes(300 * 1024, 8);
    final neu = Uint8List.fromList(old);
    neu[1000] = 9;
    final patch = buildDelta(old, neu);
    expect(() => applyDelta(other, patch), throwsStateError);
  });

  test('corrupted patches are rejected', () {
    final old = randomBytes(300 * 1024, 9);
    final neu = Uint8List.fromList(old);
    neu[10] = 77;
    final patch = buildDelta(old, neu);
    expect(() => applyDelta(old, Uint8List.fromList([1, 2, 3])),
        throwsStateError);
    final flipped = Uint8List.fromList(patch);
    flipped[corruptIndex(flipped)] ^= 0xFF;
    expect(() => applyDelta(old, flipped), throwsA(isA<StateError>()));
  });

  test('structured (highly repetitive) content deltas well', () {
    // Mimics an APK: long runs of zeros plus a payload that shifts.
    final old = Uint8List(2 * 1024 * 1024);
    final rnd = Random(10);
    for (var i = 0; i < old.length; i += 4096) {
      old[i] = rnd.nextInt(256);
    }
    final neu = BytesBuilder()
      ..add(randomBytes(64 * 1024, 11))
      ..add(Uint8List.sublistView(old));
    final rebuilt = neu.takeBytes();
    final patch = buildDelta(old, rebuilt);
    expect(applyDelta(old, patch), equals(rebuilt));
    expect(patch.length, lessThan(rebuilt.length ~/ 8));
  });

  test('streaming applyDeltaToFile matches in-memory applyDelta', () async {
    final dir = await Directory.systemTemp.createTemp('delta_test');
    try {
      final old = randomBytes(4 * 1024 * 1024, 12);
      final neu = Uint8List.fromList(old);
      for (var i = 1500 * 1024; i < 1510 * 1024; i++) {
        neu[i] = (neu[i] + 3) & 0xFF;
      }
      final patch = buildDelta(old, neu);

      final oldFile = File('${dir.path}/old.apk');
      final newFile = File('${dir.path}/new.apk');
      await oldFile.writeAsBytes(old);

      await applyDeltaToFile(
        oldPath: oldFile.path,
        patch: patch,
        newPath: newFile.path,
      );

      expect(await newFile.readAsBytes(), equals(neu));
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('streaming applyDeltaToFile rejects a wrong old file', () async {
    final dir = await Directory.systemTemp.createTemp('delta_test2');
    try {
      final old = randomBytes(200 * 1024, 13);
      final other = randomBytes(200 * 1024, 14);
      final patch = buildDelta(old, Uint8List.fromList(old));
      final oldFile = File('${dir.path}/other.apk');
      final newFile = File('${dir.path}/new.apk');
      await oldFile.writeAsBytes(other);
      await expectLater(
        applyDeltaToFile(
          oldPath: oldFile.path,
          patch: patch,
          newPath: newFile.path,
        ),
        throwsA(isA<StateError>()),
      );
    } finally {
      await dir.delete(recursive: true);
    }
  });
}

int corruptIndex(Uint8List bytes) {
  // Corrupt somewhere past the gzip header so the decode actually fails.
  return bytes.length > 40 ? 40 : bytes.length - 1;
}
