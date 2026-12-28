package org.futo.inputmethod.latin.uix

import android.content.Context
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.futo.inputmethod.latin.DictionaryFacilitatorImpl
import org.futo.inputmethod.latin.ExpandableBinaryDictionary
import org.futo.inputmethod.latin.localeFromString
import org.futo.inputmethod.latin.personalization.PersonalizationHelper
import java.io.File

const val MAX_IMPORTED_ENTRIES_PER_LEVEL = 15_000
const val MAX_IMPORTED_WORDS = 6_000
const val MAX_IMPORTED_COUNT = 10_000

enum class SwiftKeyImportPhase {
    Words,
    Phrases
}

enum class SwiftKeySkipReason(val label: String) {
    Punctuation("punctuation"),
    Numbers("numbers"),
    Emoji("emoji"),
    Spaces("spaces"),
    TooLong("too long"),
    TooManyWords("more than 4 words"),
    NoCount("no count"),
    Duplicate("duplicates"),
    Empty("empty"),
    Other("other symbols")
}

fun formatSkipReasons(reasons: Map<SwiftKeySkipReason, Int>): String {
    val ordered = reasons.entries
        .filter { it.value > 0 }
        .sortedWith(compareByDescending<Map.Entry<SwiftKeySkipReason, Int>> { it.value }
            .thenBy { it.key.ordinal })
        .map { it.key.label }
    return joinReasons(ordered)
}

data class SwiftKeyPhrase(val words: List<String>, val count: Int, val context: Boolean = false)

data class SwiftKeyPhraseImportPlan(
    val learnedWords: List<String>,
    val wordCounts: Map<String, Int>,
    val phrases: List<SwiftKeyPhrase>,
    val learnedWordsFound: Int,
    val wordsFound: Int,
    val phrasesFound: Int,
    val starterWordsLeftOut: Int,
    val skippedTerms: Int,
    val skippedTermReasons: Map<SwiftKeySkipReason, Int>,
    val skippedPhrases: Int,
    val skippedPhraseReasons: Map<SwiftKeySkipReason, Int>,
    val leftOutPhrases: Int,
    val alreadyImportedPhrases: Int,
    val phrasesToAdd: Int,
    val alreadyImportedWords: Int,
    val contextKeysToClear: Set<List<String>> = emptySet()
) {
    val hasAnythingToAdd: Boolean
        get() = wordCounts.isNotEmpty() || phrases.isNotEmpty()
}

data class SwiftKeyImportOutcome(
    val wordsAdded: Int,
    val wordsFailed: Int,
    val phrasesAdded: Int,
    val phrasesFailed: Int,
    val unigramsAdded: Int,
    val unigramsFailed: Int
)

data class SwiftKeyUndoOutcome(
    val removedWords: Int,
    val removedPhrases: Int
)

private fun isEmojiCodePoint(cp: Int): Boolean =
    cp in 0x1F000..0x1FAFF || cp in 0x2600..0x27BF || cp in 0x2B00..0x2BFF ||
        cp in 0x2300..0x23FF || cp == 0xFE0F || cp == 0x200D || cp == 0x20E3

private fun isAllowedWordCodePoint(cp: Int, index: Int, length: Int): Boolean {
    val type = Character.getType(cp)
    if (Character.isLetter(cp)) return true
    if (type == Character.NON_SPACING_MARK.toInt() ||
        type == Character.COMBINING_SPACING_MARK.toInt() ||
        type == Character.ENCLOSING_MARK.toInt()) return true
    if (Character.isDigit(cp)) return true
    if (cp == '\''.code || cp == '’'.code || cp == '-'.code ||
        cp == '&'.code || cp == '+'.code || cp == '#'.code) return true
    if (cp == '.'.code && index > 0 && index + 1 < length) return true
    return false
}

