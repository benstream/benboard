package org.futo.inputmethod.keyboard

import org.futo.inputmethod.latin.common.Constants
import org.futo.inputmethod.v2keyboard.KeyVisualStyle
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class SpaceBelowHitAreaTest {
    private fun key(
        code: Int,
        x: Int,
        y: Int,
        width: Int,
        height: Int = 148,
        row: Int,
        column: Int = 0,
        horizontalGap: Int = 20,
        isSpacer: Boolean = false,
    ) = Key(
        code = code,
        label = "",
        labelFlags = 0,
        width = width,
        height = height,
        horizontalGap = horizontalGap,
        verticalGap = 21,
        x = x,
        y = y,
        visualStyle = KeyVisualStyle.Normal,
        actionFlags = 0,
        isFastLongPress = false,
        row = row,
        column = column,
        isSpacer = isSpacer,
    )

    private fun swiftKeyBottomRow(
        y: Int = 200,
        includeComma: Boolean = true,
        includePeriod: Boolean = true,
    ): List<Key> {
        val keys = mutableListOf(
            key(Constants.CODE_SHIFT, x = 0, y = 0, width = 124, row = 0),
            key(Constants.CODE_SWITCH_ALPHA_SYMBOL, x = 0, y = y, width = 124, row = 1, column = 0),
            key(Constants.CODE_ACTION_0, x = 144, y = y, width = 124, row = 1, column = 1),
        )
        if (includeComma) {
            keys += key(Constants.CODE_COMMA, x = 288, y = y, width = 124, row = 1, column = 2)
        }
        keys += key(Constants.CODE_SPACE, x = 432, y = y, width = 628, row = 1, column = 3)
        if (includePeriod) {
            keys += key(Constants.CODE_PERIOD, x = 1080, y = y, width = 124, row = 1, column = 4)
        }
        keys += key(Constants.CODE_ENTER, x = 1224, y = y, width = 196, row = 1, column = 5)
        return keys
    }

    @Test
    fun bottomRowSpanRunsFromCommaLeftEdgeToPeriodRightEdge() {
        val keys = swiftKeyBottomRow()
        val area = SpaceBelowHitArea.compute(keys)!!
        val comma = keys.first { it.code == Constants.CODE_COMMA }
        val period = keys.first { it.code == Constants.CODE_PERIOD }
        val space = keys.first { it.code == Constants.CODE_SPACE }

        assertEquals(comma.drawX, area.left)
        assertEquals(period.drawX + period.drawWidth, area.right)
        assertEquals(200 + 148, area.top)
        assertSame(space, area.spaceKey)
    }

    @Test
    fun containsOnlyPointsBelowBottomRowBetweenCommaAndPeriod() {
        val area = SpaceBelowHitArea.compute(swiftKeyBottomRow())!!

        assertTrue(area.contains(area.left, area.top))
        assertTrue(area.contains(area.right, area.top))
        assertTrue(area.contains(756, area.top + 10))
        assertTrue(area.contains(756, area.top + 500))

        assertFalse(area.contains(area.left - 1, area.top + 10))
        assertFalse(area.contains(area.right + 1, area.top + 10))
        assertFalse(area.contains(756, area.top - 1))
    }

    @Test
    fun fallsBackToSpaceKeyEdgesWhenCommaOrPeriodIsMissing() {
        val keys = swiftKeyBottomRow(includeComma = false, includePeriod = false)
        val space = keys.first { it.code == Constants.CODE_SPACE }
        val area = SpaceBelowHitArea.compute(keys)!!

        assertEquals(space.drawX, area.left)
        assertEquals(space.drawX + space.drawWidth, area.right)
        assertSame(space, area.spaceKey)
        assertTrue(area.contains(space.drawX, 348))
        assertTrue(area.contains(space.drawX + space.drawWidth, 348))
        assertFalse(area.contains(space.drawX - 1, 348))
        assertFalse(area.contains(space.drawX + space.drawWidth + 1, 348))
    }

    @Test
    fun fallsBackToSpaceKeyEdgesWhenOnlyCommaIsPresent() {
        val keys = swiftKeyBottomRow(includePeriod = false)
        val space = keys.first { it.code == Constants.CODE_SPACE }
        val area = SpaceBelowHitArea.compute(keys)!!

        assertEquals(space.drawX, area.left)
        assertEquals(space.drawX + space.drawWidth, area.right)
    }

    @Test
    fun returnsNullWithoutSpaceKey() {
        val keys = swiftKeyBottomRow().filter { it.code != Constants.CODE_SPACE }
        assertNull(SpaceBelowHitArea.compute(keys))
    }

    @Test
    fun returnsNullForNumberLayoutWithoutSpaceKeyInBottomRow() {
        val keys = listOf(
            key(Constants.CODE_SPACE, x = 432, y = 0, width = 628, row = 0, column = 0),
            key(Constants.CODE_COMMA, x = 0, y = 200, width = 124, row = 1, column = 0),
            key('0'.code, x = 144, y = 200, width = 124, row = 1, column = 1),
            key(Constants.CODE_PERIOD, x = 288, y = 200, width = 124, row = 1, column = 2),
        )
        assertNull(SpaceBelowHitArea.compute(keys))
    }

    @Test
    fun returnsNullForArrowRowWithoutSpaceKeyInBottomRow() {
        val keys = listOf(
            key(Constants.CODE_SPACE, x = 432, y = 0, width = 628, row = 0, column = 0),
            key(Constants.CODE_ACTION_0, x = 0, y = 200, width = 124, row = 1, column = 0),
            key(Constants.CODE_ACTION_0 + 1, x = 144, y = 200, width = 124, row = 1, column = 1),
            key(Constants.CODE_ACTION_0 + 2, x = 288, y = 200, width = 124, row = 1, column = 2),
            key(Constants.CODE_ACTION_0 + 3, x = 432, y = 200, width = 124, row = 1, column = 3),
        )
        assertNull(SpaceBelowHitArea.compute(keys))
    }

    @Test
    fun returnsNullForEmptyKeys() {
        assertNull(SpaceBelowHitArea.compute(emptyList()))
        assertNull(SpaceBelowHitArea.compute(null))
    }

    @Test
    fun ignoresSpacerKeysBelowBottomRow() {
        val keys = swiftKeyBottomRow() + key(
            Constants.CODE_UNSPECIFIED,
            x = 0,
            y = 400,
            width = 100,
            row = 2,
            isSpacer = true,
        )
        val area = SpaceBelowHitArea.compute(keys)!!

        assertEquals(348, area.top)
    }
}
