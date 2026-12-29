package org.futo.inputmethod.latin

fun isWholeAtName(text: String): Boolean {
    if (text.length < 2 || text[0] != '@') return false
    val name = text.substring(1)
    if (name.length > 64) return false
    if (name.first() == '-' || name.last() == '-') return false
    var hasLetterOrDigit = false
    var i = 0
    while (i < name.length) {
        val cp = name.codePointAt(i)
        if (Character.isLetterOrDigit(cp)) {
            hasLetterOrDigit = true
        } else if (cp != '_'.code && cp != '-'.code) {
            return false
        }
        i += Character.charCount(cp)
    }
    return hasLetterOrDigit
}
