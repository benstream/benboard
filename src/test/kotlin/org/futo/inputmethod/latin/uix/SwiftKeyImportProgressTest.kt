package org.futo.inputmethod.latin.uix

import org.junit.Assert.assertEquals
import org.junit.Test

class SwiftKeyImportProgressTest {
    private fun importing(done: Int, total: Int = 4) = SwiftKeyImportState.Importing(
        "en_US",
        "English (US)",
        SwiftKeyImportPhase.Phrases,
        done,
        total
    )

    private fun done() = SwiftKeyImportState.Done(
        targetLocale = "en_US",
        targetLocaleName = "English (US)",
        wordsAdded = 10,
        wordsFailed = 0,
        phrasesAdded = 4,
        phrasesFailed = 0,
        alreadyPresentWords = 0,
        wordsInBothFiles = 0,
        alreadyImportedPhrases = 0,
        wordParse = null,
        hasModelFile = true,
        wordsFound = 85,
        starterWordsLeftOut = 74,
        skippedTerms = 3,
        skippedTermReasons = emptyMap(),
        phrasesFound = 8,
        skippedPhrases = 0,
        skippedPhraseReasons = emptyMap(),
        leftOutPhrases = 0
    )

    @Test
    fun lateProgressDoesNotReplaceDone() {
        val finished = done()
        assertEquals(finished, swiftKeyImportProgressState(finished, importing(4)))
    }

    @Test
    fun progressUpdatesWhileImporting() {
        val progress = importing(2)
        assertEquals(progress, swiftKeyImportProgressState(importing(1), progress))
    }
}
