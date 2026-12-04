import 'package:flutter_test/flutter_test.dart';
import 'package:smart_student_ai/dictation_highlight.dart';

void main() {
  group('buildDictationHighlight', () {
    test('marks a clean read as fully matched', () {
      final highlight = buildDictationHighlight(
        'The cat sat on the mat.',
        'the cat sat on the mat',
      );

      expect(highlight.matchedCount, 6);
      expect(highlight.changedCount, 0);
      expect(highlight.missedWords, isEmpty);
      expect(highlight.extraWords, isEmpty);
      expect(highlight.accuracy, 100);
      expect(highlight.isPerfect, isTrue);
      expect(
        highlight.expected.every((word) => word.status == WordStatus.matched),
        isTrue,
      );
    });

    test('marks a substituted word as changed on both sides', () {
      final highlight = buildDictationHighlight(
        'the cat sat on the mat',
        'the hat sat on the mat',
      );

      expect(highlight.expected[1].status, WordStatus.changed);
      expect(highlight.spoken[1].status, WordStatus.changed);
      expect(highlight.changedPairs, <String>['cat -> hat']);
      expect(highlight.missedWords, isEmpty);
      expect(highlight.accuracy, closeTo(83.33, 0.01));
    });

    test('marks skipped words as missed', () {
      final highlight = buildDictationHighlight(
        'the big cat sat',
        'the cat sat',
      );

      expect(highlight.missedWords, <String>['big']);
      expect(highlight.expected[1].status, WordStatus.missed);
      expect(highlight.expected[1].text, 'big');
      expect(highlight.accuracy, closeTo(75, 0.01));
    });

    test('marks inserted words as extra', () {
      final highlight = buildDictationHighlight(
        'the cat sat',
        'the big cat sat',
      );

      expect(highlight.extraWords, <String>['big']);
      expect(highlight.spoken[1].status, WordStatus.extra);
      expect(highlight.accuracy, closeTo(75, 0.01));
    });

    test('keeps original casing and accents for display', () {
      final highlight = buildDictationHighlight(
        'Le café est très bon',
        'le cafe est tres bon',
      );

      expect(highlight.expected.first.text, 'Le');
      expect(highlight.expected[1].text, 'café');
      expect(highlight.expected[3].text, 'très');
      expect(highlight.accuracy, 100);
    });

    test('handles an empty passage', () {
      final highlight = buildDictationHighlight('', 'hello world');

      expect(highlight.expected, isEmpty);
      expect(highlight.spoken.length, 2);
      expect(highlight.extraWords.length, 2);
      expect(highlight.accuracy, 0);
      expect(highlight.isEmpty, isFalse);
    });

    test('handles empty speech as all missed', () {
      final highlight = buildDictationHighlight('one two three', '');

      expect(highlight.missedWords, <String>['one', 'two', 'three']);
      expect(highlight.extraWords, isEmpty);
      expect(highlight.accuracy, 0);
    });

    test('reports perfect false when nothing was read', () {
      final highlight = buildDictationHighlight('hello', '');

      expect(highlight.isPerfect, isFalse);
    });

    test('keeps extra words in reading order', () {
      final highlight = buildDictationHighlight(
        'alpha beta',
        'alpha one two beta',
      );

      expect(highlight.extraWords, <String>['one', 'two']);
      expect(highlight.spoken[1].status, WordStatus.extra);
      expect(highlight.spoken[2].status, WordStatus.extra);
    });
  });
}
