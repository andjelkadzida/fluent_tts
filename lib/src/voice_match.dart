/// Which of a browser's voices to set on an utterance that names a language
/// but no voice, as an index into [voices]. Some browsers do not go by the
/// language tag alone, and read the text with a voice of another language.
///
/// Voices of the very tag come first, then those of the same language in any
/// region, so that `de-AT` is read by a `de-DE` voice. Among them it is the
/// one the browser marks as default, or the only one there is. Null if there
/// is no voice of the language, or several and no default: which one to use
/// is then left to the browser, as the first in its list may be a poor one.
int? chooseVoice(
  String language,
  List<({String locale, bool isDefault})> voices,
) {
  String clean(String tag) => tag.replaceAll('_', '-').toLowerCase();
  final want = clean(language);
  final base = want.split('-').first;

  final sameTag = <int>[];
  final sameLanguage = <int>[];
  for (var i = 0; i < voices.length; i++) {
    final have = clean(voices[i].locale);
    if (have == want || have.startsWith('$want-')) sameTag.add(i);
    if (have.split('-').first == base) sameLanguage.add(i);
  }

  final matches = sameTag.isNotEmpty ? sameTag : sameLanguage;
  for (final i in matches) {
    if (voices[i].isDefault) return i;
  }
  return matches.length == 1 ? matches.single : null;
}