private fun classifyUnusableTerm(term: String): SwiftKeySkipReason {
    if (term.isEmpty()) return SwiftKeySkipReason.Empty
    if (term.any { it.isWhitespace() }) return SwiftKeySkipReason.Spaces
    if (term.length > MAX_IMPORTED_WORD_LENGTH ||
        normalizeWordForCompare(term).length > MAX_IMPORTED_WORD_LENGTH) {
        return SwiftKeySkipReason.TooLong
    }
    var hasLetter = false
    var hasDigit = false
    var hasEmoji = false
    var hasDisallowed = false
    var hasDotAtEdge = false
    var i = 0
    while (i < term.length) {
        val cp = term.codePointAt(i)
        if (isEmojiCodePoint(cp)) {
            hasEmoji = true
        } else if (Character.isLetter(cp)) {
            hasLetter = true
        } else if (Character.isDigit(cp)) {
            hasDigit = true
        } else if (!isAllowedWordCodePoint(cp, i, term.length)) {
            if (cp == '.'.code) hasDotAtEdge = true else hasDisallowed = true
        }
        i += Character.charCount(cp)
    }
    if (hasEmoji) return SwiftKeySkipReason.Emoji
    if (hasDisallowed || hasDotAtEdge) return SwiftKeySkipReason.Punctuation
    if (!hasLetter) {
        return if (hasDigit) SwiftKeySkipReason.Numbers else SwiftKeySkipReason.Punctuation
    }
    return SwiftKeySkipReason.Other
}

