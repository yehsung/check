// 원본: 없음 — 12-11 윷놀이 · 줄다리기 내림(대표 "이거 게임 빨리 내려 일단") · 총괄 #iamceo_Py7110vHpr0aQ4J4p4ueQQ.
// 내린 게임 목록 한 곳(GamesTakedown)과 그 목록을 읽는 글 두 곳(그룹 게임 잠그기 목록 · '이 게임을 막아 둔 그룹' 한 줄).
// 옛 동작(내리기 전)이면 목록에 윷 · 줄다리기 줄이 서고 미리보기 한 줄이 "아잉 윷놀이 · …"를 말해 빨강이 된다.
package com.yehsung.aingcheck.core.rules.groupgames

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class GamesTakedownRulesTest {
    @Test
    fun yutAndTugAreTheOnlyGamesDown() {
        assertEquals(setOf(GameBlockKeys.yut, GameBlockKeys.tug), GamesTakedown.hidden)
        for (name in listOf("yut", "tug", "daily_yut", "daily_tug")) assertTrue(GamesTakedown.hides(name), name)
        for (name in listOf("tetris", "daily_tetris_duel", "crossy_duel", "chess", "tank", "bump_soccer")) assertFalse(GamesTakedown.hides(name), name)
    }

    @Test
    fun lockListAndPreJoinLineLeaveThemOut() {
        val keys = GamesTakedown.shownBlockKeys.map { it.first }
        assertFalse(GameBlockKeys.yut in keys || GameBlockKeys.tug in keys, "잠그기 목록에 내린 게임: $keys")
        assertEquals(GameBlockKeys.ordered.map { it.first }.filterNot { it == GameBlockKeys.yut || it == GameBlockKeys.tug }, keys, "나머지 차례는 §2 그대로")
        // 세 기기 정본 목록(키 · 이름)은 그대로 — 다시 열 때 그 줄이 그대로 돌아온다.
        assertEquals("아잉 윷놀이", GameBlockKeys.name(GameBlockKeys.yut))
        assertNull(GameBlockText.preJoinLine(listOf("yut", "tug")), "내린 게임만 막은 그룹은 줄이 없다")
        assertEquals("체스는 이 그룹 사람끼리 할 수 없어요", GameBlockText.preJoinLine(listOf("yut", "chess", "tug")), "〔GGL v2〕 내린 게임 이름은 빼고")
        assertEquals("이 그룹 사람끼리는 모든 게임을 함께 할 수 없어요", GameBlockText.preJoinLine(listOf("all")))
    }
}
