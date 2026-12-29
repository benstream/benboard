package org.futo.inputmethod.latin

import java.util.Locale

/**
 * In-memory logic for emoji that are learned after a word. The store is a small
 * string: entries separated by [ENTRY_SEPARATOR], each "word<field>emoji<field>count".
 */
object LearnedEmoji {
    const val MIN_PICKS = 2
    const val MAX_EMOJIS_PER_WORD = 2
    const val MAX_WORDS = 200
    private const val MAX_WORD_LENGTH = 32
    private const val ENTRY_SEPARATOR = '\u001e'
    private const val FIELD_SEPARATOR = '\u001f'

    fun wordBeforeCursor(text: CharSequence?): String? {
        if (text == null) return null
        var end = text.length
        while (end > 0 && text[end - 1].isWhitespace()) end--
        var start = end
        while (start > 0 && text[start - 1].isLetter()) start--
        if (start == end) return null
        return normalizeWord(text.subSequence(start, end))
    }

    fun normalizeWord(text: CharSequence?): String? {
        if (text == null) return null
        val word = text.toString().lowercase(Locale.ROOT)
        if (word.length < 3 || word.length > MAX_WORD_LENGTH) return null
        if (!word.all { it.isLetter() }) return null
        return word
    }

    fun isLearnableEmoji(emoji: String): Boolean =
        emoji.isNotEmpty() && emoji.any { it.code > 0x7f }

    fun suggest(stored: String, word: String): String? {
        val normalized = normalizeWord(word) ?: return null
        val counts = parse(stored)[normalized] ?: return null
        val best = counts.maxByOrNull { it.value } ?: return null
        if (best.value < MIN_PICKS) return null
        return best.key
    }

    fun record(stored: String, word: String, emoji: String): String {
        val normalized = normalizeWord(word) ?: return stored
        if (!isLearnableEmoji(emoji)) return stored
        val all = parse(stored)
        val counts = all.remove(normalized) ?: linkedMapOf()
        counts[emoji] = (counts[emoji] ?: 0) + 1
        val kept = counts.entries.sortedWith(
            compareByDescending<Map.Entry<String, Int>> { it.value }
                .thenByDescending { it.key == emoji }
        ).take(MAX_EMOJIS_PER_WORD)
            .associateTo(linkedMapOf()) { it.key to it.value }
        all[normalized] = kept
        while (all.size > MAX_WORDS) {
            all.remove(all.keys.first())
        }
        return encode(all)
    }

    internal fun parse(stored: String): MutableMap<String, LinkedHashMap<String, Int>> {
        val result = linkedMapOf<String, LinkedHashMap<String, Int>>()
        if (stored.isEmpty()) return result
        for (entry in stored.split(ENTRY_SEPARATOR)) {
            if (entry.isEmpty()) continue
            val fields = entry.split(FIELD_SEPARATOR)
            if (fields.size != 3) continue
            val word = normalizeWord(fields[0]) ?: continue
            val emoji = fields[1]
            val count = fields[2].toIntOrNull() ?: continue
            if (emoji.isEmpty() || count <= 0) continue
            val counts = result.getOrPut(word) { linkedMapOf() }
            counts[emoji] = (counts[emoji] ?: 0) + count
        }
        return result
    }

    private fun encode(data: Map<String, Map<String, Int>>): String = buildString {
        for ((word, counts) in data) {
            for ((emoji, count) in counts) {
                if (isNotEmpty()) append(ENTRY_SEPARATOR)
                append(word).append(FIELD_SEPARATOR).append(emoji)
                    .append(FIELD_SEPARATOR).append(count)
            }
        }
    }
}
