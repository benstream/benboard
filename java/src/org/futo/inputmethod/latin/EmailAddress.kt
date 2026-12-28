package org.futo.inputmethod.latin

fun isWholeEmailAddress(text: String): Boolean {
    if (text.isEmpty()) return false
    val at = text.indexOf('@')
    if (at <= 0 || at != text.lastIndexOf('@') || at >= text.length - 1) return false
    return isEmailLocalPart(text.substring(0, at)) && isEmailDomain(text.substring(at + 1))
}

fun emailWordToLearn(chosenWord: String, textBeforeCursor: CharSequence?): String? {
    if (chosenWord.indexOf('@') < 0) return null
    val text = textBeforeCursor?.toString() ?: return null
    val suffixStart = text.length - chosenWord.length
    if (suffixStart < 0 || !text.regionMatches(suffixStart, chosenWord, 0, chosenWord.length, ignoreCase = true)) {
        return null
    }
    var tokenStart = suffixStart
    while (tokenStart > 0 && !text[tokenStart - 1].isWhitespace()) {
        tokenStart--
    }
    if (tokenStart >= 2 && text[tokenStart - 1] == ' ' && text[tokenStart - 2] == '.') return null
    var token = text.substring(tokenStart)
    while (token.isNotEmpty() && token[0] in "([<{\"'") {
        token = token.substring(1)
    }
    if (token.startsWith("mailto:", ignoreCase = true)) token = token.substring(7)
    if (token.endsWith('.') && isWholeEmailAddress(token.dropLast(1))) token = token.dropLast(1)
    return if (isWholeEmailAddress(token)) token else null
}

fun isEmailAddressInProgress(text: String): Boolean {
    if (text.isEmpty()) return false
    val at = text.indexOf('@')
    if (at <= 0 || at != text.lastIndexOf('@') || at >= text.length - 1) return false
    val local = text.substring(0, at)
    val domain = text.substring(at + 1)
    if (domain.endsWith(".") || domain.contains("..")) return false
    return isEmailLocalPart(local) && isEmailDomainInProgress(domain)
}

private fun isEmailDomainInProgress(part: String): Boolean {
    if (part.isEmpty() || part.length > 253) return false
    if (part.first() == '.' || part.last() == '.' || part.contains("..")) return false
    for (label in part.split('.')) {
        if (label.isEmpty() || label.length > 63) return false
        if (label.first() == '-' || label.last() == '-') return false
        var i = 0
        while (i < label.length) {
            val cp = label.codePointAt(i)
            if (!(Character.isLetterOrDigit(cp) || cp == '-'.code)) return false
            i += Character.charCount(cp)
        }
    }
    return true
}

private fun isEmailLocalPart(part: String): Boolean {
    if (part.isEmpty() || part.length > 64) return false
    if (part.first() == '.' || part.last() == '.') return false
    var previousDot = false
    var hasLetterOrDigit = false
    var i = 0
    while (i < part.length) {
        val cp = part.codePointAt(i)
        when {
            Character.isLetterOrDigit(cp) -> hasLetterOrDigit = true
            cp == '.'.code -> if (previousDot) return false
            cp == '_'.code || cp == '%'.code || cp == '+'.code || cp == '-'.code ||
                cp == '\''.code || cp == '&'.code || cp == '#'.code -> Unit
            else -> return false
        }
        previousDot = cp == '.'.code
        i += Character.charCount(cp)
    }
    return hasLetterOrDigit
}

private fun isEmailDomain(part: String): Boolean {
    if (part.isEmpty() || part.length > 253) return false
    if (part.first() == '.' || part.last() == '.' || part.contains("..")) return false
    val labels = part.split('.')
    if (labels.size < 2) return false
    for (label in labels) {
        if (label.isEmpty() || label.length > 63) return false
        if (label.first() == '-' || label.last() == '-') return false
        var i = 0
        while (i < label.length) {
            val cp = label.codePointAt(i)
            if (!(Character.isLetterOrDigit(cp) || cp == '-'.code)) return false
            i += Character.charCount(cp)
        }
    }
    val tld = labels.last()
    return tld.length >= 2 && tld.any { Character.isLetter(it) }
}
