// 원본: 없음 — 12-11 윷놀이 · 줄다리기 내림(대표 "이거 게임 빨리 내려 일단") · 총괄 #iamceo_Py7110vHpr0aQ4J4p4ueQQ.
// 내린 게임 목록 한 곳(GamesTakedown)과 그 목록을 읽는 글 두 곳(그룹 게임 잠그기 목록 · '이 게임을 막아 둔 그룹' 한 줄).
// 옛 동작(내리기 전)이면 목록에 윷 · 줄다리기 줄이 서고 미리보기 한 줄이 "아잉 윷놀이 · …"를 말해 빨강이 된다.
// 〔12-12〕 새 게임 셋(언덕 드라이브 · 박치기 축구 · 아잉 탱크 — 대표 #d_gyqkKyZxfxXW)도 같은 목록에 든다.
package com.yehsung.aingcheck.core.rules.groupgames

import com.yehsung.aingcheck.core.rules.minigame.tank.TankGroupBlock

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class GamesTakedownRulesTest {
    // 없으면: 셋 중 하나가 목록에서 빠져 칸 · 미션 · 잠그기 줄이 다시 서거나 · 1:1 판 이름(hill_duel) · 미션 이름(daily_…)으로 물을 때 못 찾거나 ·
    // 다른 게임까지 내려간다.
    @Test
    fun yutTugAndTheNewThreeAreTheGamesDown() {
        assertEquals(setOf(GameBlockKeys.yut, GameBlockKeys.tug, GameBlockKeys.hill, GameBlockKeys.bumpSoccer, TankGroupBlock.key), GamesTakedown.hidden)
        assertEquals("tank", TankGroupBlock.key, "탱크 키 = 칸 blockKey · 미션 daily_tank 와 같은 글자")
        for (name in listOf("yut", "tug", "daily_yut", "daily_tug")) assertTrue(GamesTakedown.hides(name), name)
        // 서버 daily_mission_defs 의 game 값(daily_hill · daily_bump_soccer · daily_tank) · 혼자 판 이름(hill · tank) · 1:1 판 · 방 이름(hill_duel).
        for (name in listOf("hill", "hill_duel", "daily_hill", "daily_hill_duel", "bump_soccer", "daily_bump_soccer", "tank", "daily_tank")) {
            assertTrue(GamesTakedown.hides(name), name)
        }
        for (name in listOf("tetris", "daily_tetris_duel", "crossy_duel", "chess", "timing_bar", "flappy", "crossy", "reversi", "alkkagi", "rummy", "mahjong", "gomoku")) {
            assertFalse(GamesTakedown.hides(name), name)
        }
    }

    @Test
    fun lockListAndPreJoinLineLeaveThemOut() {
        val keys = GamesTakedown.shownBlockKeys.map { it.first }
        val down = listOf(GameBlockKeys.yut, GameBlockKeys.tug, GameBlockKeys.hill, GameBlockKeys.bumpSoccer)
        assertTrue(keys.none { it in down }, "잠그기 목록에 내린 게임: $keys")
        assertEquals(GameBlockKeys.ordered.map { it.first }.filterNot { it in down }, keys, "나머지 차례는 §2 그대로")
        assertEquals(listOf("tetris", "crossy", "gomoku", "chess", "reversi", "alkkagi", "rummy", "mahjong"), keys, "함께 하는 판이 있는 여덟")
        // 세 기기 정본 목록(키 · 이름)은 그대로 — 다시 열 때 그 줄이 그대로 돌아온다(저장 값 정리도 정본 목록을 따른다 — 막아 둔 내린 게임 키가 남는다).
        assertEquals("아잉 윷놀이", GameBlockKeys.name(GameBlockKeys.yut))
        assertEquals("언덕 드라이브", GameBlockKeys.name(GameBlockKeys.hill))
        assertEquals("박치기 축구", GameBlockKeys.name(GameBlockKeys.bumpSoccer))
        assertEquals(listOf("gomoku", "hill", "bump_soccer"), GameBlockKeys.normalized(listOf("bump_soccer", "hill", "gomoku")), "저장할 때 내린 게임 키를 지우지 않는다")
        assertNull(GameBlockText.preJoinLine(listOf("yut", "tug")), "내린 게임만 막은 그룹은 줄이 없다")
        assertNull(GameBlockText.preJoinLine(listOf("hill", "bump_soccer")), "새 게임 셋만 막은 그룹도 줄이 없다")
        assertEquals("체스는 이 그룹 사람끼리 할 수 없어요", GameBlockText.preJoinLine(listOf("yut", "chess", "tug")), "〔GGL v2〕 내린 게임 이름은 빼고")
        assertEquals("오목은 이 그룹 사람끼리 할 수 없어요", GameBlockText.preJoinLine(listOf("hill", "gomoku", "bump_soccer")), "언덕 · 축구 이름은 빼고 조사는 남은 끝 이름을 본다")
        assertEquals(
            "테트리스·길건너 아잉이·오목 외 1개는 이 그룹 사람끼리 할 수 없어요",
            GameBlockText.preJoinLine(listOf("tetris", "crossy", "gomoku", "hill", "chess", "bump_soccer")),
            "'외 N개'는 내린 게임을 세지 않는다",
        )
        assertEquals("이 그룹 사람끼리는 모든 게임을 함께 할 수 없어요", GameBlockText.preJoinLine(listOf("all")))
    }
}
