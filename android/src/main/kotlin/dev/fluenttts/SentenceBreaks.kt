package dev.fluenttts

/**
 * Where sentences end, by the same rules as `_isSentenceEnd` in
 * `lib/src/text_chunks.dart`; the cases in `test/fixtures/sentence_breaks.json`
 * describe both.
 *
 * A `.` or `…` ends a sentence only if whitespace (or the end of the text)
 * follows, and then not a lowercase letter (`20. decembra`), not a digit
 * after a number (`20. 12. 1990.`), nothing after a title (`dr. Petrović`)
 * and no capital after a single capital (`J. R. R. Tolkien`).
 */
internal object SentenceBreaks {
    private val titles = setOf(
        "dr", "mr", "mrs", "ms", "prof", "doc", "ing", "gđa", "gđica", "gosp",
        "sv", "st", "jr", "др", "мр", "проф", "доц", "инж", "гђа", "гђица",
        "госп", "св",
    )

    private const val OPENERS = "\"'„“”‘’«»‹›([{"

    /** Whether a sentence ends right before index [at]. */
    fun endsBefore(text: String, at: Int): Boolean {
        if (at <= 0 || at > text.length) return false
        val index = at - 1
        return when (text[index]) {
            '\n', '。', '！', '？' -> true
            '!', '?' -> followedBySpaceOrEnd(text, index)
            '.', '…' -> followedBySpaceOrEnd(text, index) && startsSentence(text, index)
            else -> false
        }
    }

    /** Offsets at which the sentences of [text] start, in order. */
    fun starts(text: String): List<Int> {
        val starts = mutableListOf<Int>()
        var i = 0
        while (i < text.length && isSpace(text[i])) i++
        if (i < text.length) starts.add(i)
        while (i < text.length) {
            if (endsBefore(text, i + 1)) {
                var next = i + 1
                while (next < text.length && isSpace(text[next])) next++
                if (next < text.length && next > starts.last() && !endsBefore(text, next + 1)) {
                    starts.add(next)
                }
            }
            i++
        }
        return starts
    }

    private fun isSpace(c: Char): Boolean =
        c == ' ' || c == '\n' || c == '\t' || c == '\r' || c == '\u00A0'

    private fun followedBySpaceOrEnd(text: String, index: Int): Boolean =
        index + 1 >= text.length || isSpace(text[index + 1])

    private fun isDigit(c: Char): Boolean = c in '0'..'9'

    /** A letter that has an uppercase and a lowercase form, as in the Dart code. */
    private fun isCased(c: Char): Boolean = c.lowercaseChar() != c.uppercaseChar()

    private fun startsSentence(text: String, index: Int): Boolean {
        var next = index + 1
        while (next < text.length && (isSpace(text[next]) || OPENERS.indexOf(text[next]) >= 0)) {
            next++
        }
        if (next >= text.length) return true
        val following = text[next]
        if (following.isLowerCase()) return false
        if (text[index] != '.') return true

        var wordStart = index
        while (wordStart > 0 && (isDigit(text[wordStart - 1]) || isCased(text[wordStart - 1]))) {
            wordStart--
        }
        val word = text.substring(wordStart, index)
        if (word.isEmpty()) return true
        if (isDigit(following) && word.all(::isDigit)) return false
        if (word.length == 1 && word[0].isUpperCase() && following.isUpperCase()) return false
        return word.lowercase() !in titles
    }
}
