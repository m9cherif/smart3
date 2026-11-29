// Builds an in-app update patch:
//   dart run tool/make_delta.dart <old.apk> <new.apk> <out.delta>
//
// Used by CI on each release so the app can download only the changes
// instead of the full APK.
import 'dart:io';
import 'dart:typed_data';

import 'package:smart_student_ai/update/delta.dart';

void main(List<String> args) {
  if (args.length != 3) {
    stderr.writeln('usage: dart run tool/make_delta.dart <old> <new> <out>');
    exitCode = 64;
    return;
  }
  final oldFile = File(args[0]);
  final newFile = File(args[1]);
  final outPath = args[2];
  if (!oldFile.existsSync() || !newFile.existsSync()) {
    stderr.writeln('input file not found');
    exitCode = 66;
    return;
  }

  final old = Uint8List.fromList(oldFile.readAsBytesSync());
  final neu = Uint8List.fromList(newFile.readAsBytesSync());
  final patch = buildDelta(old, neu);

  // Prove the patch round-trips before publishing it.
  final rebuilt = applyDelta(old, patch);
  if (rebuilt.length != neu.length) {
    stderr.writeln('FATAL: round-trip length mismatch');
    exitCode = 70;
    return;
  }
  for (var i = 0; i < neu.length; i++) {
    if (rebuilt[i] != neu[i]) {
      stderr.writeln('FATAL: round-trip mismatch at byte $i');
      exitCode = 70;
      return;
    }
  }

  File(outPath).writeAsBytesSync(patch);
  final pct = old.isEmpty ? 100 : (patch.length * 100 / neu.length);
  stdout.writeln(
    'old=${old.length} new=${neu.length} patch=${patch.length} '
    '(${pct.toStringAsFixed(1)}% of the full APK)',
  );
}