fun planSwiftKeyPhraseImport(
    model: SwiftKeyLanguageModel,
    existingRecord: Map<List<String>, Int>,
    existingContextKeys: Set<List<String>> = emptySet(),
    maxCount: Int = MAX_IMPORTED_COUNT
): SwiftKeyPhraseImportPlan {
    val terms = model.terms
    val termCount = terms.size
    val usable = BooleanArray(termCount)
    val normalized = arrayOfNulls<String>(termCount)
    val termSkipReason = arrayOfNulls<SwiftKeySkipReason>(termCount)
    for (index in 0 until termCount) {
        val term = terms[index]
        if (term.isEmpty()) {
            termSkipReason[index] = SwiftKeySkipReason.Empty
            continue
        }
        if (term.any { it.isWhitespace() } || term.length > MAX_IMPORTED_WORD_LENGTH) {
            termSkipReason[index] = classifyUnusableTerm(term)
            continue
        }
        val norm = normalizeWordForCompare(term)
        if (norm.length > MAX_IMPORTED_WORD_LENGTH || !isUsableWord(norm)) {
            termSkipReason[index] = classifyUnusableTerm(term)
            continue
        }
        usable[index] = true
        normalized[index] = norm
    }

    var wordsFound = 0
    var starterWordsLeftOut = 0
    var skippedTerms = 0
    val skippedTermReasons = LinkedHashMap<SwiftKeySkipReason, Int>()
    fun skipTerm(reason: SwiftKeySkipReason) {
        skippedTerms++
        skippedTermReasons[reason] = (skippedTermReasons[reason] ?: 0) + 1
    }

    val learnedWords = LinkedHashSet<String>()
    for (index in 0 until termCount) {
        val term = terms[index]
        if (term.isEmpty()) continue
        wordsFound++
        if (index < SWIFTKEY_STARTER_TERM_COUNT) {
            if (usable[index]) {
                starterWordsLeftOut++
            } else {
                skipTerm(termSkipReason[index] ?: SwiftKeySkipReason.Other)
            }
            continue
        }
        if (!usable[index]) {
            skipTerm(termSkipReason[index] ?: SwiftKeySkipReason.Other)
            continue
        }
        val word = normalized[index]!!
        if (!learnedWords.add(word)) {
            skipTerm(SwiftKeySkipReason.Duplicate)
        }
    }
    val learnedWordsFound = learnedWords.size

    val rootCounts = HashMap<Int, Int>()
    for (node in model.nodes) {
        if (node.chain.size != 1) continue
        val index = node.chain[0]
        if (index < 0 || index >= termCount) continue
        val count = node.count.coerceAtLeast(0)
        rootCounts[index] = (rootCounts[index] ?: 0) + count
    }

    val wordRootCount = HashMap<String, Int>()
    for (index in 0 until termCount) {
        if (!usable[index]) continue
        val count = rootCounts[index] ?: 0
        if (count > 0) {
            val word = normalized[index]!!
            wordRootCount[word] = (wordRootCount[word] ?: 0) + count
        }
    }

    val sequenceCounts = LinkedHashMap<List<String>, Int>()
    var phrasesFound = 0
    var skippedPhrases = 0
    val skippedPhraseReasons = LinkedHashMap<SwiftKeySkipReason, Int>()
    fun skipPhrase(reason: SwiftKeySkipReason) {
        skippedPhrases++
        skippedPhraseReasons[reason] = (skippedPhraseReasons[reason] ?: 0) + 1
    }

    for (node in model.nodes) {
        val chain = node.chain
        if (chain.size < 2) continue
        phrasesFound++
        if (chain.size > 4) {
            skipPhrase(SwiftKeySkipReason.TooManyWords)
            continue
        }
        var reason: SwiftKeySkipReason? = null
        val words = ArrayList<String>(chain.size)
        for (index in chain) {
            if (index < 0 || index >= termCount) {
                reason = SwiftKeySkipReason.Other
                break
            }
            if (!usable[index]) {
                reason = termSkipReason[index] ?: SwiftKeySkipReason.Other
                break
            }
            words.add(normalized[index]!!)
        }
        if (reason != null) {
            skipPhrase(reason)
            continue
        }
        if (node.count <= 0) {
            skipPhrase(SwiftKeySkipReason.NoCount)
            continue
        }
        val key = words.toList()
        val existing = sequenceCounts[key]
        if (existing != null) {
            skipPhrase(SwiftKeySkipReason.Duplicate)
            sequenceCounts[key] = (existing + node.count).coerceAtMost(maxCount)
        } else {
            sequenceCounts[key] = node.count.coerceAtMost(maxCount)
        }
    }

    val candidates = sequenceCounts.entries
        .sortedWith(compareByDescending<Map.Entry<List<String>, Int>> { it.value }
            .thenBy { it.key.joinToString(" ") })
        .map { SwiftKeyPhrase(it.key, it.value) }

    val keptWords = HashSet<String>()
    for (key in existingRecord.keys) {
        if (key.size == 1) keptWords.add(key[0])
    }
    val entrySets = Array(4) { HashSet<List<String>>() }
    for (key in existingRecord.keys) {
        if (key.size < 2) continue
        for ((level, entries) in entriesFor(key)) {
            entrySets[level].addAll(entries)
        }
    }

    val keptPhrases = ArrayList<SwiftKeyPhrase>()
    var leftOutPhrases = 0
    for (phrase in candidates) {
        var newWords = 0
        for (word in phrase.words) {
            if (!keptWords.contains(word)) newWords++
        }
        if (keptWords.size + newWords > MAX_IMPORTED_WORDS) {
            leftOutPhrases++
            continue
        }
        val newEntries = entriesFor(phrase.words)
        var fits = true
        for (level in 1..3) {
            val added = newEntries[level]?.count { !entrySets[level].contains(it) } ?: 0
            if (entrySets[level].size + added > MAX_IMPORTED_ENTRIES_PER_LEVEL) {
                fits = false
                break
            }
        }
        if (!fits) {
            leftOutPhrases++
            continue
        }
        keptPhrases.add(phrase)
        keptWords.addAll(phrase.words)
        for ((level, entries) in newEntries) {
            entrySets[level].addAll(entries)
        }
    }

    val keptKeys = HashSet<List<String>>()
    for (phrase in keptPhrases) keptKeys.add(phrase.words)
    val prefixCounts = LinkedHashMap<List<String>, Int>()
    for (phrase in keptPhrases) {
        for (length in 2 until phrase.words.size) {
            val prefix = phrase.words.take(length)
            val existing = prefixCounts[prefix] ?: 0
            if (phrase.count > existing) prefixCounts[prefix] = phrase.count
        }
    }
    for ((prefix, count) in prefixCounts) {
        if (!keptKeys.contains(prefix)) {
            keptPhrases.add(SwiftKeyPhrase(prefix, count, context = true))
        }
    }
    keptPhrases.sortWith(compareByDescending<SwiftKeyPhrase> { it.count }
        .thenBy { it.words.joinToString(" ") })

    val wordCounts = LinkedHashMap<String, Int>()
    for (phrase in keptPhrases) {
        for (word in phrase.words) {
            if (!wordCounts.containsKey(word)) {
                wordCounts[word] = (wordRootCount[word] ?: 1).coerceIn(1, maxCount)
            }
        }
    }

    val phrasesToAdd = ArrayList<SwiftKeyPhrase>()
    var alreadyImportedPhrases = 0
    for (phrase in keptPhrases) {
        val recorded = existingRecord[phrase.words] ?: 0
        if (recorded >= phrase.count) {
            if (!phrase.context) alreadyImportedPhrases++
        } else {
            phrasesToAdd.add(SwiftKeyPhrase(phrase.words, phrase.count - recorded, phrase.context))
        }
    }
    val phrasesToAddCount = phrasesToAdd.count { !it.context }
    val contextKeysToClear = HashSet<List<String>>()
    for (phrase in keptPhrases) {
        if (!phrase.context && phrase.words in existingContextKeys) {
            contextKeysToClear.add(phrase.words)
        }
    }
    val wordCountsToAdd = LinkedHashMap<String, Int>()
    var alreadyImportedWords = 0
    for ((word, count) in wordCounts) {
        val recorded = existingRecord[listOf(word)] ?: 0
        if (recorded >= count) {
            alreadyImportedWords++
        } else {
            wordCountsToAdd[word] = count - recorded
        }
    }

    return SwiftKeyPhraseImportPlan(
        learnedWords = learnedWords.toList(),
        wordCounts = wordCountsToAdd,
        phrases = phrasesToAdd,
        learnedWordsFound = learnedWordsFound,
        wordsFound = wordsFound,
        phrasesFound = phrasesFound,
        starterWordsLeftOut = starterWordsLeftOut,
        skippedTerms = skippedTerms,
        skippedTermReasons = skippedTermReasons,
        skippedPhrases = skippedPhrases,
        skippedPhraseReasons = skippedPhraseReasons,
        leftOutPhrases = leftOutPhrases,
        alreadyImportedPhrases = alreadyImportedPhrases,
        phrasesToAdd = phrasesToAddCount,
        alreadyImportedWords = alreadyImportedWords,
        contextKeysToClear = contextKeysToClear
    )
}

