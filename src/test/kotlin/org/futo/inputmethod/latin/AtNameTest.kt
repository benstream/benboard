package org.futo.inputmethod.latin

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AtNameTest {
    @Test
    fun wholeAtNamesNeedLettersAfterTheAtSign() {
        assertTrue(isWholeAtName("@qzxatname"))
        assertTrue(isWholeAtName("@anna_qzx"))
        assertFalse(isWholeAtName("@"))
        assertFalse(isWholeAtName("@5"))
        assertFalse(isWholeAtName("@first.last"))
        assertFalse(isWholeAtName("name@example"))
    }

    @Test
    fun atNameTypingNeedsAStartOrBoundaryBeforeTheAtSign() {
        assertTrue(isAtNameTyping("qzx", "@qzx"))
        assertTrue(isAtNameTyping("qzx", "hello @qzx"))
        assertTrue(isAtNameTyping("qzx", "(@qzx"))
        assertTrue(isAtNameTyping("qzx", "\"@qzx"))
        assertFalse(isAtNameTyping("qzx", "name@qzx"))
        assertFalse(isAtNameTyping("qzx", "hello@qzx"))
        assertFalse(isAtNameTyping("qzx", null))
        assertFalse(isAtNameTyping("qzx", "@qz"))
    }

    @Test
    fun learningNeedsAnAtSignAndThreeLetters() {
        assertEquals("@qzxatname", atNameWordToLearn("qzxatname", "@qzxatname"))
        assertEquals("@qzxatname", atNameWordToLearn("qzxatname", "hello @qzxatname"))
        assertEquals("@qzxatname", atNameWordToLearn("qzxatname", "(@qzxatname"))
        assertNull(atNameWordToLearn("qz", "@qz"))
        assertNull(atNameWordToLearn("qzx", "hello"))
        assertNull(atNameWordToLearn("qzxatname", "hello@qzxatname"))
        assertNull(atNameWordToLearn("qzxatname", null))
    }
}
