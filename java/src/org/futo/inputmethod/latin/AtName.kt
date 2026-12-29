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

fun hasAtNameLearningBoundary(textBeforeCursor: CharSequence?, word: String): Boolean {
    if (textBeforeCursor == null || textBeforeCursor.length < word.length) return false
    val start = textBeforeCursor.length - word.length
    val before = if (start > 0) Character.codePointBefore(textBeforeCursor, start) else -1
    return isAtNameStartBoundary(before)
}
