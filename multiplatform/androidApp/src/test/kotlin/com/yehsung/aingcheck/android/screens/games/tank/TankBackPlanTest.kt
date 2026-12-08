// 원본 없음 — 아잉 탱크 화면의 시스템 뒤로 가기(TankRoute → TankBackPlan) · 앱 내림 정지(sceneWillResignActive).
//
// 판이 돌면 머리 [‹ 게임] 과 같은 길이다: 그때까지 깬 판으로 결과를 확정하고(quittingKeepsTheScore) 나간다. 확정하지 않고 나가기만 하면
// 앱에 하나인 탱크 모델에 판이 남아 탭 막대 숨김(판 돎)이 엇갈리고, 다시 들어왔을 때 반쯤 흐른 판이 뜬다.
package com.yehsung.aingcheck.android.screens.games.tank

import com.yehsung.aingcheck.core.rules.minigame.tank.TankStartChoice
import com.yehsung.aingcheck.core.stores.tank.TankPlayModel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TankBackPlanTest {
    @Test
    fun systemBackInPlayFinishesTheRunAndLeaves() {
        val model = TankPlayModel(null, seed = { 20261207uL })
        model.start(TankStartChoice.Button.FROM_START)
        repeat(120) { model.frame(1.0 / 60.0) }
        assertTrue("기준선: 판이 돌았다", model.isActive)
        var backs = 0
        TankBackPlan.systemBack(model) { backs += 1 }
        assertFalse("뒤로 가기 뒤에도 판이 돈다", model.isActive)
        assertEquals(TankPlayModel.Phase.result, model.phase)
        assertEquals(1, backs)
        // 정지 중에도 같다.
        model.start(TankStartChoice.Button.FROM_START)
        model.sceneWillResignActive()
        assertEquals("앱 내림이 판을 정지하지 않았다", TankPlayModel.Phase.paused, model.phase)
        TankBackPlan.systemBack(model) { backs += 1 }
        assertFalse(model.isActive)
        assertEquals(2, backs)
        // 결과 카드(판 없음): 나가기만.
        TankBackPlan.systemBack(model) { backs += 1 }
        assertEquals(3, backs)
        assertEquals(TankPlayModel.Phase.result, model.phase)
    }
}
