package org.futo.inputmethod.latin.uix

import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream

class SwiftKeyLanguageModelTest {
    private fun u16(value: Int) = byteArrayOf(
        (value and 0xff).toByte(),
        ((value ushr 8) and 0xff).toByte()
    )

    private fun u32(value: Int) = byteArrayOf(
        (value and 0xff).toByte(),
        ((value ushr 8) and 0xff).toByte(),
        ((value ushr 16) and 0xff).toByte(),
        ((value ushr 24) and 0xff).toByte()
    )

    private fun varint(value: Int): ByteArray {
        val out = ByteArrayOutputStream()
        var x = value
        while (x > 127) {
            out.write((x and 127) or 128)
            x = x ushr 7
        }
        out.write(x)
        return out.toByteArray()
    }

    private fun mask(term: String, index: Int): ByteArray {
        val bytes = term.toByteArray(Charsets.UTF_8)
        val maskedIndex = index and 0xffff
        val base = (maskedIndex xor 0xff) + bytes.size
        return ByteArray(bytes.size) { position ->
            val mask = ((position * maskedIndex * 0xad) xor base) and 0xff
            (bytes[position].toInt() xor mask).toByte()
        }
    }

    private fun node(termIndex: Int, count: Int) = u16(termIndex) + u32(count)

    private val zero = byteArrayOf(0, 0)

    private fun buildModel(
        terms: List<String>,
        trie: ByteArray,
        nodeCount: Int,
        appModels: ByteArray = u32(0),
        header: ByteArray = ByteArray(0),
        mapHeader: ByteArray = ByteArray(0)
    ): ByteArray {
        val textOut = ByteArrayOutputStream()
        for (i in terms.indices) textOut.write(mask(terms[i], i))
        val text = textOut.toByteArray()
        val lengths = terms.map { it.toByteArray(Charsets.UTF_8).size.toByte() }.toByteArray()
        val voca = "fluevoca".toByteArray(Charsets.ISO_8859_1) + u32(0) + u32(0) +
            "voca".toByteArray(Charsets.ISO_8859_1) + u32(text.size) + text +
            u32(terms.size) + lengths
        val body = u32(header.size) + header + voca +
            "vocadmap".toByteArray(Charsets.ISO_8859_1) + u32(0) + u32(mapHeader.size) + mapHeader +
            "dmap".toByteArray(Charsets.ISO_8859_1) + u32(nodeCount) + trie + appModels +
            "dmapflue".toByteArray(Charsets.ISO_8859_1)
        return "flue".toByteArray(Charsets.ISO_8859_1) + u32(body.size) + body
    }

    private fun parse(data: ByteArray) = SwiftKeyLanguageModelParser.parseBytes(data)

    @Test
    fun readsTheSameTermsAndCountsAsThePythonReader() {
        val terms = listOf("", "hello", "ben", "board", "café")
        val trie = node(1, 5) + node(2, 3) + node(3, 2) + zero + zero + zero + node(4, 7) + zero
        val appModels = u32(1) + u32(8) + "com.app".toByteArray(Charsets.ISO_8859_1) +
            byteArrayOf(0) + u32(1) + u32(0) + u32(1) + node(2, 9) + zero
        val mapHeader = byteArrayOf(0x10) + varint(1700000000) + byteArrayOf(0x18) + varint(1766700000)
        val data = buildModel(terms, trie, 4, appModels, mapHeader = mapHeader)

        val result = parse(data)
        assertNull(result.error)
        val model = result.model
        assertNotNull(model)
        assertEquals(listOf("", "hello", "ben", "board", "café"), model!!.terms)
        assertEquals(4, model.nodes.size)
        assertArrayEquals(intArrayOf(1), model.nodes[0].chain)
        assertEquals(5, model.nodes[0].count)
        assertArrayEquals(intArrayOf(1, 2), model.nodes[1].chain)
        assertEquals(3, model.nodes[1].count)
        assertArrayEquals(intArrayOf(1, 2, 3), model.nodes[2].chain)
        assertEquals(2, model.nodes[2].count)
        assertArrayEquals(intArrayOf(4), model.nodes[3].chain)
        assertEquals(7, model.nodes[3].count)
        assertEquals(1, model.appModelCount)
        assertNull(model.written)
        assertEquals(1700000000L, model.firstTrained!!)
        assertEquals(1766700000L, model.lastTrained!!)
    }

