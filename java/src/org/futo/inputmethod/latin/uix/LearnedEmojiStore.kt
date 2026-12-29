package org.futo.inputmethod.latin.uix

import android.content.Context
import android.view.inputmethod.EditorInfo
import androidx.datastore.preferences.core.stringPreferencesKey
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.futo.inputmethod.latin.InputAttributes
import org.futo.inputmethod.latin.LearnedEmoji
import org.futo.inputmethod.latin.settings.Settings

object LearnedEmojiStore {
    val learnedEmojiKey = stringPreferencesKey("learnedEmojisAfterWords")
    private val writeMutex = Mutex()

    fun suggest(word: String): String? {
        val stored = DataStoreHelper.getSetting(learnedEmojiKey, "")
        if (stored.isEmpty()) return null
        return LearnedEmoji.suggest(stored, word)
    }

    @JvmStatic
    fun clearBlocking(context: Context) {
        runBlocking { clear(context) }
    }

    suspend fun clear(context: Context) {
        writeMutex.withLock {
            context.setSetting(learnedEmojiKey, "")
        }
    }

    suspend fun record(context: Context, word: String, emoji: String) {
        if (context.isDeviceLocked) return
        if (IncognitoMode.isEnabled(context)) return
        writeMutex.withLock {
            val stored = context.getSetting(learnedEmojiKey, "")
            val updated = LearnedEmoji.record(stored, word, emoji)
            if (updated != stored) {
                context.setSetting(learnedEmojiKey, updated)
            }
        }
    }

    fun isLearningAllowed(context: Context, editorInfo: EditorInfo?): Boolean {
        if (context.isDeviceLocked) return false
        if (IncognitoMode.isEnabled(context)) return false
        val prefs = PreferenceUtils.getDefaultSharedPreferences(context)
        if (!prefs.getBoolean(Settings.PREF_KEY_USE_PERSONALIZED_DICTS, true)) return false
        if (editorInfo == null) return false
        val attributes = InputAttributes(editorInfo, false, context.packageName)
        if (attributes.mIsPasswordField) return false
        if (attributes.mIsCodeField) return false
        if (attributes.mNoLearning) return false
        return true
    }

    fun rememberTextBefore(
        context: Context,
        textBefore: CharSequence?,
        emoji: String,
        editorInfo: EditorInfo?,
        scope: CoroutineScope
    ) {
        if (!isLearningAllowed(context, editorInfo)) return
        if (!LearnedEmoji.isLearnableEmoji(emoji)) return
        val word = LearnedEmoji.wordBeforeCursor(textBefore) ?: return
        scope.launch(Dispatchers.IO) {
            record(context, word, emoji)
        }
    }
}
