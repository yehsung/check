// 원본 없음 — 12-08 세 기기 글 ①(게임 추가 결정): 판 도중 다시 켜진 앱이 `lost_state` 기권 답을 기다리는 동안 · `final_sent` 로 결과를 폴링하는 동안
// 가운데 카드는 '곧 시작해요'가 아니라 코어 문구 파일의 '결과를 기다리는 중' 줄([BumpSoccerDuelText.resultChecking] '결과 확인 중…')이고,
// 점수판 · 시계는 '—'([BumpSoccerDuelStore.scoreUnknown] — 맥 4fc44ba5 · 아이폰 c8f9640c 와 같게 넓힘)다. 새 글은 없다.
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.stores.lockstep.MemoryLockstepHub
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelWire
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class BumpSoccerRestartWaitTextTest {
    private class P(val rig: BsdRig, val net: BsdDelivery, val a: BumpSoccerDuelStore, val b: BumpSoccerDuelStore)

    private fun TestScope.pair(): P {
        val clock = BsdClock()
        val rig = BsdRig(this, clock, BsdServer(clock), MemoryLockstepHub())
        return P(rig, BsdDelivery(rig.hub, 1), rig.store(BSD_A), rig.store(BSD_B))
    }

    private fun TestScope.playUntil(p: P, seconds: Double) {
        bsdRun(p.rig.clock, p.net, listOf(p.a, p.b), steps = 30 * 30, until = { (p.a.matchSeconds(p.rig.clock.up) ?: -9.0) >= seconds })
    }

    /** 기권 답이 오기 전 몇 초: 카드 '결과 확인 중…' · 아랫줄 '판이 끝났어요 · 결과가 곧 나와요' · 점수 '—'. 답이 오면 결과 카드. */
    @Test
    fun lostStateResignWaitShowsResultCheckingNotGetReady() = runTest {
        val p = pair()
        bsdAcceptedPair(p.a, p.b)
        playUntil(p, 6.0)
        assertTrue(p.a.canResign, "기준선: 도는 판(같은 앱)은 [기권]이 켜진다")
        // 기권이 서버에 아직 안 닿았다(전송 실패) — 다시 켠 앱이 기권 답을 기다리는 창을 연다.
        p.rig.offline += BSD_A to BumpSoccerDuelWire.RPC.resign
        val lost = p.rig.store(BSD_A)
        lost.isWindowVisible = true
        lost.loadLobby(users = true)
        runCurrent()
        val m = lost.match!!
        assertTrue(!m.isFinished && !m.meFinalSent && m.startAtServerMs != null, "기준선: 시작된 · 끝 보고 없는 판")
        assertNull(lost.session, "판 상태를 잃은 앱은 세션을 세우지 않는다")
        assertTrue(lost.lostStateResigned.contains(m.id), "lost_state 기권을 내지 않았다")
        assertEquals(0, p.rig.server.calls(BSD_A, BumpSoccerDuelWire.RPC.resign).size, "기준선: 기권은 아직 서버에 안 닿았다")
        assertEquals(BumpSoccerDuelScreen.waiting, lost.screen)
        assertTrue(lost.awaitingResult, "기권 답을 기다리는 판이 결과 기다림으로 안 잡혔다")
        assertTrue(lost.scoreUnknown, "기권 답을 기다리는 동안 점수판이 '0:0 · 1:00' 이다 — '—' 여야 한다")
        assertEquals(BumpSoccerDuelText.resultChecking, BumpSoccerDuelText.waitingLine(m, lost.awaitingResult))
        assertEquals(BumpSoccerDuelText.resultSoon, BumpSoccerDuelText.waitingSubline(m, lost.awaitingResult))
        // 12-08 세 기기 같은 규칙: '판이 끝났어요 · 결과가 곧 나와요'인데 [기권]이 켜져 있으면 글과 어긋난다 — 답을 기다리는 동안은 끈다.
        assertFalse(lost.canResign, "lost_state 기권 답을 기다리는 동안 [기권]이 켜져 있다")
        // 답이 오면 끝난 판(기권 · lost_state) — 기다림은 풀린다.
        p.rig.offline.clear()
        lost.resign("lost_state")
        runCurrent()
        assertTrue(lost.match?.isFinished == true)
        assertEquals("lost_state", lost.match?.endNote)
        assertFalse(lost.awaitingResult)
    }

    /** 같은 판 · 시작 전(시작 시각 없음 · 준비만): '곧 시작해요'도 결과 기다림도 아니다 — 기준선이 다른 입력. 시작 시각이 오면 '곧 시작해요'. */
    @Test
    fun beforeStartIsNotAwaitingResult() {
        val m = BumpSoccerDuelMatch(id = "m1", opponentID = "p1", opponentName = "비", meReady = true)
        assertEquals(BumpSoccerDuelText.waitingReady, BumpSoccerDuelText.waitingLine(m, awaitingResult = false))
        val started = m.copy(startAtServerMs = 1_000.0)
        assertEquals(BumpSoccerDuelText.getReady, BumpSoccerDuelText.waitingLine(started, awaitingResult = false))
        assertEquals(BumpSoccerDuelText.matchStarted("비"), BumpSoccerDuelText.waitingSubline(started, awaitingResult = false))
        assertEquals(BumpSoccerDuelText.resultChecking, BumpSoccerDuelText.waitingLine(started, awaitingResult = true))
        // 다른 기기 판은 그 글이 먼저다.
        assertEquals(BumpSoccerDuelText.otherDevice, BumpSoccerDuelText.waitingLine(started.copy(otherDevice = true), awaitingResult = true))
    }
}