    @Test
    fun readsEmptyVocabularySpecialCase() {
        val voca = "fluevoca".toByteArray(Charsets.ISO_8859_1) + u32(0) + u32(0) +
            "voca".toByteArray(Charsets.ISO_8859_1) + u32(0) + u32(-1)
        val body = u32(0) + voca +
            "vocadmap".toByteArray(Charsets.ISO_8859_1) + u32(0) + u32(0) +
            "dmap".toByteArray(Charsets.ISO_8859_1) + u32(0) + u32(0) +
            "dmapflue".toByteArray(Charsets.ISO_8859_1)
        val data = "flue".toByteArray(Charsets.ISO_8859_1) + u32(body.size) + body
        val result = parse(data)
        assertNull(result.error)
        val model = result.model!!
        assertEquals(emptyList<String>(), model.terms)
        assertEquals(0, model.nodes.size)
    }

    private fun starterModel(): ByteArray {
        val terms = ArrayList<String>()
        terms.add("")
        for (i in 1..74) terms.add("starter%02d".format(i))
        terms.addAll(listOf("zqxalpha", "zqxbeta", "zqxgamma", "zqxdelta", "zqxepsilon"))
        val trie = node(75, 40) + node(76, 30) + node(77, 20) + node(78, 10) +
            zero + zero + zero + zero +
            node(79, 5) + zero +
            node(1, 15) + node(75, 15) + zero + zero +
            node(2, 7) + node(3, 7) + zero + zero
        return buildModel(terms, trie, 9)
    }

    @Test
    fun planLeavesOutStarterWordsAndKeepsLearnedPhrases() {
        val model = parse(starterModel()).model!!
        val plan = planSwiftKeyPhraseImport(model, emptyMap())

        assertEquals(
            listOf("zqxalpha", "zqxbeta", "zqxgamma", "zqxdelta", "zqxepsilon"),
            plan.learnedWords
        )
        assertEquals(5, plan.learnedWordsFound)
        assertEquals(74, plan.starterWordsLeftOut)
        assertEquals(4, plan.phrasesFound)
        assertEquals(1, plan.skippedPhrases)
        assertEquals(0, plan.skippedTerms)
        assertEquals(0, plan.leftOutPhrases)
        assertEquals(0, plan.alreadyImportedPhrases)
        assertEquals(0, plan.alreadyImportedWords)

        assertEquals(4, plan.phrases.size)
        assertEquals(listOf("zqxalpha", "zqxbeta"), plan.phrases[0].words)
        assertEquals(30, plan.phrases[0].count)
        assertEquals(listOf("zqxalpha", "zqxbeta", "zqxgamma"), plan.phrases[1].words)
        assertEquals(20, plan.phrases[1].count)
        assertEquals(listOf("starter01", "zqxalpha"), plan.phrases[2].words)
        assertEquals(15, plan.phrases[2].count)
        assertEquals(listOf("zqxalpha", "zqxbeta", "zqxgamma", "zqxdelta"), plan.phrases[3].words)
        assertEquals(10, plan.phrases[3].count)

        assertEquals(40, plan.wordCounts["zqxalpha"])
        assertEquals(1, plan.wordCounts["zqxbeta"])
        assertEquals(1, plan.wordCounts["zqxgamma"])
        assertEquals(1, plan.wordCounts["zqxdelta"])
        assertEquals(15, plan.wordCounts["starter01"])
        assertNull(plan.wordCounts["zqxepsilon"])
        assertNull(plan.wordCounts["starter02"])
    }

    @Test
    fun planAddsOnlyWhatIsNotAlreadyImported() {
        val model = parse(starterModel()).model!!
        val existing = mapOf(
            listOf("zqxalpha", "zqxbeta") to 30,
            listOf("zqxalpha", "zqxbeta", "zqxgamma") to 10,
            listOf("zqxalpha") to 40
        )
        val plan = planSwiftKeyPhraseImport(model, existing)

        assertEquals(1, plan.alreadyImportedPhrases)
        assertEquals(1, plan.alreadyImportedWords)
        assertEquals(3, plan.phrases.size)
        val trigram = plan.phrases.first { it.words == listOf("zqxalpha", "zqxbeta", "zqxgamma") }
        assertEquals(10, trigram.count)
        assertTrue(plan.phrases.none { it.words == listOf("zqxalpha", "zqxbeta") })
        assertNull(plan.wordCounts["zqxalpha"])
        assertEquals(1, plan.wordCounts["zqxbeta"])
    }

