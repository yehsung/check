// 〔판 16 · 12-18 3번〕 1:1 테트리스 · 길건너 · 알까기 — 판이 흐를 때만 '나가면 져요'를 묻는다(준비 단계 · 끝난 판 · 로비는 묻지 않는다).
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelPhase
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelPhase
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse

class DuelLeaveRulesTest {
    @Test
    fun asksOnlyWhileTheMatchRuns() {
        assertEquals(listOf(TetrisDuelPhase.countdown, TetrisDuelPhase.playing), TetrisDuelPhase.entries.filter(DuelLeaveRules::tetris))
        assertEquals(listOf(CrossyDuelPhase.countdown, CrossyDuelPhase.playing), CrossyDuelPhase.entries.filter(DuelLeaveRules::crossy))
        assertFalse(DuelLeaveRules.alkkagi(null), "로비 · 연습(판 없음)")
        assertEquals(listOf("판을 나갈까요?", "지금 나가면 이 판은 져요.", "나가기", "취소"),
            listOf(DuelLeaveText.title, DuelLeaveText.message, DuelLeaveText.leave, DuelLeaveText.cancel), "아이폰과 같은 글")
    }
}
