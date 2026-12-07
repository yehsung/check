// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §2 · §3-3 · 인계 §1 '가입 전'
// 〔판 14 · 그룹 게임 잠그기〕 키 · 까닭 글 · 가입 전 한 줄 — 세 기기 같은 글자(안드로이드에서 정한 값).
package com.yehsung.aingcheck.core.rules.groupgames

import com.yehsung.aingcheck.core.wire.models.GroupBlockedGame
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

class GameBlocksRulesTest {
    // 없으면: 서버 차례와 다른 차례로 체크 줄을 그리거나 · 키 글자가 어긋나 서버가 invalid 를 준다.
    @Test
    fun keysAreTheContractListInOrder() {
        assertEquals(
            listOf("timing_bar", "flappy", "tetris", "crossy", "gomoku", "chess", "reversi", "alkkagi", "rummy", "mahjong", "yut", "tug", "hill", "bump_soccer", "tank"),
            GameBlockKeys.ordered.map { it.first },
        )
        assertEquals("아잉 큐브", GameBlockKeys.name("rummy"))
        assertNull(GameBlockKeys.name("bowling"), "모르는 키 = 무시")
        assertEquals("tetris", GameBlockKeys.keyOf("daily_tetris_duel"))
        assertEquals("crossy", GameBlockKeys.keyOf("crossy_duel"))
        assertEquals("timing_bar", GameBlockKeys.keyOf("daily_timing_bar"))
        assertEquals(listOf("tetris", "gomoku"), GameBlockKeys.normalized(listOf("gomoku", "bowling", "tetris", "gomoku")))
        assertEquals(listOf("all"), GameBlockKeys.normalized(listOf("chess", "all")))
        assertEquals(emptyList(), GameBlockKeys.normalized(null))
    }

    // 없으면: '그룹 그룹' 겹침 · 이름을 가린 그룹의 null 이 글자로 새거나 · 둘 이상일 때 '외 N' 이 빠진다.
    @Test
    fun reasonLine() {
        assertEquals("막기 시험 하나 그룹이 막아 둔 게임이에요", GameBlockText.reason(listOf("막기 시험 하나")))
        assertEquals("둘째 그룹이 막아 둔 게임이에요", GameBlockText.reason(listOf("둘째 그룹")))
        assertEquals("둘째 그룹 외 1곳이 막아 둔 게임이에요", GameBlockText.reason(listOf("둘째 그룹", null)))
        assertEquals("우리 그룹 외 2곳이 막아 둔 게임이에요", GameBlockText.reason(listOf(null, " 우리 ", "셋")))
        assertEquals("내 그룹이 막아 둔 게임이에요", GameBlockText.reason(listOf(null)))
        assertEquals("내 그룹 2곳이 막아 둔 게임이에요", GameBlockText.reason(listOf(null, null)))
        assertEquals("내 그룹이 막아 둔 게임이에요", GameBlockText.reason(emptyList(), 0))
        assertEquals("하나 그룹 외 1곳이 막아 둔 게임이에요", GameBlockText.reason(listOf("하나"), groupCount = 2), "이름 칸이 짧으면 team_ids 수")
    }

    // 없으면: 가입 전 줄이 모르는 키 · 빈 목록에도 서거나 · '모두 막기'를 게임 열다섯 개 이름으로 늘어놓는다.
    @Test
    fun preJoinLine() {
        assertEquals("오목·체스 게임을 막아 둔 그룹이에요", GameBlockText.preJoinLine(listOf("chess", "gomoku")))
        assertEquals("테트리스·오목·체스 외 1개 게임을 막아 둔 그룹이에요", GameBlockText.preJoinLine(listOf("tank", "chess", "gomoku", "tetris")))
        assertEquals("모든 게임을 막아 둔 그룹이에요", GameBlockText.preJoinLine(listOf("all")))
        assertNull(GameBlockText.preJoinLine(emptyList()))
        assertNull(GameBlockText.preJoinLine(listOf("bowling")))
        assertNull(GameBlockText.preJoinLine(null))
    }

    // 없으면: 스위치가 꺼진 날에도 저장된 막힘으로 잠그거나 · 1:1 · 미션 이름으로 물을 때 못 찾는다.
    @Test
    fun blocksFollowTheSwitchAndFoldNames() {
        val rows = listOf(
            GroupBlockedGame("tetris", listOf("t1"), listOf("막기 시험 하나")),
            GroupBlockedGame("chess", listOf("t1", "t2"), listOf("둘째 그룹", null)),
        )
        assertSame(GameBlocks.none, GameBlocks.of(false, rows), "꺼짐 = 막힘 없음")
        assertSame(GameBlocks.none, GameBlocks.of(true, emptyList()))
        val on = GameBlocks.of(true, rows)
        assertTrue(on.any)
        assertTrue(on.isBlocked("tetris"))
        assertTrue(on.isBlocked("daily_tetris_duel"), "미션 키도 같은 게임")
        assertFalse(on.isBlocked("gomoku"))
        assertEquals("막기 시험 하나 그룹이 막아 둔 게임이에요", on.reason("tetris"))
        assertEquals("둘째 그룹 외 1곳이 막아 둔 게임이에요", on.reason("chess"))
        assertNull(on.reason("gomoku"))
    }
}
