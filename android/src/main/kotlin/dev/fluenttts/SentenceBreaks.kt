package dev.fluenttts

/**
 * Where sentences end, by the same rules as `_isSentenceEnd` in
 * `lib/src/text_chunks.dart`, which describes them; the cases in
 * `test/fixtures/sentence_breaks.json` hold for both.
 */
internal object SentenceBreaks {
    private val titles = setOf(
        "dr", "mr", "mrs", "ms", "prof", "doc", "ing", "gđa", "gđica", "gosp",
        "sv", "st", "jr", "др", "мр", "проф", "доц", "инж", "гђа", "гђица",
        "госп", "св",
    )

    private val months = setOf(
        "januar", "jänner", "februar", "feber", "märz", "april", "mai", "juni",
        "juli", "august", "september", "oktober", "november", "dezember",
    )

    private const val MARKS = "!?.…؟۔।॥።։"
    private const val WIDE_MARKS = "。！？｡។။"
    private const val OPENERS = "\"'„“”‘’«»‹›([{"
    private const val CLOSERS = "\"'”“’‘»«›‹)]}"
    private const val WIDE_CLOSERS = "」』）】》〉”’"
    private const val MAX_CLOSERS = 4

    /** Whether a sentence ends right before index [at]. */
    fun endsBefore(text: String, at: Int): Boolean {
        if (at <= 0 || at > text.length) return false
        val index = at - 1
        if (text[index] == '\n') return true

        val wideMark = markBefore(text, index, WIDE_CLOSERS)
        if (text[wideMark] in WIDE_MARKS) {
            return at >= text.length || text[at] !in WIDE_CLOSERS
        }

        val mark = markBefore(text, index, CLOSERS)
        if (text[mark] !in MARKS || !followedBySpaceOrEnd(text, index)) return false
        var next = at
        while (next < text.length && (isSpace(text[next]) || text[next] in OPENERS)) next++
        if (next >= text.length) return true

        val closed = mark < index
        val following = text[next]
        val period = text[mark] == '.'
        if ((closed || period || text[mark] == '…') && following.isLowerCase()) return false
        return closed || !period || !continuesAfterPeriod(text, mark, next)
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

    /** The index of the character before any [closers] that end at [index]. */
    private fun markBefore(text: String, index: Int, closers: String): Int {
        var mark = index
        while (mark > 0 && index - mark < MAX_CLOSERS && text[mark] in closers) mark--
        return mark
    }

    private fun isSpace(c: Char): Boolean =
        c == ' ' || c == '\n' || c == '\t' || c == '\r' || c == '\u00A0'

    private fun followedBySpaceOrEnd(text: String, index: Int): Boolean =
        index + 1 >= text.length || isSpace(text[index + 1])

    private fun isDigit(c: Char): Boolean = c in '0'..'9'

    /** A letter that has an uppercase and a lowercase form, as in the Dart code. */
    private fun isCased(c: Char): Boolean = c.lowercaseChar() != c.uppercaseChar()

    /**
     * Whether the period at [index] belongs to a number, an initial or a
     * title, so that the sentence goes on with what is at [next].
     */
    private fun continuesAfterPeriod(text: String, index: Int, next: Int): Boolean {
        var wordStart = index
        while (wordStart > 0 && (isDigit(text[wordStart - 1]) || isCased(text[wordStart - 1]))) {
            wordStart--
        }
        val word = text.substring(wordStart, index)
        if (word.isEmpty()) return false
        val following = text[next]
        if (word.all(::isDigit)) {
            if (isDigit(following)) return true
            if (word.length > 2) return false
            var end = next
            while (end < text.length && isCased(text[end])) end++
            return text.substring(next, end).lowercase() in months
        }
        if (word.length == 1 && word[0].isUpperCase() && following.isUpperCase()) return true
        return word.lowercase() in titles
    }
}