    private fun termsWithLearned(learned: List<String>): List<String> {
        val terms = ArrayList<String>()
        terms.add("")
        for (i in 1..74) terms.add("starter%02d".format(i))
        terms.addAll(learned)
        return terms
    }

    @Test
    fun planCapsCountsAtTenThousand() {
        val terms = termsWithLearned(listOf("zqxalpha", "zqxbeta"))
        val trie = node(75, 70000) + node(76, 70000) + zero + zero
        val model = parse(buildModel(terms, trie, 2)).model!!
        val plan = planSwiftKeyPhraseImport(model, emptyMap())

        assertEquals(10_000, plan.wordCounts["zqxalpha"])
        assertEquals(10_000, plan.phrases.single().count)
    }

    @Test
    fun planCapsDistinctWordsAtSixThousand() {
        val learned = (1..6500).map { "w%04d".format(it) }
        val terms = termsWithLearned(learned)
        val trie = ByteArrayOutputStream()
        var nodes = 0
        for (i in 1..6500) {
            trie.write(node(74 + i, 1))
            nodes++
            if (i < 6500) {
                trie.write(node(74 + i + 1, 10_000 - i))
                nodes++
                trie.write(zero)
            }
            trie.write(zero)
        }
        val model = parse(buildModel(terms, trie.toByteArray(), nodes)).model!!
        val plan = planSwiftKeyPhraseImport(model, emptyMap())

        val words = plan.phrases.flatMap { it.words }.toSet()
        assertEquals(6_000, words.size)
        assertEquals(5_999, plan.phrases.size)
        assertEquals(500, plan.leftOutPhrases)
        assertEquals(6_499, plan.phrasesFound)
        assertEquals(6_000, plan.wordCounts.size)
    }

    @Test
    fun planImportsLeadingPartOfStarterOnlyPhrase() {
        val terms = termsWithLearned(listOf("zqxalpha"))
        val trie = node(1, 5) + node(2, 5) + node(75, 12) + zero + zero + zero
        val model = parse(buildModel(terms, trie, 3)).model!!
        val plan = planSwiftKeyPhraseImport(model, emptyMap())

        assertEquals(1, plan.phrasesFound)
        val keys = plan.phrases.map { it.words }
        assertTrue(keys.contains(listOf("starter01", "starter02", "zqxalpha")))
        assertTrue(keys.contains(listOf("starter01", "starter02")))
        assertEquals(12, plan.phrases.first { it.words == listOf("starter01", "starter02") }.count)
        assertEquals(12, plan.phrases.first { it.words == listOf("starter01", "starter02", "zqxalpha") }.count)
    }

    @Test
    fun planImportsLeadingPartsOfFourWordPhrase() {
        val terms = termsWithLearned(listOf("zqxalpha"))
        val trie = node(1, 5) + node(2, 5) + node(3, 5) + node(75, 9) + zero + zero + zero + zero
        val model = parse(buildModel(terms, trie, 4)).model!!
        val plan = planSwiftKeyPhraseImport(model, emptyMap())

        val keys = plan.phrases.map { it.words }.toSet()
        assertTrue(keys.contains(listOf("starter01", "starter02", "starter03", "zqxalpha")))
        assertTrue(keys.contains(listOf("starter01", "starter02", "starter03")))
        assertTrue(keys.contains(listOf("starter01", "starter02")))
        assertEquals(9, plan.phrases.first { it.words == listOf("starter01", "starter02") }.count)
        assertEquals(9, plan.phrases.first { it.words == listOf("starter01", "starter02", "starter03") }.count)
    }

