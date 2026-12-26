package com.yehsung.aingcheck.core.rules.groupgames

import com.yehsung.aingcheck.core.foundation.ship.likeTheShippedApp
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class GameBlockRowsTest {
    private fun keys(saved: List<String>) = GameBlockRows.rows(saved).map { it.first }

    // 없으면: 이 앱에 없는 게임을 새로 막는 줄이 서거나 · 이미 막아 둔 그룹이 이 폰에서 풀 수 없다.
    @Test
    fun aGameThisAppLacksHasARowOnlyWhileItIsBlocked() {
        val usual = GamesTakedown.shownBlockKeys.map { it.first }
        val check = {
            assertEquals(usual, keys(emptyList()))
            assertEquals(usual, keys(listOf("all")), "'모두 막기'는 게임마다 막은 것이 아니다")
            assertEquals(usual, keys(listOf("chess", "tetris")), "다른 게임을 막아도 줄은 그대로다")
            assertEquals(GameBlockKeys.ordered.map { it.first }.filter { it in usual || it == "bump_soccer" }, keys(listOf("bump_soccer")), "차례가 바뀌었다")
            assertEquals("박치기 축구", GameBlockRows.rows(listOf("bump_soccer")).single { it.first == "bump_soccer" }.second)
            assertTrue(GameBlockRows.rows(listOf("bump_soccer")).none { it.second.isEmpty() })
            assertNull(GameBlockText.preJoinLine(listOf("bump_soccer")), "가입 전 한 줄은 이 앱에 없는 게임을 말하지 않는다")
        }
        check()
        likeTheShippedApp { check() }
        assertNull(GameBlockRows.name("timing_bar"))
        assertNull(GameBlockRows.name("bowling"), "모르는 키 = 무시")
    }
}
