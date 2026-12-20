/// Splits [text] into consecutive `(start, end)` ranges of at most [limit]
/// UTF-16 code units that together cover the whole text.
///
/// Cuts are made, in order of preference, after the end of a sentence, after
/// a clause (comma, semicolon, colon), at whitespace, and only as a last
/// resort in the middle of a word. A surrogate pair is never split.
///
/// Kept free of platform imports so it can be unit-tested on any platform.
List<(int, int)> splitForSpeech(String text, int limit) {
  assert(limit > 1, 'limit must leave room for at least a surrogate pair');
  final chunks = <(int, int)>[];
  var start = 0;
  while (text.length - start > limit) {
    final window = start + limit;
    var cut = _lastBreak(text, start, window, _isSentenceEnd);
    if (cut <= start) cut = _lastBreak(text, start, window, _isClauseEnd);
    if (cut <= start) cut = _lastBreak(text, start, window, _isSpace);
    if (cut <= start) {
      cut = window;
      final last = text.codeUnitAt(cut - 1);
      if (last >= 0xD800 && last <= 0xDBFF) cut--; // high surrogate
    }
    chunks.add((start, cut));
    start = cut;
  }
  chunks.add((start, text.length));
  return chunks;
}

/// The largest index in `(start, window]` right after a character accepted
/// by [isBreak], or [start] if there is none.
int _lastBreak(
  String text,
  int start,
  int window,
  bool Function(String text, int index) isBreak,
) {
  for (var i = window; i > start + 1; i--) {
    if (isBreak(text, i - 1)) return i;
  }
  return start;
}

bool _isSpace(String text, int index) {
  final c = text.codeUnitAt(index);
  return c == 0x20 || c == 0x0A || c == 0x09 || c == 0x0D || c == 0xA0;
}

bool _followedBySpaceOrEnd(String text, int index) =>
    index + 1 >= text.length || _isSpace(text, index + 1);

/// Whether a sentence ends right after `text[index]`.
///
/// The same rules are implemented natively for Android
/// (`SentenceBreaks.endsBefore`) and Linux (`IsSentenceEnd`); the cases
/// in `test/fixtures/sentence_breaks.json` describe all three.
///
/// A `.` or `…` ends a sentence only if it is followed by whitespace (or
/// the end of the text) and then not by:
///
/// * a lowercase letter: `20. decembra`, `npr. jabuke`, `Wait... what?`;
/// * a digit, after a number: `20. 12. 1990.`;
/// * anything, after a title such as `dr.` or `prof.`: `dr. Petrović`;
/// * an uppercase letter, after a single uppercase letter (an initial):
///   `J. R. R. Tolkien`.
bool _isSentenceEnd(String text, int index) {
  switch (text[index]) {
    case '\n' || '。' || '！' || '？':
      return true;
    case '!' || '?':
      return _followedBySpaceOrEnd(text, index);
    case '.' || '…':
      // "3.14" and "example.com" are not sentence ends.
      if (!_followedBySpaceOrEnd(text, index)) return false;
      return _startsSentence(text, index);
    default:
      return false;
  }
}

/// Titles written before a name, after which a period never ends a
/// sentence. Lowercase, without the period.
const Set<String> _titles = {
  'dr',
  'mr',
  'mrs',
  'ms',
  'prof',
  'doc',
  'ing',
  'gđa',
  'gđica',
  'gosp',
  'sv',
  'st',
  'jr',
  'др',
  'мр',
  'проф',
  'доц',
  'инж',
  'гђа',
  'гђица',
  'госп',
  'св',
};

/// Opening quotes and brackets, skipped when looking at what follows a
/// period.
const String _openers = '"\'„“”‘’«»‹›([{';

bool _isDigit(String c) => '0123456789'.contains(c);
bool _isLetter(String c) => c.toLowerCase() != c.toUpperCase();
bool _isLetterOrDigit(String c) => _isDigit(c) || _isLetter(c);
bool _isLower(String c) => _isLetter(c) && c == c.toLowerCase();
bool _isUpper(String c) => _isLetter(c) && c == c.toUpperCase();

/// For a `.` or `…` at [index] that is followed by whitespace or the end:
/// whether what comes before and after it make it a sentence end.
bool _startsSentence(String text, int index) {
  var next = index + 1;
  while (next < text.length &&
      (_isSpace(text, next) || _openers.contains(text[next]))) {
    next++;
  }
  if (next >= text.length) return true;
  final following = text[next];
  if (_isLower(following)) return false;
  if (text[index] != '.') return true;

  var wordStart = index;
  while (wordStart > 0 && _isLetterOrDigit(text[wordStart - 1])) {
    wordStart--;
  }
  final word = text.substring(wordStart, index);
  if (word.isEmpty) return true;
  if (_isDigit(following) && word.split('').every(_isDigit)) return false;
  if (word.length == 1 && _isUpper(word) && _isUpper(following)) {
    return false;
  }
  return !_titles.contains(word.toLowerCase());
}

bool _isClauseEnd(String text, int index) {
  switch (text[index]) {
    case '，' || '、' || '；':
      return true;
    case ',' || ';' || ':':
      return _followedBySpaceOrEnd(text, index);
    default:
      return false;
  }
}

/// The offsets at which the sentences of [text] start, in order.
///
/// The first entry is the first non-space character; text made only of
/// whitespace has no sentences.
List<int> sentenceStarts(String text) {
  final starts = <int>[];
  var i = 0;
  while (i < text.length && _isSpace(text, i)) {
    i++;
  }
  if (i < text.length) starts.add(i);
  for (; i < text.length; i++) {
    if (!_isSentenceEnd(text, i)) continue;
    var next = i + 1;
    while (next < text.length && _isSpace(text, next)) {
      next++;
    }
    if (next < text.length &&
        next > starts.last &&
        !_isSentenceEnd(text, next)) {
      starts.add(next);
    }
  }
  return starts;
}