private fun chainEntries(words: List<String>): Map<Int, List<List<String>>> {
    val result = HashMap<Int, MutableList<List<String>>>()
    val length = words.size
    for (level in 1 until length - 1) {
        result.getOrPut(level) { ArrayList() }.add(
            words.subList(length - 2 - level, length - 1).reversed()
        )
    }
    result.getOrPut(length - 1) { ArrayList() }.add(
        words.subList(0, length - 1).reversed() + words[length - 1]
    )
    return result
}

private fun entriesFor(words: List<String>): Map<Int, List<List<String>>> {
    val result = HashMap<Int, MutableList<List<String>>>()
    for (length in 2..words.size) {
        for ((level, entries) in chainEntries(words.subList(0, length))) {
            result.getOrPut(level) { ArrayList() }.addAll(entries)
        }
    }
    return result
}

@Serializable
data class SwiftKeyImportEntry(val words: List<String>, val count: Int, val context: Boolean = false)

@Serializable
data class SwiftKeyImportRecord(
    val version: Int = 1,
    val locale: String,
    val entries: List<SwiftKeyImportEntry> = emptyList()
)

object SwiftKeyPhraseImportStore {
    private const val DIR_NAME = "SwiftKeyImport"
    private val json = Json { ignoreUnknownKeys = true }

    fun directory(context: Context): File = File(context.filesDir, DIR_NAME)

    fun recordFile(context: Context, locale: String): File =
        File(directory(context), "${normalizeLocale(locale) ?: "default"}.json")

    fun loadRecordEntries(context: Context, locale: String): List<SwiftKeyImportEntry> {
        val file = recordFile(context, locale)
        if (!file.isFile) return emptyList()
        val record = try {
            json.decodeFromString<SwiftKeyImportRecord>(file.readText())
        } catch (_: Exception) {
            return emptyList()
        }
        return record.entries
    }

    fun loadEntries(context: Context, locale: String): Map<List<String>, Int> {
        val map = LinkedHashMap<List<String>, Int>()
        for (entry in loadRecordEntries(context, locale)) {
            if (entry.words.isEmpty() || entry.count <= 0) continue
            map[entry.words] = (map[entry.words] ?: 0) + entry.count
        }
        return map
    }

    fun loadContextKeys(context: Context, locale: String): Set<List<String>> =
        loadRecordEntries(context, locale).filter { it.context }.map { it.words }.toSet()