    @Test
    fun planCapsStoredEntriesPerLevel() {
        val learned = (1..200).map { "w%03d".format(it) }
        val terms = termsWithLearned(learned)
        val trie = ByteArrayOutputStream()
        var nodes = 0
        var bigrams = 0
        for (i in 1..200) {
            trie.write(node(74 + i, 1))
            nodes++
            for (j in 1..200) {
                if (i == j) continue
                if (bigrams >= 15_000) break
                trie.write(node(74 + j, 2))
                nodes++
                trie.write(zero)
                bigrams++
            }
            trie.write(zero)
        }
        trie.write(node(74 + 1, 1))
        nodes++
        trie.write(node(74 + 200, 1))
        nodes++
        trie.write(node(74 + 199, 1))
        nodes++
        trie.write(zero)
        trie.write(zero)
        trie.write(zero)
        val model = parse(buildModel(terms, trie.toByteArray(), nodes)).model!!
        val plan = planSwiftKeyPhraseImport(model, emptyMap())

        assertEquals(15_001, plan.phrasesFound)
        assertEquals(15_000, plan.phrases.size)
        assertEquals(1, plan.leftOutPhrases)
        assertTrue(plan.phrases.none { it.words == listOf("w001", "w200", "w199") })
    }

    @Test
    fun planCountsLeadingPartPlaceholders() {
        val learned = (1..200).map { "w%03d".format(it) }
        val terms = termsWithLearned(learned)
        val trie = ByteArrayOutputStream()
        var nodes = 0
        var bigrams = 0
        for (i in 1..200) {
            trie.write(node(74 + i, 1))
            nodes++
            for (j in 1..200) {
                if (i == j) continue
                if (bigrams >= 14_999) break
                trie.write(node(74 + j, 2))
                nodes++
                trie.write(zero)
                bigrams++
            }
            trie.write(zero)
        }
        trie.write(node(74 + 1, 1))
        nodes++
        trie.write(node(74 + 200, 1))
        nodes++
        trie.write(node(74 + 199, 1))
        nodes++
        trie.write(node(74 + 198, 1))
        nodes++
        trie.write(zero)
        trie.write(zero)
        trie.write(zero)
        trie.write(zero)
        val model = parse(buildModel(terms, trie.toByteArray(), nodes)).model!!
        val plan = planSwiftKeyPhraseImport(model, emptyMap())

        assertEquals(15_000, plan.phrasesFound)
        assertEquals(14_999, plan.phrases.size)
        assertEquals(1, plan.leftOutPhrases)
        assertTrue(plan.phrases.none { it.words == listOf("w001", "w200", "w199", "w198") })
    }

    private fun chainModel(prefix: String, words: Int): SwiftKeyLanguageModel {
        val learned = (1..words).map { "%s%04d".format(prefix, it) }
        val terms = termsWithLearned(learned)
        val trie = ByteArrayOutputStream()
        var nodes = 0
        for (i in 1..words) {
            trie.write(node(74 + i, 1))
            nodes++
            if (i < words) {
                trie.write(node(74 + i + 1, 10))
                nodes++
                trie.write(zero)
            }
            trie.write(zero)
        }
        return parse(buildModel(terms, trie.toByteArray(), nodes)).model!!
    }

    @Test
    fun planStartsCapsFromExistingRecord() {
        val first = planSwiftKeyPhraseImport(chainModel("a", 4000), emptyMap())
        assertEquals(4_000, first.wordCounts.size)
        assertEquals(3_999, first.phrases.size)
        val record = HashMap<List<String>, Int>()
        for ((word, count) in first.wordCounts) record[listOf(word)] = count
        for (phrase in first.phrases) record[phrase.words] = phrase.count

        val second = planSwiftKeyPhraseImport(chainModel("b", 4000), record)
        assertEquals(1_999, second.phrases.size)
        assertEquals(2_000, second.leftOutPhrases)
        assertEquals(2_000, second.wordCounts.size)
    }

    @Test
    fun rejectsDamagedAndTruncatedFiles() {
        val good = starterModel()
        assertEquals(SwiftKeyLanguageModelError.Damaged, parse(good.copyOf(good.size - 1)).error)
        assertEquals(SwiftKeyLanguageModelError.Damaged, parse(good.copyOf(20)).error)

        val badSize = good.copyOf()
        badSize[4] = (badSize[4] + 1).toByte()
        assertEquals(SwiftKeyLanguageModelError.Damaged, parse(badSize).error)

        val badClosing = good.copyOf()
        badClosing[badClosing.size - 1] = 'x'.code.toByte()
        assertEquals(SwiftKeyLanguageModelError.Damaged, parse(badClosing).error)

        val badSignature = good.copyOf()
        badSignature[0] = 'x'.code.toByte()
        assertEquals(SwiftKeyLanguageModelError.Damaged, parse(badSignature).error)
    }

