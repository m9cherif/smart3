import 'package:smart_student_ai/text_normalizer.dart';

/// The kinds of live feedback the dictation monitor can raise.
///
/// Each one maps to a different sound and vibration so the reader can tell a
/// wrong word from a skipped word or an added word without looking.
enum DictationCue { wrong, missed, added }

/// Watches the growing realtime transcript and reports the first mistake or
/// added word as soon as it is final.
///
/// The last word of a hypothesis is ignored because speech recognizers keep
/// rewriting it; it is evaluated once a following word arrives or at the end
/// (see [flush]).
class DictationMonitor {
  DictationMonitor({
    required String expectedText,
    this.minCueGap = const Duration(milliseconds: 400),
    DateTime Function()? clock,
  }) : _expected = TextNormalizer.tokenize(expectedText),
       _clock = clock ?? DateTime.now;

  final List<String> _expected;
  final Duration minCueGap;
  final DateTime Function() _clock;

  /// Spoken words already judged.
  int _checked = 0;

  /// Expected words already consumed by the alignment.
  int _cursor = 0;

  DateTime? _lastCueAt;

  /// Returns the cue to play for this update, or null when the reader is still
  /// on track, the outcome is not final yet, or the previous cue just fired.
  DictationCue? update(String spokenText) {
    if (_expected.isEmpty) return null;

    final spoken = TextNormalizer.tokenize(spokenText);
    if (spoken.length < _checked) {
      // The recognizer restarted or trimmed its hypothesis.
      _checked = 0;
      _cursor = 0;
    }

    return _judge(spoken, spoken.length - 1);
  }

  /// Evaluates every remaining word (including the last, provisional one).
  DictationCue? flush(String spokenText) {
    if (_expected.isEmpty) return null;
    final spoken = TextNormalizer.tokenize(spokenText);
    if (spoken.length < _checked) {
      _checked = 0;
      _cursor = 0;
    }
    return _judge(spoken, spoken.length);
  }

  DictationCue? _judge(List<String> spoken, int finalized) {
    if (finalized <= _checked) return null;

    var wrong = false;
    var missed = false;
    var added = false;

    while (_checked < finalized) {
      final spokenWord = spoken[_checked];

      // The reader is on track.
      if (_cursor < _expected.length && _expected[_cursor] == spokenWord) {
        _cursor++;
        _checked++;
        continue;
      }

      // The reader skipped ahead: the spoken word appears later in the
      // passage, so everything between is a missed word.
      final skip = _findExpected(spokenWord, _cursor + 1, _cursor + 4);
      if (skip > _cursor) {
        missed = true;
        _cursor = skip + 1;
        _checked++;
        continue;
      }

      // The reader inserted a word: the next spoken word still matches the
      // word we are waiting for.
      if (_cursor < _expected.length &&
          _checked + 1 < spoken.length &&
          _checked + 1 <= finalized &&
          _expected[_cursor] == spoken[_checked + 1]) {
        added = true;
        _checked++;
        continue;
      }

      // A different word was read in place of the expected one.
      if (_cursor < _expected.length) {
        wrong = true;
        _cursor++;
        _checked++;
        continue;
      }

      // The transcript ran past the end of the passage.
      added = true;
      _checked++;
    }

    if (!wrong && !missed && !added) return null;

    final now = _clock();
    final last = _lastCueAt;
    if (last != null && now.difference(last) < minCueGap) return null;
    _lastCueAt = now;

    if (wrong) return DictationCue.wrong;
    if (missed) return DictationCue.missed;
    return DictationCue.added;
  }

  int _findExpected(String word, int from, int until) {
    for (var i = from; i < until && i < _expected.length; i++) {
      if (_expected[i] == word) return i;
    }
    return -1;
  }

  void reset() {
    _checked = 0;
    _cursor = 0;
    _lastCueAt = null;
  }
}
