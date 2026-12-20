import 'dart:convert';
import 'dart:io';

import 'package:fluent_tts/src/text_chunks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String join(String text, List<(int, int)> chunks) =>
      chunks.map((c) => text.substring(c.$1, c.$2)).join();

  test('short text is one chunk', () {
    expect(splitForSpeech('Hello there.', 80), [(0, 12)]);
    expect(splitForSpeech('', 80), [(0, 0)]);
  });

  test('chunks are consecutive, within the limit, and cover the text', () {
    final text = List.filled(
      40,
      'One sentence here. And, well, another one!',
    ).join(' ');
    final chunks = splitForSpeech(text, 100);
    expect(join(text, chunks), text);
    var expectedStart = 0;
    for (final (start, end) in chunks) {
      expect(start, expectedStart);
      expect(end - start, inInclusiveRange(1, 100));
      expectedStart = end;
    }
    expect(expectedStart, text.length);
  });

  test('prefers sentence ends, then clauses, then spaces', () {
    expect(splitForSpeech('Aaa bbb. Ccc ddd eee', 12).first, (0, 8));
    expect(splitForSpeech('Aaa bbb, ccc ddd eee', 12).first, (0, 8));
    expect(splitForSpeech('Aaa bbb ccc ddd eee', 12).first, (0, 12));
  });

  test('a decimal point is not a sentence end', () {
    final chunks = splitForSpeech('Pi is 3.14159 roughly ok', 12);
    expect(chunks.first, (0, 6)); // cut at the space, not inside the number
  });

  test('text without any break is cut without splitting a surrogate pair', () {
    final text = 'a${'😀' * 10}'; // 1 + 20 code units; pairs at odd offsets
    final chunks = splitForSpeech(text, 4);
    expect(join(text, chunks), text);
    for (final (start, end) in chunks) {
      final piece = text.substring(start, end);
      expect(piece.runes.every((r) => r < 0xD800 || r > 0xDFFF), isTrue);
    }
  });

  test('an ordinal number is not a sentence end', () {
    // Cut at the clause, not after "20." in the middle of a date.
    final chunks = splitForSpeech('Dan je 20. decembra, sreda', 22);
    expect(chunks.first, (0, 20));
  });

  group('sentenceStarts', () {
    // The same cases are checked by the Android and Linux implementations,
    // which have to agree with this one.
    final file = File('test/fixtures/sentence_breaks.json');
    final cases = jsonDecode(file.readAsStringSync()) as List<Object?>;
    for (final raw in cases) {
      final entry = raw as Map<String, Object?>;
      test(entry['name'] as String, () {
        expect(
          sentenceStarts(entry['text'] as String),
          (entry['starts'] as List<Object?>).cast<int>(),
        );
      });
    }
  });
}
