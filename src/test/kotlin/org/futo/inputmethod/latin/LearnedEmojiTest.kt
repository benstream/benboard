package org.futo.inputmethod.latin

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LearnedEmojiTest {
    @Test
    fun needsTheEmojiToBePickedTwiceBeforeSuggestingIt() {
        var stored = ""
        stored = LearnedEmoji.record(stored, "Pizza", "🔥")
        assertNull(LearnedEmoji.suggest(stored, "pizza"))
        stored = LearnedEmoji.record(stored, "pizza", "🔥")
        assertEquals("🔥", LearnedEmoji.suggest(stored, "PIZZA"))
    }

    @Test
    fun suggestsTheMostOftenPickedEmoji() {
        var stored = ""
        stored = LearnedEmoji.record(stored, "pizza", "🔥")
        stored = LearnedEmoji.record(stored, "pizza", "🍕")
        stored = LearnedEmoji.record(stored, "pizza", "🔥")
        assertEquals("🔥", LearnedEmoji.suggest(stored, "pizza"))
        stored = LearnedEmoji.record(stored, "pizza", "🍕")
        stored = LearnedEmoji.record(stored, "pizza", "🍕")
        assertEquals("🍕", LearnedEmoji.suggest(stored, "pizza"))
    }

    @Test
    fun ignoresWordsThatAreTooShortOrNotJustLetters() {
        var stored = ""
        stored = LearnedEmoji.record(stored, "hi", "🔥")
        assertEquals("", stored)
        stored = LearnedEmoji.record(stored, "don't", "🔥")
        assertEquals("", stored)
        stored = LearnedEmoji.record(stored, "pizza!", "🔥")
        assertEquals("", stored)
    }

    @Test
    fun ignoresAsciiEmoticons() {
        var stored = ""
        stored = LearnedEmoji.record(stored, "smile", ":-)")
        assertEquals("", stored)
        assertNull(LearnedEmoji.suggest(stored, "smile"))
    }

    @Test
    fun keepsOnlyTheTwoBestEmojiPerWord() {
        var stored = ""
        stored = LearnedEmoji.record(stored, "pizza", "🔥")
        stored = LearnedEmoji.record(stored, "pizza", "🔥")
        stored = LearnedEmoji.record(stored, "pizza", "🍕")
        stored = LearnedEmoji.record(stored, "pizza", "😀")
        val counts = LearnedEmoji.parse(stored)["pizza"]!!
        assertEquals(2, counts.size)
        assertEquals(2, counts["🔥"])
        assertEquals(1, counts["😀"])
        assertEquals("🔥", LearnedEmoji.suggest(stored, "pizza"))
    }

    @Test
    fun keepsAtMostTwoHundredWords() {
        var stored = ""
        val words = (0 until LearnedEmoji.MAX_WORDS + 5).map {
            "w" + ('a' + it / 26) + ('a' + it % 26)
        }
        for (word in words) {
            stored = LearnedEmoji.record(stored, word, "🔥")
            stored = LearnedEmoji.record(stored, word, "🔥")
        }
        assertEquals(LearnedEmoji.MAX_WORDS, LearnedEmoji.parse(stored).size)
        assertNull(LearnedEmoji.suggest(stored, words.first()))
        assertEquals("🔥", LearnedEmoji.suggest(stored, words.last()))
    }

    @Test
    fun savedDataCanBeReadBack() {
        var stored = ""
        stored = LearnedEmoji.record(stored, "pizza", "🔥")
        stored = LearnedEmoji.record(stored, "pizza", "🔥")
        stored = LearnedEmoji.record(stored, "coffee", "☕")
        assertEquals("🔥", LearnedEmoji.suggest(stored, "pizza"))
        assertNull(LearnedEmoji.suggest(stored, "coffee"))
        assertNull(LearnedEmoji.suggest("", "pizza"))
        assertNull(LearnedEmoji.suggest("not a valid store", "pizza"))
    }

    @Test
    fun readsTheWordBeforeTheCursor() {
        assertEquals("pizza", LearnedEmoji.wordBeforeCursor("I love pizza"))
        assertEquals("pizza", LearnedEmoji.wordBeforeCursor("I love pizza "))
        assertEquals("pizza", LearnedEmoji.wordBeforeCursor("PIZZA"))
        assertNull(LearnedEmoji.wordBeforeCursor("pizza."))
        assertNull(LearnedEmoji.wordBeforeCursor("pizza🔥"))
        assertNull(LearnedEmoji.wordBeforeCursor("hi"))
        assertNull(LearnedEmoji.wordBeforeCursor(""))
        assertNull(LearnedEmoji.wordBeforeCursor(null))
    }
}
