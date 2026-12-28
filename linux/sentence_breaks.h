#ifndef FLUENT_TTS_SENTENCE_BREAKS_H_
#define FLUENT_TTS_SENTENCE_BREAKS_H_

#include <glib.h>

#include <initializer_list>
#include <string>
#include <vector>

// Where sentences start, by the same rules as `_isSentenceEnd` in
// lib/src/text_chunks.dart, which describes them; the cases in
// test/fixtures/sentence_breaks.json hold for both.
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

inline bool IsOneOf(gunichar c, std::initializer_list<gunichar> set) {
  for (gunichar member : set) {
    if (c == member) return true;
  }
  return false;
}

// Marks that end a sentence when whitespace follows: ! ? . … ؟ ۔ । ॥ ። ։
inline bool IsMark(gunichar c) {
  return IsOneOf(c, {'!', '?', '.', 0x2026, 0x061F, 0x06D4, 0x0964, 0x0965,
                     0x1362, 0x0589});
}

// Marks of scripts written without spaces: 。 ！ ？ ｡ ។ ။
inline bool IsWideMark(gunichar c) {
  return IsOneOf(c, {0x3002, 0xFF01, 0xFF1F, 0xFF61, 0x17D4, 0x104B});
}

// " ' „ “ ” ‘ ’ « » ‹ › ( [ {
inline bool IsOpener(gunichar c) {
  return IsOneOf(c, {'"', '\'', 0x201E, 0x201C, 0x201D, 0x2018, 0x2019, 0x00AB,
                     0x00BB, 0x2039, 0x203A, '(', '[', '{'});
}

// " ' ” “ ’ ‘ » « › ‹ ) ] }
inline bool IsCloser(gunichar c) {
  return IsOneOf(c, {'"', '\'', 0x201D, 0x201C, 0x2019, 0x2018, 0x00BB, 0x00AB,
                     0x203A, 0x2039, ')', ']', '}'});
}

// 」 』 ） 】 》 〉 ” ’
inline bool IsWideCloser(gunichar c) {
  return IsOneOf(c, {0x300D, 0x300F, 0xFF09, 0x3011, 0x300B, 0x3009, 0x201D,
                     0x2019});
}

inline bool IsLowercaseWordIn(const std::string& word, const char* const* words,
                              size_t count) {
  gchar* lower = g_utf8_strdown(word.c_str(), -1);
  bool found = false;
  for (size_t i = 0; i < count && !found; ++i) {
    found = g_strcmp0(lower, words[i]) == 0;
  }
  g_free(lower);
  return found;
}

inline bool IsTitle(const std::string& word) {
  static const char* const kTitles[] = {
      "dr",  "mr",  "mrs",  "ms",  "prof", "doc", "ing", "gđa",
      "gđica", "gosp", "sv",  "st",  "jr",  "др",  "мр",  "проф",
      "доц", "инж", "гђа", "гђица", "госп", "св"};
  return IsLowercaseWordIn(word, kTitles, G_N_ELEMENTS(kTitles));
}

// German months, which are capitalised: `Am 3. Oktober`.
inline bool IsMonth(const std::string& word) {
  static const char* const kMonths[] = {
      "januar", "jänner", "februar",   "feber",   "märz",     "april",   "mai",
      "juni",   "juli",   "august",    "september", "oktober", "november",
      "dezember"};
  return IsLowercaseWordIn(word, kMonths, G_N_ELEMENTS(kMonths));
}

inline std::string Slice(const std::vector<gunichar>& chars, size_t from,
                         size_t to) {
  std::string out;
  for (size_t k = from; k < to; ++k) {
    gchar buffer[6];
    out.append(buffer, g_unichar_to_utf8(chars[k], buffer));
  }
  return out;
}

inline bool FollowedBySpaceOrEnd(const std::vector<gunichar>& chars,
                                 size_t index) {
  return index + 1 >= chars.size() || IsSpace(chars[index + 1]);
}

// Whether the period at `index` belongs to a number, an initial or a title,
// so that the sentence goes on with what is at `next`.
inline bool ContinuesAfterPeriod(const std::vector<gunichar>& chars,
                                 size_t index, size_t next) {
  size_t word_start = index;
  while (word_start > 0 &&
         (IsDigit(chars[word_start - 1]) || IsCased(chars[word_start - 1]))) {
    --word_start;
  }
  if (word_start == index) return false;
  bool all_digits = true;
  for (size_t k = word_start; k < index; ++k) {
    if (!IsDigit(chars[k])) all_digits = false;
  }
  if (all_digits) {
    if (IsDigit(chars[next])) return true;
    if (index - word_start > 2) return false;
    size_t end = next;
    while (end < chars.size() && IsCased(chars[end])) ++end;
    return IsMonth(Slice(chars, next, end));
  }
  if (index - word_start == 1 && IsUpper(chars[word_start]) &&
      IsUpper(chars[next])) {
    return true;
  }
  return IsTitle(Slice(chars, word_start, index));
}

// The index of the character before any closing quotes and brackets that end
// at `index`.
inline size_t MarkBefore(const std::vector<gunichar>& chars, size_t index,
                         bool (*is_closer)(gunichar)) {
  const size_t kMaxClosers = 4;
  size_t mark = index;
  while (mark > 0 && index - mark < kMaxClosers && is_closer(chars[mark])) {
    --mark;
  }
  return mark;
}

// Whether a sentence ends right after the character at `index`.
inline bool IsSentenceEnd(const std::vector<gunichar>& chars, size_t index) {
  if (chars[index] == '\n') return true;

  if (IsWideMark(chars[MarkBefore(chars, index, IsWideCloser)])) {
    return index + 1 >= chars.size() || !IsWideCloser(chars[index + 1]);
  }

  const size_t mark = MarkBefore(chars, index, IsCloser);
  if (!IsMark(chars[mark]) || !FollowedBySpaceOrEnd(chars, index)) return false;
  size_t next = index + 1;
  while (next < chars.size() && (IsSpace(chars[next]) || IsOpener(chars[next]))) {
    ++next;
  }
  if (next >= chars.size()) return true;

  const bool closed = mark < index;
  const bool period = chars[mark] == '.';
  if ((closed || period || chars[mark] == 0x2026) && IsLower(chars[next])) {
    return false;
  }
  return closed || !period || !ContinuesAfterPeriod(chars, mark, next);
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
