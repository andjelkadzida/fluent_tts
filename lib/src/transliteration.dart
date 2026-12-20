import 'dart:math';

/// Text converted for a voice that cannot read the original script, with a
/// way back to positions in the original.
class Transliteration {
  const Transliteration(this.text, this.offsets);

  /// The converted text.
  final String text;

  /// For every UTF-16 position of [text], and one past its end, the matching
  /// position in the original text.
  final List<int> offsets;

  /// The position in the original text for [index] in [text].
  int toOriginal(int index) => offsets[min(max(index, 0), offsets.length - 1)];
}

/// Whether [text] contains any Cyrillic letter.
bool containsCyrillic(String text) {
  for (var i = 0; i < text.length; i++) {
    final c = text.codeUnitAt(i);
    if (c >= 0x0400 && c <= 0x04FF) return true;
  }
  return false;
}

/// Converts Serbian Cyrillic to Serbian Latin (Gaj's alphabet).
///
/// The two scripts map letter for letter, so the result is what a Serbian
/// speaker would write in Latin script, and what a Croatian or Bosnian voice
/// can read. `Љ`, `Њ` and `Џ` become `LJ`, `NJ` and `DŽ` in words written
/// in capitals (`ЉУБАВ` is `LJUBAV`) and `Lj`, `Nj` and `Dž` otherwise.
///
/// Everything that is not Serbian Cyrillic is left untouched, including
/// letters of other Cyrillic alphabets (`я`, `ѓ`), which have no Serbian
/// Latin spelling.
Transliteration serbianCyrillicToLatin(String text) {
  final out = StringBuffer();
  final offsets = <int>[];
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    var latin = _serbian[char] ?? char;
    if (latin.length == 2 && _isUpper(char) && _inCapitals(text, i)) {
      latin = latin.toUpperCase();
    }
    out.write(latin);
    for (var k = 0; k < latin.length; k++) {
      offsets.add(i);
    }
  }
  offsets.add(text.length);
  return Transliteration(out.toString(), offsets);
}

bool _isLetter(String c) => c.toLowerCase() != c.toUpperCase();
bool _isUpper(String c) => _isLetter(c) && c == c.toUpperCase();

/// Whether the capital digraph letter at [index] is part of a word written
/// in capitals: the next letter is a capital too, or, at the end of a word,
/// the letter before it is.
bool _inCapitals(String text, int index) {
  if (index + 1 < text.length && _isLetter(text[index + 1])) {
    return _isUpper(text[index + 1]);
  }
  return index > 0 && _isUpper(text[index - 1]);
}

const Map<String, String> _serbian = {
  'А': 'A',
  'Б': 'B',
  'В': 'V',
  'Г': 'G',
  'Д': 'D',
  'Ђ': 'Đ',
  'Е': 'E',
  'Ж': 'Ž',
  'З': 'Z',
  'И': 'I',
  'Ј': 'J',
  'К': 'K',
  'Л': 'L',
  'Љ': 'Lj',
  'М': 'M',
  'Н': 'N',
  'Њ': 'Nj',
  'О': 'O',
  'П': 'P',
  'Р': 'R',
  'С': 'S',
  'Т': 'T',
  'Ћ': 'Ć',
  'У': 'U',
  'Ф': 'F',
  'Х': 'H',
  'Ц': 'C',
  'Ч': 'Č',
  'Џ': 'Dž',
  'Ш': 'Š',
  'а': 'a',
  'б': 'b',
  'в': 'v',
  'г': 'g',
  'д': 'd',
  'ђ': 'đ',
  'е': 'e',
  'ж': 'ž',
  'з': 'z',
  'и': 'i',
  'ј': 'j',
  'к': 'k',
  'л': 'l',
  'љ': 'lj',
  'м': 'm',
  'н': 'n',
  'њ': 'nj',
  'о': 'o',
  'п': 'p',
  'р': 'r',
  'с': 's',
  'т': 't',
  'ћ': 'ć',
  'у': 'u',
  'ф': 'f',
  'х': 'h',
  'ц': 'c',
  'ч': 'č',
  'џ': 'dž',
  'ш': 'š',
};
