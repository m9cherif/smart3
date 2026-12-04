import 'dart:math';

import 'package:smart_student_ai/text_normalizer.dart';

/// The kinds of live feedback the dictation monitor can raise.
enum DictationCue { error, added }

enum _OpKind { match, substitution, missed, extra }

class _Op {
  const _Op(this.spokenIndex, this.kind);

  final int spokenIndex;
  final _OpKind kind;
}

/// Watches the growing realtime transcript and reports the first mistake or
/// added word as soon as it is final.
///
/// The last word of a hypothesis is ignored because speech recognizers keep
/// rewriting it; it is evaluated once a following word arrives or at the end
/// (see [flush]).
class DictationMonitor {
  DictationMonitor({
    required String expectedText,
    this.minCueGap = const Duration(milliseconds: 700),
    DateTime Function()? clock,
  }) : _expected = TextNormalizer.tokenize(expectedText),
       _clock = clock ?? DateTime.now;

  final List<String> _expected;
  final Duration minCueGap;
  final DateTime Function() _clock;

  int _evaluated = 0;
  DateTime? _lastCueAt;

  /// Returns the cue to play for this update, or null when the reader is still
  /// on track, the outcome is not final yet, or the previous cue just fired.
  DictationCue? update(String spokenText) {
    if (_expected.isEmpty) return null;

    final spoken = TextNormalizer.tokenize(spokenText);
    if (spoken.length < _evaluated) {
      // The recognizer restarted or trimmed its hypothesis.
      _evaluated = 0;
    }

    return _evaluate(spoken, spoken.length - 1);
  }

  /// Evaluates every remaining word (including the last, provisional one).
  DictationCue? flush(String spokenText) {
    if (_expected.isEmpty) return null;
    final spoken = TextNormalizer.tokenize(spokenText);
    if (spoken.length <= _evaluated) return null;
    return _evaluate(spoken, spoken.length);
  }

  DictationCue? _evaluate(List<String> spoken, int finalized) {
    if (finalized <= _evaluated) return null;

    var sawError = false;
    var sawExtra = false;
    for (final op in _align(spoken)) {
      if (op.spokenIndex < _evaluated || op.spokenIndex >= finalized) {
        continue;
      }
      switch (op.kind) {
        case _OpKind.match:
          break;
        case _OpKind.substitution || _OpKind.missed:
          sawError = true;
        case _OpKind.extra:
          sawExtra = true;
      }
    }

    _evaluated = finalized;
    if (!sawError && !sawExtra) return null;

    final now = _clock();
    final last = _lastCueAt;
    if (last != null && now.difference(last) < minCueGap) return null;
    _lastCueAt = now;
    return sawError ? DictationCue.error : DictationCue.added;
  }

  void reset() {
    _evaluated = 0;
    _lastCueAt = null;
  }

  /// Word-level alignment of the tail of the passage against the transcript.
  ///
  /// Only a small window around the last evaluated word is compared so that
  /// long passages stay cheap to score on every partial result.
  List<_Op> _align(List<String> spoken) {
    final sStart = max(0, _evaluated - 1);
    final eStart = max(0, _evaluated - 1);
    final sEnd = spoken.length;
    final eEnd = min(
      _expected.length,
      eStart + (sEnd - sStart) + 10,
    );

    final spokenSlice = spoken.sublist(sStart, sEnd);
    final expectedSlice = _expected.sublist(eStart, eEnd);
    final rows = expectedSlice.length + 1;
    final columns = spokenSlice.length + 1;
    final matrix = List<List<int>>.generate(
      rows,
      (_) => List<int>.filled(columns, 0),
    );

    for (var row = 0; row < rows; row++) {
      matrix[row][0] = row;
    }
    for (var column = 0; column < columns; column++) {
      matrix[0][column] = column;
    }

    for (var row = 1; row < rows; row++) {
      for (var column = 1; column < columns; column++) {
        final cost = expectedSlice[row - 1] == spokenSlice[column - 1] ? 0 : 1;
        matrix[row][column] = min(
          matrix[row - 1][column] + 1,
          min(
            matrix[row][column - 1] + 1,
            matrix[row - 1][column - 1] + cost,
          ),
        );
      }
    }

    final ops = <_Op>[];
    var row = expectedSlice.length;
    var column = spokenSlice.length;
    while (row > 0 || column > 0) {
      if (row > 0 && column > 0) {
        final cost = expectedSlice[row - 1] == spokenSlice[column - 1] ? 0 : 1;
        if (matrix[row][column] == matrix[row - 1][column - 1] + cost) {
          ops.add(
            _Op(
              sStart + column - 1,
              cost == 0 ? _OpKind.match : _OpKind.substitution,
            ),
          );
          row -= 1;
          column -= 1;
          continue;
        }
      }
      if (row > 0 && matrix[row][column] == matrix[row - 1][column] + 1) {
        ops.add(_Op(sStart + column, _OpKind.missed));
        row -= 1;
        continue;
      }
      if (column > 0) {
        ops.add(_Op(sStart + column - 1, _OpKind.extra));
        column -= 1;
      }
    }
    return ops;
  }
}
