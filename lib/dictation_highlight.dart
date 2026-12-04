import 'dart:math';

import 'package:smart_student_ai/text_normalizer.dart';

enum WordStatus { matched, changed, missed, extra }

class HighlightedWord {
  const HighlightedWord(this.text, this.status);

  final String text;
  final WordStatus status;
}

class DictationHighlight {
  const DictationHighlight({
    required this.expected,
    required this.spoken,
    required this.matchedCount,
    required this.changedCount,
    required this.missedWords,
    required this.extraWords,
    required this.changedPairs,
    required this.accuracy,
  });

  final List<HighlightedWord> expected;
  final List<HighlightedWord> spoken;
  final int matchedCount;
  final int changedCount;
  final List<String> missedWords;
  final List<String> extraWords;
  final List<String> changedPairs;
  final double accuracy;

  int get expectedWordCount => expected.length;
  int get spokenWordCount => spoken.length;

  bool get isEmpty => expected.isEmpty && spoken.isEmpty;

  bool get isPerfect =>
      expected.isNotEmpty &&
      changedCount == 0 &&
      missedWords.isEmpty &&
      extraWords.isEmpty;
}

final RegExp _wordPattern = RegExp(
  r"[A-Za-z0-9\u00C0-\u024F\u0600-\u06FF\u0750-\u077F]+(?:['\u2019-][A-Za-z0-9\u00C0-\u024F\u0600-\u06FF\u0750-\u077F]+)*",
);

List<String> _displayTokens(String value) =>
    _wordPattern.allMatches(value).map((match) => match[0]!).toList();

DictationHighlight buildDictationHighlight(
  String expectedText,
  String spokenText,
) {
  final expectedNormalized = TextNormalizer.tokenize(expectedText);
  final spokenNormalized = TextNormalizer.tokenize(spokenText);

  var expectedDisplay = _displayTokens(expectedText);
  var spokenDisplay = _displayTokens(spokenText);
  if (expectedDisplay.length != expectedNormalized.length) {
    expectedDisplay = expectedNormalized;
  }
  if (spokenDisplay.length != spokenNormalized.length) {
    spokenDisplay = spokenNormalized;
  }

  final rows = expectedNormalized.length + 1;
  final columns = spokenNormalized.length + 1;

  if (rows == 1 && columns == 1) {
    return const DictationHighlight(
      expected: <HighlightedWord>[],
      spoken: <HighlightedWord>[],
      matchedCount: 0,
      changedCount: 0,
      missedWords: <String>[],
      extraWords: <String>[],
      changedPairs: <String>[],
      accuracy: 0,
    );
  }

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
      final substitutionCost =
          expectedNormalized[row - 1] == spokenNormalized[column - 1] ? 0 : 1;
      matrix[row][column] = min(
        matrix[row - 1][column] + 1,
        min(
          matrix[row][column - 1] + 1,
          matrix[row - 1][column - 1] + substitutionCost,
        ),
      );
    }
  }

  final expectedStatus = List<WordStatus?>.filled(
    expectedNormalized.length,
    null,
  );
  final spokenStatus = List<WordStatus?>.filled(spokenNormalized.length, null);
  final changedPairs = <String>[];
  var matchedCount = 0;
  var changedCount = 0;
  var row = expectedNormalized.length;
  var column = spokenNormalized.length;

  while (row > 0 || column > 0) {
    if (row > 0 && column > 0) {
      final substitutionCost =
          expectedNormalized[row - 1] == spokenNormalized[column - 1] ? 0 : 1;
      if (matrix[row][column] ==
          matrix[row - 1][column - 1] + substitutionCost) {
        if (substitutionCost == 0) {
          expectedStatus[row - 1] = WordStatus.matched;
          spokenStatus[column - 1] = WordStatus.matched;
          matchedCount += 1;
        } else {
          expectedStatus[row - 1] = WordStatus.changed;
          spokenStatus[column - 1] = WordStatus.changed;
          changedCount += 1;
          changedPairs.add(
            '${expectedDisplay[row - 1]} -> ${spokenDisplay[column - 1]}',
          );
        }
        row -= 1;
        column -= 1;
        continue;
      }
    }

    if (row > 0 && matrix[row][column] == matrix[row - 1][column] + 1) {
      expectedStatus[row - 1] = WordStatus.missed;
      row -= 1;
      continue;
    }

    if (column > 0 && matrix[row][column] == matrix[row][column - 1] + 1) {
      spokenStatus[column - 1] = WordStatus.extra;
      column -= 1;
    }
  }

  final expected = <HighlightedWord>[
    for (var index = 0; index < expectedDisplay.length; index++)
      HighlightedWord(
        expectedDisplay[index],
        expectedStatus[index] ?? WordStatus.missed,
      ),
  ];
  final spoken = <HighlightedWord>[
    for (var index = 0; index < spokenDisplay.length; index++)
      HighlightedWord(
        spokenDisplay[index],
        spokenStatus[index] ?? WordStatus.extra,
      ),
  ];

  final denominator = max(expectedNormalized.length, spokenNormalized.length);
  final accuracy = denominator == 0 ? 0.0 : (matchedCount / denominator) * 100;

  return DictationHighlight(
    expected: expected,
    spoken: spoken,
    matchedCount: matchedCount,
    changedCount: changedCount,
    missedWords: <String>[
      for (final word in expected)
        if (word.status == WordStatus.missed) word.text,
    ],
    extraWords: <String>[
      for (final word in spoken)
        if (word.status == WordStatus.extra) word.text,
    ],
    changedPairs: changedPairs.reversed.toList(growable: false),
    accuracy: accuracy,
  );
}
