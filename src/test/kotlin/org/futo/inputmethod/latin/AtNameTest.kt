package org.futo.inputmethod.latin

import org.junit.Assert.assertFalse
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
    fun learningNeedsTextStartOrABoundaryBeforeTheName() {
        assertTrue(hasAtNameLearningBoundary("@qzxatname", "@qzxatname"))
        assertTrue(hasAtNameLearningBoundary("hello @qzxatname", "@qzxatname"))
        assertTrue(hasAtNameLearningBoundary("(@qzxatname", "@qzxatname"))
        assertTrue(hasAtNameLearningBoundary("\"@qzxatname", "@qzxatname"))
        assertFalse(hasAtNameLearningBoundary("name@example", "@example"))
        assertFalse(hasAtNameLearningBoundary("hello@qzxatname", "@qzxatname"))
        assertFalse(hasAtNameLearningBoundary(null, "@qzxatname"))
    }
}
