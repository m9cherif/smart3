import 'package:flutter_test/flutter_test.dart';
import 'package:smart_student_ai/dictation_monitor.dart';

void main() {
  group('DictationMonitor', () {
    test('stays silent while the reader follows the passage', () {
      final monitor = DictationMonitor(expectedText: 'the cat sat on the mat');
      expect(monitor.update('the cat'), isNull);
      expect(monitor.update('the cat sat'), isNull);
      expect(monitor.update('the cat sat on'), isNull);
      expect(monitor.update('the cat sat on the mat'), isNull);
    });

    test('flags a wrong word once it is final', () {
      final monitor = DictationMonitor(expectedText: 'the cat sat');
      expect(monitor.update('the hat'), isNull);
      expect(monitor.update('the hat sat'), DictationCue.wrong);
    });

    test('does not judge the provisional last word', () {
      final monitor = DictationMonitor(expectedText: 'a b c');
      expect(monitor.update('a x'), isNull);
      expect(monitor.update('a x c'), DictationCue.wrong);
    });

    test('distinguishes added words from errors', () {
      final monitor = DictationMonitor(expectedText: 'the cat sat');
      expect(monitor.update('the big'), isNull);
      expect(monitor.update('the big cat sat'), DictationCue.added);
    });

    test('flags a skipped word as missed', () {
      final monitor = DictationMonitor(expectedText: 'the big cat sat');
      expect(monitor.update('the cat'), isNull);
      expect(monitor.update('the cat sat'), DictationCue.missed);
    });

    test('flags a wrong word as wrong, not missed', () {
      final monitor = DictationMonitor(expectedText: 'the cat sat');
      expect(monitor.update('the hat'), isNull);
      expect(monitor.update('the hat sat'), DictationCue.wrong);
    });

    test('reports a skipped word before a later added word', () {
      final monitor = DictationMonitor(
        expectedText: 'one two three four',
        minCueGap: Duration.zero,
      );
      expect(monitor.update('one three'), isNull);
      expect(monitor.update('one three four extra'), DictationCue.missed);
      expect(monitor.flush('one three four extra'), DictationCue.added);
    });

    test('reports each mistake only once', () {
      final monitor = DictationMonitor(expectedText: 'the cat sat');
      monitor.update('the hat');
      expect(monitor.update('the hat sat'), DictationCue.wrong);
      expect(monitor.update('the hat sat down'), isNull);
    });

    test('throttles cues that arrive too close together', () {
      var now = DateTime(2026, 1, 1);
      final monitor = DictationMonitor(
        expectedText: 'one two three four five',
        clock: () => now,
      );
      expect(monitor.update('one xx'), isNull);
      expect(monitor.update('one xx three'), DictationCue.wrong);
      now = now.add(const Duration(milliseconds: 150));
      expect(monitor.update('one xx three yy'), isNull);
      now = now.add(const Duration(seconds: 1));
      expect(monitor.update('one xx three yy five'), DictationCue.wrong);
    });

    test('flush evaluates the last word', () {
      final monitor = DictationMonitor(expectedText: 'hello world');
      expect(monitor.update('hello'), isNull);
      expect(monitor.flush('hello word'), DictationCue.wrong);
    });

    test('ignores an empty passage', () {
      final monitor = DictationMonitor(expectedText: '');
      expect(monitor.update('anything at all'), isNull);
    });

    test('handles a long passage without drifting', () {
      final words = List<String>.generate(300, (i) => 'w$i');
      final monitor = DictationMonitor(
        expectedText: words.join(' '),
        minCueGap: Duration.zero,
      );
      final spoken = List<String>.of(words);
      for (var i = 1; i <= spoken.length; i++) {
        expect(monitor.update(spoken.sublist(0, i).join(' ')), isNull);
      }
      spoken[150] = 'wrong';
      expect(
        monitor.update(spoken.sublist(0, 152).join(' ')),
        DictationCue.wrong,
      );
    });
  });
}
