import 'package:fluent_tts/src/transliteration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('serbianCyrillicToLatin', () {
    test('converts every letter, including the digraphs', () {
      expect(
        serbianCyrillicToLatin('Чаша, шума, жаба, ђак и ћуп.').text,
        'Čaša, šuma, žaba, đak i ćup.',
      );
      expect(
        serbianCyrillicToLatin('Љубав и њива, џак.').text,
        'Ljubav i njiva, džak.',
      );
    });

    test('writes digraphs in capitals inside words in capitals', () {
      expect(
        serbianCyrillicToLatin('ЉУБАВ, ЊЕГОШ, ЏЕП, ПОЉЕ, НАЏ').text,
        'LJUBAV, NJEGOŠ, DŽEP, POLJE, NADŽ',
      );
      expect(serbianCyrillicToLatin('Љ. Њ, Џ').text, 'Lj. Nj, Dž');
      expect(serbianCyrillicToLatin('ЉУБАВ').toOriginal(2), 1); // U -> У
    });

    test('leaves everything else untouched', () {
      const mixed = 'Wi-Fi 5 GHz, 100 %';
      expect(serbianCyrillicToLatin(mixed).text, mixed);
      expect(containsCyrillic(mixed), isFalse);
      expect(containsCyrillic('Wi-Fi и интернет'), isTrue);
    });

    test('maps positions in the result back to the original', () {
      const original = 'Љубав њива';
      final converted = serbianCyrillicToLatin(original);
      expect(converted.text, 'Ljubav njiva');
      expect(converted.toOriginal(0), 0); // L -> Љ
      expect(converted.toOriginal(1), 0); // j -> Љ
      expect(converted.toOriginal(2), 1); // u -> у
      expect(converted.toOriginal(7), 6); // n -> њ
      expect(converted.toOriginal(12), original.length); // one past the end
      expect(converted.toOriginal(99), original.length); // clamped
    });
  });
}
