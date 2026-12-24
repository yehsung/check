@file:OptIn(com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPreviewOnly::class)

// 원본 없음 — 박치기 축구 화면의 시스템 뒤로 가기(BumpSoccerRoute → BumpSoccerBackPlan).
//
// 판이 있으면 머리 [‹ 게임] 과 같은 길이다: 연습을 접고(다음에 들어오면 로비) 나간다. 접지 않고 나가기만 하면 앱에 하나인 연습 모델에 판이 남아
// 다시 들어왔을 때 로비 대신 반쯤 끝난 판이 뜨고, 셸 탭 막대 숨김(판 있음)도 엇갈린다.
package com.yehsung.aingcheck.android.screens.games.bumpsoccer

import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelText
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerPracticeLevel
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerOutcome
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelMatch
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelStore
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPracticeModel
import com.yehsung.aingcheck.core.stores.bumpsoccer.stagePreview
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelUserRow
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerDuelFacts
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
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

    /**
     * 1:1(12-08): 덮개(기권 확인 · 판돈 덮개)를 먼저 닫는다 · 3-2-1 · 판 중에는 '판을 나갈까요?'를 먼저 묻는다 ·
     * 준비 · 결과는 나간다(닫기는 기권이 아니다). 기준선: 같은 판이 판 중이 아니면 나간다.
     */
    @Test
    fun systemBackInDuelNeverLeavesALiveMatch() {
        val model = BumpSoccerPracticeModel(null) { 11u }
        val store = BumpSoccerDuelStore(null, CoroutineScope(Dispatchers.Unconfined), clock = { SwiftDate(1_789_621_500.0) })
        val duel = BumpSoccerDuelFacts(store)
        var backs = 0
        store.stagePreview(match = BumpSoccerDuelMatch(id = "m", opponentID = "p"))
        assertTrue("기준선: 기권할 수 있는 판", store.canResign)
        BumpSoccerBackPlan.systemBack(model, duel, { backs += 1 }, live = true)
        assertEquals("판 중 뒤로 가기가 화면을 나갔다(자리 비움이 된다)", 0, backs)
        assertTrue("판 중 뒤로 가기는 '판을 나갈까요?'를 묻는다(인터넷이 끊겨 [기권]이 안 될 때도 나갈 길)", duel.askingLeave)
        assertFalse(duel.confirmingResign)
        BumpSoccerBackPlan.systemBack(model, duel, { backs += 1 }, live = true)
        assertFalse("뒤로 가기가 물음을 먼저 닫는다", duel.askingLeave)
        assertEquals(0, backs)
        // 기권 확인이 떠 있으면 그것부터 닫는다.
        duel.confirmingResign = true
        BumpSoccerBackPlan.systemBack(model, duel, { backs += 1 }, live = true)
        assertFalse(duel.confirmingResign || duel.askingLeave)
        assertEquals(0, backs)
        // 〔판 20〕 서버에 닿지 못한 [기권]은 까닭 한 줄을 남긴다 — 전에는 말없이 실패했다. 판은 그대로다.
        duel.resign()
        assertEquals(BumpSoccerDuelText.checkConnection, duel.resignNotice)
        assertFalse(store.match!!.isFinished)
        // 〔판 20〕 내 최종 보고 뒤(결과 확인 중 · 기권 단추 없음)는 나간다.
        store.stagePreview(match = store.match!!.copy(meFinalSent = true))
        BumpSoccerBackPlan.systemBack(model, duel, { backs += 1 }, live = true)
        assertFalse(duel.askingLeave)
        assertEquals("결과를 기다리는 화면에서 나갈 수 없다", 1, backs)
        backs = 0
        // 기준선: 준비 기다림(판 중 아님)은 나간다 — 판은 그대로(닫기는 기권이 아니다).
        BumpSoccerBackPlan.systemBack(model, duel, { backs += 1 }, live = false)
        assertEquals(1, backs)
        // 결과 카드도 나간다.
        store.stagePreview(match = store.match!!.copy(isFinished = true, outcome = BumpSoccerOutcome.win))
        BumpSoccerBackPlan.systemBack(model, duel, { backs += 1 })
        assertEquals(2, backs)
        // 로비의 판돈 덮개: 먼저 닫는다.
        store.stagePreview(match = null)
        duel.stakeTarget = BumpSoccerDuelUserRow("u1")
        BumpSoccerBackPlan.systemBack(model, duel, { backs += 1 })
        assertEquals(null, duel.stakeTarget)
        assertEquals(2, backs)
    }
}
