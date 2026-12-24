@file:OptIn(com.yehsung.aingcheck.core.stores.tankduel.TankDuelPreviewOnly::class)

// 원본 없음 — 탱크 1:1 화면의 시스템 뒤로 가기(TankDuelRoute → TankDuelBackPlan · 12-18).
//
// 덮개(기권 확인 · 판돈 덮개)를 먼저 닫는다 · 3-2-1 · 판 중에는 '판을 나갈까요?'를 먼저 묻는다(손가락으로 밀다 저절로 나가지 않게 ·
// 서버에 닿지 않아도 나갈 수 있게) · 준비 · 결과 · 로비는 나간다(닫기는 기권이 아니다). 기준선: 같은 판이 판 중이 아니면 나간다.
package com.yehsung.aingcheck.android.screens.games.tankduel

import com.yehsung.aingcheck.core.stores.tankduel.TankDuelText
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelOutcome
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelMatch
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelStore
import com.yehsung.aingcheck.core.stores.tankduel.stagePreview
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.TankDuelUserRow
import com.yehsung.aingcheck.ui.games.tankduel.TankDuelFacts
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TankDuelBackPlanTest {
    @Test
    fun systemBackNeverLeavesALiveMatch() {
        val store = TankDuelStore(null, CoroutineScope(Dispatchers.Unconfined), clock = { SwiftDate(1_789_621_500.0) })
        val facts = TankDuelFacts(store)
        var backs = 0
        store.stagePreview(match = TankDuelMatch(id = "m", opponentID = "p"))
        assertTrue("기준선: 기권할 수 있는 판", store.canResign)
        TankDuelBackPlan.systemBack(facts, { backs += 1 }, live = true)
        assertEquals("판 중 뒤로 가기가 화면을 나갔다(자리 비움이 된다)", 0, backs)
        assertTrue("판 중 뒤로 가기는 '판을 나갈까요?'를 묻는다(인터넷이 끊겨 [기권]이 안 될 때도 나갈 길)", facts.askingLeave)
        assertFalse(facts.confirmingResign)
        TankDuelBackPlan.systemBack(facts, { backs += 1 }, live = true)
        assertFalse("뒤로 가기가 물음을 먼저 닫는다", facts.askingLeave)
        assertEquals(0, backs)
        // 기권 확인이 떠 있으면 그것부터 닫는다.
        facts.confirmingResign = true
        TankDuelBackPlan.systemBack(facts, { backs += 1 }, live = true)
        assertFalse(facts.confirmingResign || facts.askingLeave)
        assertEquals(0, backs)
        // 〔판 20〕 서버에 닿지 못한 [기권]은 까닭 한 줄을 남긴다 — 전에는 말없이 실패했다. 판은 그대로다.
        facts.resign()
        assertEquals(TankDuelText.checkConnection, facts.resignNotice)
        assertFalse(store.match!!.isFinished)
        // 〔판 20〕 내 최종 보고 뒤(결과 확인 중 · 기권 단추 없음)는 나간다 — 인터넷이 끊기면 누를 것이 하나도 없는 화면에 갇혔다.
        store.stagePreview(match = store.match!!.copy(meFinalSent = true))
        TankDuelBackPlan.systemBack(facts, { backs += 1 }, live = true)
        assertFalse(facts.confirmingResign)
        assertEquals("결과를 기다리는 화면에서 나갈 수 없다", 1, backs)
        backs = 0
        // 기준선: 준비 기다림(판 중 아님)은 나간다 — 판은 그대로(닫기는 기권이 아니다).
        TankDuelBackPlan.systemBack(facts, { backs += 1 }, live = false)
        assertEquals(1, backs)
        // 결과 카드도 나간다.
        store.stagePreview(match = store.match!!.copy(isFinished = true, outcome = TankDuelOutcome.win))
        TankDuelBackPlan.systemBack(facts, { backs += 1 })
        assertEquals(2, backs)
        // 로비의 판돈 덮개: 먼저 닫는다 · 그다음 나간다.
        store.stagePreview(match = null)
        facts.stakeTarget = TankDuelUserRow("u1", "받는사람", capable = true)
        TankDuelBackPlan.systemBack(facts, { backs += 1 })
        assertNull("뒤로 가기가 판돈 덮개를 먼저 닫는다", facts.stakeTarget)
        assertEquals(2, backs)
        TankDuelBackPlan.systemBack(facts, { backs += 1 })
        assertEquals(3, backs)
    }
}
