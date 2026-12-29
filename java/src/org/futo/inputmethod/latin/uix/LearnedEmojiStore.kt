package org.futo.inputmethod.latin.uix

import android.content.Context
import androidx.datastore.preferences.core.stringPreferencesKey
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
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

    fun rememberTextBefore(
        context: Context,
        textBefore: CharSequence?,
        emoji: String,
        scope: CoroutineScope
    ) {
        if (context.isDeviceLocked) return
        if (IncognitoMode.isEnabled(context)) return
        val settings = Settings.getInstance().current
        if (settings.mInputAttributes.mIsPasswordField) return
        if (!settings.isPersonalizationEnabled) return
        if (settings.mNoLearning) return
        if (!LearnedEmoji.isLearnableEmoji(emoji)) return
        val word = LearnedEmoji.wordBeforeCursor(textBefore) ?: return
        scope.launch(Dispatchers.IO) {
            record(context, word, emoji)
        }
    }
}
