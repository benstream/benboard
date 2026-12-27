package org.futo.inputmethod.keyboard

import org.futo.inputmethod.latin.common.Constants

/**
 * The empty area below the bottom row of keys, between the comma key's left edge and the period
 * key's right edge. Taps here count as the space bar.
 */
class SpaceBelowHitArea(
    val left: Int,
    val right: Int,
    val top: Int,
    val spaceKey: Key,
) {
    fun contains(x: Int, y: Int): Boolean = x in left..right && y >= top

    companion object {
        @JvmStatic
        fun compute(keys: List<Key>?): SpaceBelowHitArea? {
            if (keys.isNullOrEmpty()) return null

            var bottomRow = -1
            for (key in keys) {
                if (!key.isSpacer && key.row > bottomRow) bottomRow = key.row
            }
            if (bottomRow < 0) return null

            var comma: Key? = null
            var period: Key? = null
            var space: Key? = null
            var bottom = Int.MIN_VALUE
            for (key in keys) {
                if (key.row != bottomRow || key.isSpacer) continue
                val keyBottom = key.y + key.height
                if (keyBottom > bottom) bottom = keyBottom
                when (key.code) {
                    Constants.CODE_COMMA -> comma = key
                    Constants.CODE_PERIOD -> period = key
                    Constants.CODE_SPACE -> space = key
                }
            }
            if (bottom == Int.MIN_VALUE) return null

            if (space == null) {
                space = keys.firstOrNull { it.code == Constants.CODE_SPACE && !it.isSpacer }
            }
            if (space == null) return null

            val left: Int
            val right: Int
            if (comma != null && period != null) {
                left = comma.drawX
                right = period.drawX + period.drawWidth
            } else {
                left = space.drawX
                right = space.drawX + space.drawWidth
            }
            if (right <= left) return null
            return SpaceBelowHitArea(left, right, bottom, space)
        }
    }
}
