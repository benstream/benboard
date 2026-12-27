/*
 * The SwiftKey dynamic.lm reader below is adapted from ALEAPP's
 * scripts/artifacts/swiftkeyLanguageModel.py.
 *
 * MIT License
 *
 * Copyright (c) 2020 Alexis Brignoni
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 */
package org.futo.inputmethod.latin.uix

import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.CodingErrorAction

const val MAX_SWIFTKEY_LM_TERMS = 200_000
const val MAX_SWIFTKEY_LM_NODES = 500_000
const val MAX_SWIFTKEY_LM_DEPTH = 16
const val MAX_SWIFTKEY_LM_TERM_BYTES = 1024
const val MAX_SWIFTKEY_LM_APP_MODELS = 1000
const val MAX_SWIFTKEY_LM_APP_NAME_BYTES = 1024

// Indices 0 to 74 are the empty placeholder and SwiftKey's 74 built-in starter words.
const val SWIFTKEY_STARTER_TERM_COUNT = 75

enum class SwiftKeyLanguageModelError {
    FileTooLarge,
    TooManyEntries,
    Damaged,
    OldFormat,
    ReadFailed
}

enum class SwiftKeyLanguageModelSniff {
    Flue,
    OldFormat,
    NotModel
}

class SwiftKeySequence(val chain: IntArray, val count: Int) {
    override fun equals(other: Any?): Boolean =
        other is SwiftKeySequence && count == other.count && chain.contentEquals(other.chain)

    override fun hashCode(): Int = 31 * chain.contentHashCode() + count

    override fun toString(): String = "${chain.contentToString()}:$count"
}

data class SwiftKeyLanguageModel(
    val terms: List<String>,
    val nodes: List<SwiftKeySequence>,
    val appModelCount: Int,
    val written: Long?,
    val firstTrained: Long?,
    val lastTrained: Long?
)

data class SwiftKeyLanguageModelParseResult(
    val model: SwiftKeyLanguageModel? = null,
    val error: SwiftKeyLanguageModelError? = null
)

private class LanguageModelException(val error: SwiftKeyLanguageModelError) : Exception()

object SwiftKeyLanguageModelParser {
    private val SIGNATURE = "flue".toByteArray(Charsets.ISO_8859_1)
    private val CLOSING_TAGS = "dmapflue".toByteArray(Charsets.ISO_8859_1)
    private val VOCABULARY_TAG = "fluevoca".toByteArray(Charsets.ISO_8859_1)
    private val VOCA_TAG = "voca".toByteArray(Charsets.ISO_8859_1)
    private val SEQUENCE_TAG = "vocadmap".toByteArray(Charsets.ISO_8859_1)
    private val DMAP_TAG = "dmap".toByteArray(Charsets.ISO_8859_1)

    fun sniff(input: InputStream): SwiftKeyLanguageModelSniff {
        val buffered = if (input is BufferedInputStream) input else BufferedInputStream(input, 8192)
        val prefix = ByteArray(256)
        var length = 0
        try {
            buffered.mark(prefix.size + 4)
            while (length < prefix.size) {
                val n = buffered.read(prefix, length, prefix.size - length)
                if (n < 0) break
                length += n
            }
            buffered.reset()
        } catch (_: Exception) {
            return SwiftKeyLanguageModelSniff.NotModel
        }
        if (length >= 4 && matches(prefix, 0, SIGNATURE)) return SwiftKeyLanguageModelSniff.Flue
        val sample = String(prefix, 0, minOf(length, 256), Charsets.ISO_8859_1)
        if (sample.contains("Dynamic language model") || sample.contains("DynamicTermModel")) {
            return SwiftKeyLanguageModelSniff.OldFormat
        }
        return SwiftKeyLanguageModelSniff.NotModel
    }

    fun parse(openInput: () -> InputStream, maxBytes: Long = MAX_SWIFTKEY_FILE_BYTES): SwiftKeyLanguageModelParseResult {
        val stream = try {
            openInput()
        } catch (_: Exception) {
            return SwiftKeyLanguageModelParseResult(error = SwiftKeyLanguageModelError.ReadFailed)
        }
        return stream.use { parse(it, maxBytes) }
    }