    fun save(context: Context, locale: String, entries: Map<List<String>, Int>,
            contextKeys: Set<List<String>> = emptySet()) {
        val dir = directory(context)
        dir.mkdirs()
        val record = SwiftKeyImportRecord(
            locale = locale,
            entries = entries.filter { it.value > 0 }.map {
                SwiftKeyImportEntry(it.key, it.value, it.key in contextKeys)
            }
        )
        recordFile(context, locale).writeText(json.encodeToString(record))
    }

    fun clear(context: Context, locale: String) {
        recordFile(context, locale).delete()
    }

    fun clearAll(context: Context) {
        directory(context).deleteRecursively()
    }

    fun localesWithRecords(context: Context): List<String> {
        return directory(context).listFiles()
            ?.filter { it.isFile && it.name.endsWith(".json") }
            ?.mapNotNull { file ->
                try {
                    json.decodeFromString<SwiftKeyImportRecord>(file.readText()).locale
                } catch (_: Exception) {
                    null
                }
            } ?: emptyList()
    }
}

fun countImportedPhrases(context: Context, locale: String? = null): Int {
    val locales = if (locale != null) listOf(locale) else SwiftKeyPhraseImportStore.localesWithRecords(context)
    var count = 0
    for (loc in locales) {
        count += SwiftKeyPhraseImportStore.loadRecordEntries(context, loc)
            .count { it.words.size >= 2 && !it.context }
    }
    return count
}

fun applySwiftKeyImport(
    context: Context,
    targetLocale: String,
    wordsToAdd: List<String>,
    phrasePlan: SwiftKeyPhraseImportPlan,
    onProgress: (SwiftKeyImportPhase, Int, Int) -> Unit
): SwiftKeyImportOutcome {
    val io = UserDictionaryIO(context)
    var wordsAdded = 0
    var wordsFailed = 0
    val totalWords = wordsToAdd.size
    wordsToAdd.forEachIndexed { index, word ->
        if (io.addImportedWord(word, targetLocale)) wordsAdded++ else wordsFailed++
        if ((index + 1) % 50 == 0 || index == totalWords - 1) {
            onProgress(SwiftKeyImportPhase.Words, index + 1, totalWords)
        }
    }

    val unigramAdjustments = phrasePlan.wordCounts.map { (word, delta) ->
        ExpandableBinaryDictionary.NgramCountAdjustment(arrayOf(word), delta)
    }
    val phraseAdjustments = phrasePlan.phrases.map { phrase ->
        ExpandableBinaryDictionary.NgramCountAdjustment(phrase.words.toTypedArray(), phrase.count)
    }
    val allAdjustments = unigramAdjustments + phraseAdjustments
    val totalAdjustments = allAdjustments.size
    var unigramsAdded = 0
    var unigramsFailed = 0
    var phrasesAdded = 0
    var phrasesFailed = 0
    val hasContextChanges = phrasePlan.contextKeysToClear.isNotEmpty()
    if (totalAdjustments > 0) {
        val locale = localeFromString(targetLocale)
        val dict = PersonalizationHelper.getUserHistoryDictionary(context, locale, null)
        dict.waitAllTasksForTests()
        val timestamp = (System.currentTimeMillis() / 1000L).toInt()
        val record = SwiftKeyPhraseImportStore.loadEntries(context, targetLocale).toMutableMap()
        val contextKeys = SwiftKeyPhraseImportStore.loadContextKeys(context, targetLocale).toMutableSet()
        val chunkSize = 200
        var index = 0
        while (index < totalAdjustments) {
            val end = minOf(index + chunkSize, totalAdjustments)
            val chunk = allAdjustments.subList(index, end)
            val applied = dict.adjustNgramEntryCounts(chunk, timestamp)
            for (i in chunk.indices) {
                val adjustment = chunk[i]
                val ok = applied.getOrElse(i) { false }
                val words = adjustment.words.toList()
                if (index + i < unigramAdjustments.size) {
                    if (ok) {
                        unigramsAdded++
                        record[words] = (record[words] ?: 0) + adjustment.delta
                    } else {
                        unigramsFailed++
                    }
                } else {
                    val phrase = phrasePlan.phrases[index + i - unigramAdjustments.size]
                    if (ok) {
                        val wasRecorded = record.containsKey(words)
                        record[words] = (record[words] ?: 0) + adjustment.delta
                        if (phrase.context) {
                            if (!wasRecorded || words in contextKeys) contextKeys.add(words)
                        } else {
                            contextKeys.remove(words)
                            phrasesAdded++
                        }
                    } else if (!phrase.context) {
                        phrasesFailed++
                    }
                }
            }
            index = end
            onProgress(SwiftKeyImportPhase.Phrases, index, totalAdjustments)
        }
        contextKeys.removeAll(phrasePlan.contextKeysToClear)
        dict.asyncFlushBinaryDictionary()
        dict.waitAllTasksForTests()
        SwiftKeyPhraseImportStore.save(context, targetLocale, record, contextKeys)
        if (DictionaryFacilitatorImpl.swipeDecoderDictionary != null) {
            DictionaryFacilitatorImpl.onAnyBinaryDictionaryClosed()
        }
    } else if (hasContextChanges) {
        val record = SwiftKeyPhraseImportStore.loadEntries(context, targetLocale).toMutableMap()
        val contextKeys = SwiftKeyPhraseImportStore.loadContextKeys(context, targetLocale).toMutableSet()
        contextKeys.removeAll(phrasePlan.contextKeysToClear)
        SwiftKeyPhraseImportStore.save(context, targetLocale, record, contextKeys)
    }
    return SwiftKeyImportOutcome(
        wordsAdded = wordsAdded,
        wordsFailed = wordsFailed,
        phrasesAdded = phrasesAdded,
        phrasesFailed = phrasesFailed,
        unigramsAdded = unigramsAdded,
        unigramsFailed = unigramsFailed
    )
}

