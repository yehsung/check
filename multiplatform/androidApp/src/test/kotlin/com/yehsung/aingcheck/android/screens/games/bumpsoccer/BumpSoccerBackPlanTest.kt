// 원본 없음 — 박치기 축구 화면의 시스템 뒤로 가기(BumpSoccerRoute → BumpSoccerBackPlan).
//
// 판이 있으면 머리 [‹ 게임] 과 같은 길이다: 연습을 접고(다음에 들어오면 로비) 나간다. 접지 않고 나가기만 하면 앱에 하나인 연습 모델에 판이 남아
// 다시 들어왔을 때 로비 대신 반쯤 끝난 판이 뜨고, 셸 탭 막대 숨김(판 있음)도 엇갈린다.
package com.yehsung.aingcheck.android.screens.games.bumpsoccer

import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerPracticeLevel
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPracticeModel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BumpSoccerBackPlanTest {
    @Test
    fun systemBackInPlayQuitsPracticeAndLeaves() {
        val model = BumpSoccerPracticeModel(null) { 11u }
        assertTrue(model.start(BumpSoccerPracticeLevel.normal))
        repeat(60) { model.advance(16_666_667) }
        assertTrue("기준선: 판이 섰다", model.isActive)
        var backs = 0
        BumpSoccerBackPlan.systemBack(model) { backs += 1 }
        assertFalse("뒤로 가기 뒤에도 연습 판이 남았다(다시 들어오면 로비가 아니다)", model.isActive)
        assertEquals(1, backs)

        // 정지 · 결과에서도 같다.
        model.start()
        model.pause()
        BumpSoccerBackPlan.systemBack(model) { backs += 1 }
        assertFalse(model.isActive)
        assertEquals(2, backs)

        // 로비(판 없음): 나가기만.
        BumpSoccerBackPlan.systemBack(model) { backs += 1 }
        assertEquals(3, backs)
    }
}
