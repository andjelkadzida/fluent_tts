package dev.fluenttts

import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals

/**
 * Checks [SentenceBreaks] against the cases in
 * `test/fixtures/sentence_breaks.json`, which the Dart implementation is
 * tested against too, so that the two agree.
 */
class SentenceBreaksTest {
    @Test
    fun matchesTheSharedCases() {
        val json = File(System.getProperty("user.dir"), "../test/fixtures/sentence_breaks.json")
            .readText()
        val cases = CASE.findAll(json).toList()
        check(cases.isNotEmpty()) { "No cases found in the fixture" }
        for (case in cases) {
            val (name, text, starts) = case.destructured
            val expected = starts.split(',').map { it.trim() }.filter { it.isNotEmpty() }.map { it.toInt() }
            assertEquals(expected, SentenceBreaks.starts(unescape(text)), name)
        }
    }

    private companion object {
        // The fixture is a list of {"name", "text", "starts"} objects.
        val CASE = Regex(
            """"name":\s*"((?:[^"\\]|\\.)*)",\s*"text":\s*"((?:[^"\\]|\\.)*)",\s*"starts":\s*\[([^\]]*)]""",
        )

        fun unescape(json: String): String {
            val out = StringBuilder()
            var i = 0
            while (i < json.length) {
                val c = json[i]
                if (c != '\\') {
                    out.append(c)
                    i++
                    continue
                }
                when (val e = json[i + 1]) {
                    'n' -> out.append('\n')
                    't' -> out.append('\t')
                    'r' -> out.append('\r')
                    'u' -> {
                        out.append(json.substring(i + 2, i + 6).toInt(16).toChar())
                        i += 4
                    }
                    else -> out.append(e)
                }
                i += 2
            }
            return out.toString()
        }
    }
}
