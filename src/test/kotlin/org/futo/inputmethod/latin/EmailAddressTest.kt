package org.futo.inputmethod.latin

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class EmailAddressTest {
    @Test
    fun learnsWholeAddressFromTheTextBeforeCursor() {
        assertEquals(
            "first.last@example.com",
            emailWordToLearn("last@example.com", "first.last@example.com")
        )
    }

    @Test
    fun removesOneFinalFullStopBeforeLearning() {
        assertEquals(
            "name@example.com",
            emailWordToLearn("name@example.com.", "write to name@example.com.")
        )
    }

    @Test
    fun stripsOpeningPunctuationAndMailtoFromTheAddress() {
        assertEquals(
            "first.last@example.com",
            emailWordToLearn("last@example.com", "(first.last@example.com")
        )
        assertEquals(
            "first.last@example.com",
            emailWordToLearn("last@example.com", "<first.last@example.com")
        )
        assertEquals(
            "first.last@example.com",
            emailWordToLearn("last@example.com", "\"first.last@example.com")
        )
        assertEquals(
            "first.last@example.com",
            emailWordToLearn("last@example.com", "mailto:first.last@example.com")
        )
        assertEquals(
            "name@example.com",
            emailWordToLearn("name@example.com", "(name@example.com")
        )
    }

    @Test
    fun learnsNothingWhenTheTextBeforeCursorIsMissingOrDoesNotEndWithTheWord() {
        assertNull(emailWordToLearn("name@example.com", null))
        assertNull(emailWordToLearn("name@example.com", ""))
        assertNull(emailWordToLearn("name@example.com", "Hi other@example.com"))
    }

    @Test
    fun skipsFragmentAfterAnAutomaticFullStopAndSpace() {
        assertNull(emailWordToLearn("last@example.com", "First. Last@example.com"))
    }

    @Test
    fun doesNotLearnAddressFragments() {
        assertNull(emailWordToLearn("name@example.", "name@example."))
        assertNull(emailWordToLearn("name@example", "Hi name@example"))
        assertEquals(
            "examplename@example.com",
            emailWordToLearn("examplename@example.com", "Hi examplename@example.com")
        )
    }
}
