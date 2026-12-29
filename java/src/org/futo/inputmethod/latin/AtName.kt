package org.futo.inputmethod.latin

fun isWholeAtName(text: String): Boolean {
    if (text.length < 2 || text[0] != '@') return false
    val name = text.substring(1)
    if (name.length > 64) return false
    if (name.first() == '-' || name.last() == '-') return false
    var hasLetter = false
    var i = 0
    while (i < name.length) {
        val cp = name.codePointAt(i)
        if (Character.isLetterOrDigit(cp)) {
            if (Character.isLetter(cp)) hasLetter = true
        } else if (cp != '_'.code && cp != '-'.code) {
            return false
        }
        i += Character.charCount(cp)
    }
    return hasLetter
}

fun isAtNameStartBoundary(codePoint: Int): Boolean {
    if (codePoint == -1) return true
    return Character.isWhitespace(codePoint) || "([<{\"'".contains(codePoint.toChar())
}

private fun endsWithTypedWord(text: CharSequence, typedWord: String): Int {
    if (typedWord.isEmpty() || text.length < typedWord.length) return -1
    val start = text.length - typedWord.length
    if (!text.subSequence(start, text.length).toString().equals(typedWord, ignoreCase = true)) return -1
    return start
}

fun isAtNameTyping(typedWord: String, textBeforeCursor: CharSequence?): Boolean {
    if (textBeforeCursor == null) return false
    val start = endsWithTypedWord(textBeforeCursor, typedWord)
    if (start < 1 || textBeforeCursor[start - 1] != '@') return false
    val before = if (start > 1) Character.codePointBefore(textBeforeCursor, start - 1) else -1
    return isAtNameStartBoundary(before)
}

fun atNameWordToLearn(word: String, textBeforeCursor: CharSequence?): String? {
    if (word.length < 3 || word.contains('@')) return null
    if (!isAtNameTyping(word, textBeforeCursor)) return null
    val candidate = "@" + word
    return if (isWholeAtName(candidate)) candidate else null
}
