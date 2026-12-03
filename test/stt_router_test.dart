import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_student_ai/stt_router_service.dart';

void main() {
  test('pcm16ToFloat32Bytes converts little-endian samples', () {
    final pcm = Uint8List.fromList([
      0x00, 0x00, // 0
      0xFF, 0x7F, // 32767
      0x00, 0x80, // -32768
    ]);

    final f32 = pcm16ToFloat32Bytes(pcm);
    expect(f32.length, 12);

    final view = ByteData.sublistView(f32);
    expect(view.getFloat32(0, Endian.little), 0.0);
    expect(
      view.getFloat32(4, Endian.little),
      closeTo(32767 / 32768, 1e-6),
    );
    expect(view.getFloat32(8, Endian.little), -1.0);
  });

  test('pcm16ToFloat32Bytes ignores a trailing odd byte', () {
    final f32 = pcm16ToFloat32Bytes(Uint8List.fromList([0x00, 0x00, 0x01]));
    expect(f32.length, 4);
  });
}
