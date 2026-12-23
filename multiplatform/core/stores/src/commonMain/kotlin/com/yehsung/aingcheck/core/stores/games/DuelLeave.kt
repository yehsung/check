// 〔판 16 · 12-18 3번 · 대표 #d_hUCVFoSoK4by〕 사람과 하는 1:1 테트리스 · 길건너 · 알까기 판이 흐르는 중에 뒤로 가기를 누르면 '나가면 져요'를 먼저 묻는다
// (오목 · 체스처럼). 글은 아이폰과 같다. 준비 단계(3-2-1 전)는 나가면 루비를 돌려받아 '져요'가 거짓이라 묻지 않는다 · 끝난 판도 묻지 않는다.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiMatch
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelPhase
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelPhase
import com.yehsung.aingcheck.core.wire.games.AlkkagiMatchPhase

object DuelLeaveText {
    const val title = "판을 나갈까요?"
    const val message = "지금 나가면 이 판은 져요."
    const val leave = "나가기"
    const val cancel = "취소"
}

object DuelLeaveRules {
    fun tetris(phase: TetrisDuelPhase): Boolean = phase == TetrisDuelPhase.countdown || phase == TetrisDuelPhase.playing

    fun crossy(phase: CrossyDuelPhase): Boolean = phase == CrossyDuelPhase.countdown || phase == CrossyDuelPhase.playing

    fun alkkagi(match: AlkkagiMatch?): Boolean =
        match != null && match.phase in setOf(AlkkagiMatchPhase.placing, AlkkagiMatchPhase.aiming, AlkkagiMatchPhase.rolling)
}
