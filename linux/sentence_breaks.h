#ifndef FLUENT_TTS_SENTENCE_BREAKS_H_
#define FLUENT_TTS_SENTENCE_BREAKS_H_

#include <glib.h>

#include <string>
#include <vector>

// Where sentences start, by the same rules as `_isSentenceEnd` in
// lib/src/text_chunks.dart; the cases in test/fixtures/sentence_breaks.json
// describe both.
//
// A `.` or `…` ends a sentence only if whitespace (or the end of the text)
// follows, and then not a lowercase letter (`20. decembra`), not a digit
// after a number (`20. 12. 1990.`), nothing after a title (`dr. Petrović`)
// and no capital after a single capital (`J. R. R. Tolkien`).
namespace fluent_tts_sentences {

inline bool IsSpace(gunichar c) {
  return c == ' ' || c == '\n' || c == '\t' || c == '\r' || c == 0xA0;
}

inline bool IsDigit(gunichar c) { return c >= '0' && c <= '9'; }

// A letter with an uppercase and a lowercase form, as in the Dart code.
inline bool IsCased(gunichar c) {
  return g_unichar_tolower(c) != g_unichar_toupper(c);
}

inline bool IsLower(gunichar c) { return IsCased(c) && g_unichar_islower(c); }

inline bool IsUpper(gunichar c) { return IsCased(c) && g_unichar_isupper(c); }

inline bool IsOpener(gunichar c) {
  static const gunichar kOpeners[] = {'"',    '\'',   0x201E, 0x201C, 0x201D,
                                      0x2018, 0x2019, 0x00AB, 0x00BB, 0x2039,
                                      0x203A, '(',    '[',    '{'};
  for (gunichar opener : kOpeners) {
    if (c == opener) return true;
  }
  return false;
}

inline bool IsTitle(const std::string& word) {
  static const char* const kTitles[] = {
      "dr",  "mr",  "mrs",  "ms",  "prof", "doc", "ing", "gđa",
      "gđica", "gosp", "sv",  "st",  "jr",  "др",  "мр",  "проф",
      "доц", "инж", "гђа", "гђица", "госп", "св"};
  gchar* lower = g_utf8_strdown(word.c_str(), -1);
  bool found = false;
  for (const char* title : kTitles) {
    if (g_strcmp0(lower, title) == 0) {
      found = true;
      break;
    }
  }
  g_free(lower);
  return found;
}

inline bool FollowedBySpaceOrEnd(const std::vector<gunichar>& chars,
                                 size_t index) {
  return index + 1 >= chars.size() || IsSpace(chars[index + 1]);
}

// For a `.` or `…` at `index` that is followed by whitespace or the end.
inline bool StartsSentence(const std::vector<gunichar>& chars, size_t index) {
  size_t next = index + 1;
  while (next < chars.size() && (IsSpace(chars[next]) || IsOpener(chars[next]))) {
    ++next;
  }
  if (next >= chars.size()) return true;
  const gunichar following = chars[next];
  if (IsLower(following)) return false;
  if (chars[index] != '.') return true;

  size_t word_start = index;
  while (word_start > 0 &&
         (IsDigit(chars[word_start - 1]) || IsCased(chars[word_start - 1]))) {
    --word_start;
  }
  if (word_start == index) return true;
  bool all_digits = true;
  std::string word;
  for (size_t k = word_start; k < index; ++k) {
    if (!IsDigit(chars[k])) all_digits = false;
    gchar buffer[6];
    word.append(buffer, g_unichar_to_utf8(chars[k], buffer));
  }
  if (IsDigit(following) && all_digits) return false;
  if (index - word_start == 1 && IsUpper(chars[word_start]) &&
      IsUpper(following)) {
    return false;
  }
  return !IsTitle(word);
}

// Whether a sentence ends right after the character at `index`.
inline bool IsSentenceEnd(const std::vector<gunichar>& chars, size_t index) {
  switch (chars[index]) {
    case '\n':
    case 0x3002:  // 。
    case 0xFF01:  // ！
    case 0xFF1F:  // ？
      return true;
    case '!':
    case '?':
      return FollowedBySpaceOrEnd(chars, index);
    case '.':
    case 0x2026:  // …
      return FollowedBySpaceOrEnd(chars, index) &&
             StartsSentence(chars, index);
    default:
      return false;
  }
}

// Byte offsets in `text` (UTF-8) where its sentences start. Never empty, so
// there is always one message to send.
inline std::vector<size_t> SentenceStarts(const std::string& text) {
  std::vector<gunichar> chars;
  std::vector<size_t> bytes;
  const char* begin = text.c_str();
  const char* end = begin + text.size();
  for (const char* p = begin; p < end;) {
    bytes.push_back(static_cast<size_t>(p - begin));
    const gunichar c = g_utf8_get_char_validated(p, end - p);
    if (c == static_cast<gunichar>(-1) || c == static_cast<gunichar>(-2)) {
      chars.push_back(static_cast<unsigned char>(*p));  // invalid: one byte
      ++p;
    } else {
      chars.push_back(c);
      p = g_utf8_next_char(p);
    }
  }

  std::vector<size_t> starts;
  size_t i = 0;
  while (i < chars.size() && IsSpace(chars[i])) ++i;
  if (i < chars.size()) starts.push_back(i);
  for (; i < chars.size(); ++i) {
    if (!IsSentenceEnd(chars, i)) continue;
    size_t next = i + 1;
    while (next < chars.size() && IsSpace(chars[next])) ++next;
    if (next < chars.size() && next > starts.back() &&
        !IsSentenceEnd(chars, next)) {
      starts.push_back(next);
    }
  }

  std::vector<size_t> result;
  for (size_t start : starts) result.push_back(bytes[start]);
  if (result.empty()) result.push_back(0);
  return result;
}

}  // namespace fluent_tts_sentences

#endif  // FLUENT_TTS_SENTENCE_BREAKS_H_