    @Test
    fun rejectsTermIndexOutsideVocabulary() {
        val terms = listOf("", "hello")
        val trie = node(2, 5) + zero
        val data = buildModel(terms, trie, 1)
        assertEquals(SwiftKeyLanguageModelError.Damaged, parse(data).error)
    }

    private fun maskedByte(value: Int, position: Int, index: Int, length: Int): Byte {
        val maskedIndex = index and 0xffff
        val base = (maskedIndex xor 0xff) + length
        val mask = ((position * maskedIndex * 0xad) xor base) and 0xff
        return (value xor mask).toByte()
    }

    @Test
    fun rejectsInvalidUtf8Term() {
        val terms = listOf("", "hello")
        val trie = node(1, 5) + zero
        val data = buildModel(terms, trie, 1).copyOf()
        val textStart = findTextStart(data)
        data[textStart + 4] = maskedByte(0xff, 4, 1, 5)
        assertEquals(SwiftKeyLanguageModelError.Damaged, parse(data).error)
    }

    private fun findTextStart(data: ByteArray): Int {
        val tag = "voca".toByteArray(Charsets.ISO_8859_1)
        for (i in 0 until data.size - 4) {
            if (data[i] == tag[0] && data[i + 1] == tag[1] && data[i + 2] == tag[2] && data[i + 3] == tag[3]) {
                return i + 8
            }
        }
        return -1
    }

    @Test
    fun enforcesSizeAndEntryLimits() {
        val data = starterModel()
        val tooLarge = SwiftKeyLanguageModelParser.parse(ByteArrayInputStream(data), maxBytes = 10)
        assertEquals(SwiftKeyLanguageModelError.FileTooLarge, tooLarge.error)

        val manyTerms = (0..MAX_SWIFTKEY_LM_TERMS).map { if (it == 0) "" else "w$it" }
        val trie = node(1, 1) + zero
        val tooMany = parse(buildModel(manyTerms, trie, 1))
        assertEquals(SwiftKeyLanguageModelError.TooManyEntries, tooMany.error)
    }

    @Test
    fun sniffDetectsFlueOldFormatAndOtherFiles() {
        assertEquals(
            SwiftKeyLanguageModelSniff.Flue,
            SwiftKeyLanguageModelParser.sniff(ByteArrayInputStream(starterModel()))
        )
        assertEquals(
            SwiftKeyLanguageModelSniff.OldFormat,
            SwiftKeyLanguageModelParser.sniff(
                ByteArrayInputStream("Dynamic language model created in DynamicTermModel\n".toByteArray(Charsets.UTF_8))
            )
        )
        assertEquals(
            SwiftKeyLanguageModelSniff.NotModel,
            SwiftKeyLanguageModelParser.sniff(ByteArrayInputStream("hello\nworld\n".toByteArray(Charsets.UTF_8)))
        )
    }

    @Test
    fun importRecordRoundTripsAndCountsPhrases() {
        val entries = mapOf(
            listOf("zqxalpha") to 40,
            listOf("zqxalpha", "zqxbeta") to 30,
            listOf("zqxalpha", "zqxbeta", "zqxgamma") to 20
        )
        assertTrue(entries.isNotEmpty())
        val json = Json { ignoreUnknownKeys = true }
        val record = SwiftKeyImportRecord(locale = "en_US", entries = entries.map { SwiftKeyImportEntry(it.key, it.value) })
        val text = json.encodeToString(record)
        val decoded = json.decodeFromString<SwiftKeyImportRecord>(text)
        assertEquals("en_US", decoded.locale)
        assertEquals(3, decoded.entries.size)
        assertEquals(listOf("zqxalpha", "zqxbeta"), decoded.entries[1].words)
        assertEquals(30, decoded.entries[1].count)
    }
}
