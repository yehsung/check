// 원본 없음 — 12-24 손가락 한 판에서 찾음: 연장에 가지 않고 동 4국에서 끝난 동풍전에 "연장에서 … 넘은 사람이 나와 끝났어요"가 떴다.
package com.yehsung.aingcheck.core.stores.mahjong

import com.yehsung.aingcheck.core.rules.mahjong.MahjongFormat
import com.yehsung.aingcheck.core.rules.mahjong.MahjongHandOutcome
import com.yehsung.aingcheck.core.rules.mahjong.MahjongRules
import kotlin.test.Test
import kotlin.test.assertEquals

class MahjongMatchEndTextTest {
    /** 규칙이 주는 까닭 그대로 글을 고른다 — 연장에 가지 않고 끝난 판도, 연장에서 끝난 판도 사실인 글이어야 한다. */
    @Test
    fun theTargetReachedLineIsTrueWithAndWithoutAnExtension() {
        val line = "마지막 국을 마쳤고 30000점 이상인 사람이 있어 끝났어요"
        fun ended(format: MahjongFormat, round: Int, hand: Int, scores: List<Int>): String {
            val r = MahjongRules.advance(format, round, hand, 0, scores, MahjongHandOutcome.childWin)
            assertEquals(true, r.end, "준비: 끝나지 않는 판이다")
            return GamesMahjongText.matchEnd(r.reason)
        }
        assertEquals(line, ended(MahjongFormat.tonpuu, 0, 3, listOf(44_500, 28_000, 21_000, 6_500)), "연장에 가지 않은 동풍전")
        assertEquals(line, ended(MahjongFormat.hanchan, 1, 3, listOf(30_000, 28_000, 22_000, 20_000)), "꼭 30000점에서 끝난 반장전")
        assertEquals(line, ended(MahjongFormat.tonpuu, 1, 0, listOf(31_000, 27_000, 22_000, 20_000)), "연장에서 끝난 동풍전")
    }
}