fun undoSwiftKeyImport(
    context: Context,
    targetLocale: String,
    removeWords: Boolean,
    onProgress: (Int, Int) -> Unit = { _, _ -> }
): SwiftKeyUndoOutcome {
    var removedWords = 0
    if (removeWords) {
        removedWords = UserDictionaryIO(context).removeImported(targetLocale)
    }
    val entries = SwiftKeyPhraseImportStore.loadEntries(context, targetLocale)
    val contextKeys = SwiftKeyPhraseImportStore.loadContextKeys(context, targetLocale)
    var removedPhrases = 0
    if (entries.isNotEmpty()) {
        val locale = localeFromString(targetLocale)
        val dict = PersonalizationHelper.getUserHistoryDictionary(context, locale, null)
        dict.waitAllTasksForTests()
        val timestamp = (System.currentTimeMillis() / 1000L).toInt()
        val adjustments = entries.map { (words, count) ->
            ExpandableBinaryDictionary.NgramCountAdjustment(words.toTypedArray(), -count)
        }
        val chunkSize = 200
        var index = 0
        while (index < adjustments.size) {
            val end = minOf(index + chunkSize, adjustments.size)
            val chunk = adjustments.subList(index, end)
            dict.adjustNgramEntryCounts(chunk, timestamp)
            for (i in chunk.indices) {
                val words = chunk[i].words
                if (words.size >= 2 && words.toList() !in contextKeys) removedPhrases++
            }
            index = end
            onProgress(index, adjustments.size)
        }
        dict.asyncFlushBinaryDictionary()
        dict.waitAllTasksForTests()
        SwiftKeyPhraseImportStore.clear(context, targetLocale)
        if (DictionaryFacilitatorImpl.swipeDecoderDictionary != null) {
            DictionaryFacilitatorImpl.onAnyBinaryDictionaryClosed()
        }
    }
    return SwiftKeyUndoOutcome(removedWords = removedWords, removedPhrases = removedPhrases)
}

fun removeAllImportedSwiftKeyData(context: Context): SwiftKeyUndoOutcome {
    val removedWords = UserDictionaryIO(context).removeImported()
    var removedPhrases = 0
    for (locale in SwiftKeyPhraseImportStore.localesWithRecords(context)) {
        removedPhrases += undoSwiftKeyImport(context, locale, removeWords = false).removedPhrases
    }
    return SwiftKeyUndoOutcome(removedWords = removedWords, removedPhrases = removedPhrases)
}
