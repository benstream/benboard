package org.futo.inputmethod.latin

fun isWholeEmailAddress(text: String): Boolean {
    if (text.isEmpty()) return false
    val at = text.indexOf('@')
    if (at <= 0 || at != text.lastIndexOf('@') || at >= text.length - 1) return false
    return isEmailLocalPart(text.substring(0, at)) && isEmailDomain(text.substring(at + 1))
}

fun emailWordToLearn(chosenWord: String, textBeforeCursor: CharSequence?): String? {
    if (chosenWord.indexOf('@') < 0) return null
    var text = textBeforeCursor?.toString() ?: chosenWord
    val end = text.length
    val start = end - chosenWord.length
    if (start < 0 || !text.regionMatches(start, chosenWord, 0, chosenWord.length, ignoreCase = true)) {
        text = chosenWord
    }
    var tokenStart = text.length - chosenWord.length
    while (tokenStart > 0 && !text[tokenStart - 1].isWhitespace()) {
        tokenStart--
    }
    var token = text.substring(tokenStart)
    if (token.endsWith('.')) {
        val withoutFinalDot = token.dropLast(1)
        if (isWholeEmailAddress(withoutFinalDot)) token = withoutFinalDot
    }
    if (!isWholeEmailAddress(token)) {
        val withoutFinalDot = if (chosenWord.endsWith('.')) chosenWord.dropLast(1) else chosenWord
        if (!isWholeEmailAddress(withoutFinalDot)) return null
        token = withoutFinalDot
        tokenStart = text.length - chosenWord.length
    }
    if (tokenStart >= 2 && text[tokenStart - 1] == ' ' && text[tokenStart - 2] == '.') return null
    return token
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
