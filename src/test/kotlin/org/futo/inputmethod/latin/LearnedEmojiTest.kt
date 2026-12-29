package org.futo.inputmethod.latin

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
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
    fun aNewEmojiCanStillReachTwoPicksWhenTwoOthersAreEstablished() {
        var stored = ""
        stored = LearnedEmoji.record(stored, "pizza", "🔥")
        stored = LearnedEmoji.record(stored, "pizza", "🔥")
        stored = LearnedEmoji.record(stored, "pizza", "🍕")
        stored = LearnedEmoji.record(stored, "pizza", "🍕")
        assertEquals("🍕", LearnedEmoji.suggest(stored, "pizza"))
        stored = LearnedEmoji.record(stored, "pizza", "😀")
        assertEquals("🍕", LearnedEmoji.suggest(stored, "pizza"))
        stored = LearnedEmoji.record(stored, "pizza", "😀")
        assertEquals("😀", LearnedEmoji.suggest(stored, "pizza"))
    }

    @Test
    fun aFourthEmojiCanStillReachTwoPicksWhenThreeOthersAreEstablished() {
        var stored = ""
        for (emoji in listOf("🔥", "🍕", "😀")) {
            stored = LearnedEmoji.record(stored, "pizza", emoji)
            stored = LearnedEmoji.record(stored, "pizza", emoji)
        }
        assertEquals(3, LearnedEmoji.parse(stored)["pizza"]!!.size)
        stored = LearnedEmoji.record(stored, "pizza", "🎉")
        assertTrue(LearnedEmoji.parse(stored)["pizza"]!!.containsKey("🎉"))
        assertFalse(LearnedEmoji.parse(stored)["pizza"]!!.containsKey("🔥"))
        stored = LearnedEmoji.record(stored, "pizza", "🎉")
        assertEquals("🎉", LearnedEmoji.suggest(stored, "pizza"))
        repeat(100) { stored = LearnedEmoji.record(stored, "pizza", "🎉") }
        assertEquals("🎉", LearnedEmoji.suggest(stored, "pizza"))
    }

    @Test
    fun aChangedHabitShowsUpAfterAFewPicks() {
        var stored = ""
        repeat(30) { stored = LearnedEmoji.record(stored, "pizza", "🔥") }
        assertEquals(LearnedEmoji.MAX_COUNT, LearnedEmoji.parse(stored)["pizza"]!!["🔥"])
        assertEquals("🔥", LearnedEmoji.suggest(stored, "pizza"))
        stored = LearnedEmoji.record(stored, "pizza", "🍕")
        stored = LearnedEmoji.record(stored, "pizza", "🍕")
        assertEquals("🔥", LearnedEmoji.suggest(stored, "pizza"))
        stored = LearnedEmoji.record(stored, "pizza", "🍕")
        assertEquals("🍕", LearnedEmoji.suggest(stored, "pizza"))
    }

    @Test
    fun keepsAtMostThreeEmojiPerWordAndCapsCounts() {
        var stored = ""
        repeat(10) { stored = LearnedEmoji.record(stored, "pizza", "🔥") }
        assertEquals(LearnedEmoji.MAX_COUNT, LearnedEmoji.parse(stored)["pizza"]!!["🔥"])
        stored = LearnedEmoji.record(stored, "pizza", "🍕")
        stored = LearnedEmoji.record(stored, "pizza", "😀")
        stored = LearnedEmoji.record(stored, "pizza", "😎")
        val counts = LearnedEmoji.parse(stored)["pizza"]!!
        assertEquals(LearnedEmoji.MAX_EMOJIS_PER_WORD, counts.size)
        assertTrue(counts.containsKey("😎"))
        assertFalse(counts.containsKey("🍕"))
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
    fun readsAWholeWordBeforeTheCursor() {
        assertEquals("pizza", LearnedEmoji.wordBeforeCursor("I love pizza"))
        assertEquals("pizza", LearnedEmoji.wordBeforeCursor("I love pizza "))
        assertEquals("pizza", LearnedEmoji.wordBeforeCursor("PIZZA"))
        assertEquals("pizza", LearnedEmoji.wordBeforeCursor("(pizza"))
        assertEquals("pizza", LearnedEmoji.wordBeforeCursor("\"pizza"))
        assertNull(LearnedEmoji.wordBeforeCursor("pizza."))
        assertNull(LearnedEmoji.wordBeforeCursor("pizza🔥"))
        assertNull(LearnedEmoji.wordBeforeCursor("hi"))
        assertNull(LearnedEmoji.wordBeforeCursor(""))
        assertNull(LearnedEmoji.wordBeforeCursor(null))
    }

    @Test
    fun ignoresLettersThatAreOnlyPartOfAnotherText() {
        assertNull(LearnedEmoji.wordBeforeCursor("anna@example.com"))
        assertNull(LearnedEmoji.wordBeforeCursor("user1abc"))
        assertNull(LearnedEmoji.wordBeforeCursor("word/abc"))
        assertNull(LearnedEmoji.wordBeforeCursor("hello.world"))
        assertEquals("pizza", LearnedEmoji.wordBeforeCursor("anna@example.com pizza"))
    }
}