    fun parse(input: InputStream, maxBytes: Long = MAX_SWIFTKEY_FILE_BYTES): SwiftKeyLanguageModelParseResult {
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        var total = 0L
        try {
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                total += n
                if (total > maxBytes) {
                    return SwiftKeyLanguageModelParseResult(error = SwiftKeyLanguageModelError.FileTooLarge)
                }
                out.write(buffer, 0, n)
            }
        } catch (_: Exception) {
            return SwiftKeyLanguageModelParseResult(error = SwiftKeyLanguageModelError.ReadFailed)
        }
        return parseBytes(out.toByteArray())
    }

    fun parseBytes(data: ByteArray): SwiftKeyLanguageModelParseResult {
        return try {
            SwiftKeyLanguageModelParseResult(model = readLanguageModel(data))
        } catch (e: LanguageModelException) {
            SwiftKeyLanguageModelParseResult(error = e.error)
        } catch (_: Exception) {
            SwiftKeyLanguageModelParseResult(error = SwiftKeyLanguageModelError.Damaged)
        }
    }

    private fun readLanguageModel(data: ByteArray): SwiftKeyLanguageModel {
        if (data.size < 28 || !matches(data, 0, SIGNATURE)) {
            throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        }
        if (u32(data, 4) != data.size - 8) {
            throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        }
        if (!matches(data, data.size - 8, CLOSING_TAGS)) {
            throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        }
        val headerLength = u32(data, 8)
        if (headerLength < 0 || 12L + headerLength > data.size - 8) {
            throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        }
        val header = headerFields(data, 12, headerLength)
        var offset = 12 + headerLength

        expect(data, offset, VOCABULARY_TAG)
        if (offset + 16 > data.size - 8) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        val vocabularyHeaderLength = u32(data, offset + 12)
        if (vocabularyHeaderLength < 0 || offset.toLong() + 16 + vocabularyHeaderLength > data.size - 8) {
            throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        }
        offset += 16 + vocabularyHeaderLength

        expect(data, offset, VOCA_TAG)
        if (offset + 8 > data.size - 8) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        val textLength = u32(data, offset + 4)
        if (textLength < 0 || offset.toLong() + 8 + textLength > data.size - 8) {
            throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        }
        val textStart = offset + 8
        offset = textStart + textLength
        if (offset + 4 > data.size - 8) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        val entryCount = u32(data, offset)
        val lengths: ByteArray
        if (textLength == 0 && entryCount == -1) {
            lengths = ByteArray(0)
        } else {
            if (entryCount < 0 || entryCount > MAX_SWIFTKEY_LM_TERMS) {
                throw LanguageModelException(SwiftKeyLanguageModelError.TooManyEntries)
            }
            if (offset.toLong() + 4 + entryCount > data.size - 8) {
                throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            }
            lengths = data.copyOfRange(offset + 4, offset + 4 + entryCount)
            offset += 4 + entryCount
            var sum = 0L
            for (b in lengths) {
                val length = b.toInt() and 0xff
                if (length > MAX_SWIFTKEY_LM_TERM_BYTES) {
                    throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
                }
                sum += length
            }
            if (sum != textLength.toLong()) {
                throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            }
        }
        val terms = ArrayList<String>(lengths.size)
        var position = 0
        for (index in lengths.indices) {
            val length = lengths[index].toInt() and 0xff
            val raw = unmaskTerm(data, textStart + position, length, index)
            position += length
            terms.add(decodeUtf8(raw))
        }
        if (position != textLength) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)

        val mapOffset = indexOf(data, SEQUENCE_TAG, offset)
        if (mapOffset < 0) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        offset = mapOffset
        if (offset + 16 > data.size - 8) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        val mapHeaderLength = u32(data, offset + 12)
        if (mapHeaderLength < 0 || offset.toLong() + 16 + mapHeaderLength > data.size - 8) {
            throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        }
        val mapHeader = headerFields(data, offset + 16, mapHeaderLength)
        offset += 16 + mapHeaderLength
        expect(data, offset, DMAP_TAG)
        if (offset + 8 > data.size - 8) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        val nodeCount = u32(data, offset + 4)
        if (nodeCount < 0) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        if (nodeCount > MAX_SWIFTKEY_LM_NODES) {
            throw LanguageModelException(SwiftKeyLanguageModelError.TooManyEntries)
        }
        val termCount = maxOf(terms.size, 1)
        val trie = readTrie(data, offset + 8, nodeCount, termCount)
        val nodes = trie.first
        offset = trie.second

        if (offset + 4 > data.size - 8) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        val appModelCount = u32(data, offset)
        offset += 4
        if (appModelCount < 0 || appModelCount > MAX_SWIFTKEY_LM_APP_MODELS) {
            throw LanguageModelException(SwiftKeyLanguageModelError.TooManyEntries)
        }
        for (i in 0 until appModelCount) {
            if (offset + 4 > data.size - 8) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            val nameLength = u32(data, offset)
            if (nameLength <= 0 || nameLength > MAX_SWIFTKEY_LM_APP_NAME_BYTES) {
                throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            }
            if (offset.toLong() + 4 + nameLength > data.size - 8) {
                throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            }
            if (data[offset + 4 + nameLength - 1] != 0.toByte()) {
                throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            }
            offset += 4 + nameLength
            if (offset + 12 > data.size - 8) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            val appNodeCount = u32(data, offset + 8)
            if (appNodeCount < 0) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            if (appNodeCount > MAX_SWIFTKEY_LM_NODES) {
                throw LanguageModelException(SwiftKeyLanguageModelError.TooManyEntries)
            }
            val appTrie = readTrie(data, offset + 12, appNodeCount, termCount)
            offset = appTrie.second
        }
        if (offset != data.size - 8) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)

        return SwiftKeyLanguageModel(
            terms = terms,
            nodes = nodes,
            appModelCount = appModelCount,
            written = storedTime(header, 3),
            firstTrained = storedTime(mapHeader, 2),
            lastTrained = storedTime(mapHeader, 3)
        )
    }

    private fun readTrie(
        data: ByteArray,
        start: Int,
        nodeCount: Int,
        termCount: Int
    ): Pair<List<SwiftKeySequence>, Int> {
        val nodes = ArrayList<SwiftKeySequence>(minOf(nodeCount, 4096))
        val stack = IntArray(MAX_SWIFTKEY_LM_DEPTH)
        var depth = 0
        var offset = start
        val limit = data.size - 8
        while (nodes.size < nodeCount) {
            if (offset + 2 > limit) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            val termIndex = u16(data, offset)
            offset += 2
            if (termIndex == 0) {
                if (depth == 0) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
                depth--
                continue
            }
            if (termIndex >= termCount) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            if (offset + 4 > limit) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            val count = u32(data, offset)
            offset += 4
            if (count < 0) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            if (depth >= MAX_SWIFTKEY_LM_DEPTH) {
                throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            }
            stack[depth++] = termIndex
            nodes.add(SwiftKeySequence(stack.copyOf(depth), count))
        }
        val closing = 2 * depth
        if (offset + closing > limit) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        for (i in 0 until closing) {
            if (data[offset + i] != 0.toByte()) {
                throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            }
        }
        return nodes to (offset + closing)
    }

    private fun headerFields(data: ByteArray, start: Int, length: Int): Map<Int, Any> {
        val fields = HashMap<Int, Any>()
        var offset = start
        val end = start + length
        while (offset < end) {
            val tagResult = readVarint(data, offset, end)
            val tag = tagResult.first
            offset = tagResult.second
            val number = (tag ushr 3).toInt()
            val wireType = (tag and 7L).toInt()
            if (number <= 0) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            when (wireType) {
                0 -> {
                    val value = readVarint(data, offset, end)
                    offset = value.second
                    fields[number] = value.first
                }
                2 -> {
                    val lengthResult = readVarint(data, offset, end)
                    offset = lengthResult.second
                    val fieldLength = lengthResult.first
                    if (fieldLength < 0 || fieldLength > (end - offset).toLong()) {
                        throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
                    }
                    fields[number] = data.copyOfRange(offset, offset + fieldLength.toInt())
                    offset += fieldLength.toInt()
                }
                else -> throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            }
        }
        return fields
    }

    private fun readVarint(data: ByteArray, start: Int, end: Int): Pair<Long, Int> {
        var value = 0L
        var shift = 0
        var offset = start
        while (true) {
            if (offset >= end) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            val b = data[offset].toInt() and 0xff
            offset++
            if (shift >= 64) throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
            value = value or ((b and 0x7f).toLong() shl shift)
            if ((b and 0x80) == 0) return value to offset
            shift += 7
        }
    }

    private fun storedTime(fields: Map<Int, Any>, number: Int): Long? {
        val value = fields[number] as? Long ?: return null
        return if (value in 0..0xffffffffL) value else null
    }

    private fun unmaskTerm(data: ByteArray, start: Int, length: Int, index: Int): ByteArray {
        val maskedIndex = index and 0xffff
        val base = (maskedIndex xor 0xff) + length
        val out = ByteArray(length)
        for (position in 0 until length) {
            val mask = ((position * maskedIndex * 0xad) xor base) and 0xff
            out[position] = (data[start + position].toInt() xor mask).toByte()
        }
        return out
    }

    private fun decodeUtf8(bytes: ByteArray): String {
        val decoder = Charsets.UTF_8.newDecoder()
            .onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT)
        return try {
            decoder.decode(ByteBuffer.wrap(bytes)).toString()
        } catch (_: CharacterCodingException) {
            throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        }
    }

    private fun u16(data: ByteArray, offset: Int): Int {
        if (offset < 0 || offset + 2 > data.size) {
            throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        }
        return (data[offset].toInt() and 0xff) or
            ((data[offset + 1].toInt() and 0xff) shl 8)
    }

    private fun u32(data: ByteArray, offset: Int): Int {
        if (offset < 0 || offset + 4 > data.size) {
            throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        }
        return (data[offset].toInt() and 0xff) or
            ((data[offset + 1].toInt() and 0xff) shl 8) or
            ((data[offset + 2].toInt() and 0xff) shl 16) or
            ((data[offset + 3].toInt() and 0xff) shl 24)
    }

    private fun matches(data: ByteArray, offset: Int, tag: ByteArray): Boolean {
        if (offset < 0 || offset + tag.size > data.size) return false
        for (i in tag.indices) {
            if (data[offset + i] != tag[i]) return false
        }
        return true
    }

    private fun expect(data: ByteArray, offset: Int, tag: ByteArray) {
        if (!matches(data, offset, tag)) {
            throw LanguageModelException(SwiftKeyLanguageModelError.Damaged)
        }
    }

    private fun indexOf(data: ByteArray, needle: ByteArray, from: Int): Int {
        if (needle.isEmpty()) return from
        val last = data.size - needle.size
        var i = maxOf(from, 0)
        while (i <= last) {
            var j = 0
            while (j < needle.size && data[i + j] == needle[j]) j++
            if (j == needle.size) return i
            i++
        }
        return -1
    }
}
