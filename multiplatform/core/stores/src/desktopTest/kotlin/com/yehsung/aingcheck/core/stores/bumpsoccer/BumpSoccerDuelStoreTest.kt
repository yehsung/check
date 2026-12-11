// 원본: Tests/checkTests/V04xxBumpSoccerDuelStoreTests.swift(주요 장면) @ 4cec2889(ios-soccer-1206) + 맥 5dbb33d8(참을성 · scoreUnknown) — Android
//
// 박치기 축구 1:1 스토어 — 문 · 멎은 보고 3초 · 판 채널 켬/끔 · 다른 기기 판 · 다시 켠 앱(lost_state / 끝 보고 뒤엔 결과 기다림) ·
// 그룹 게임 막기 글 · 결과 단추 1초 · reset · 핑(참을성은 상대 핑을 본 뒤부터). 서버는 계약을 계산하는 가짜 서버(BsdServer).
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.stores.lockstep.LockstepPinger
import com.yehsung.aingcheck.core.stores.lockstep.MemoryLockstepHub
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class BumpSoccerDuelStoreTest {
    private class P(val rig: BsdRig, val net: BsdDelivery, val a: BumpSoccerDuelStore, val b: BumpSoccerDuelStore) {
        val server get() = rig.server
        val clock get() = rig.clock
    }

    private fun TestScope.pair(lag: Int = 1): P {
        val clock = BsdClock()
        val rig = BsdRig(this, clock, BsdServer(clock), MemoryLockstepHub())
        return P(rig, BsdDelivery(rig.hub, lag), rig.store(BSD_A), rig.store(BSD_B))
    }

    private fun TestScope.playUntil(p: P, seconds: Double) {
        bsdRun(p.clock, p.net, listOf(p.a, p.b), steps = 30 * 30, until = { (p.a.matchSeconds(p.clock.up) ?: -9.0) >= seconds })
    }

    @Test
    fun doorClosedHidesInvitesThenOpens() = runTest {
        val p = pair()
        p.b.appBuild = { 0 }
        p.a.refreshDoor(force = true)
        p.b.refreshDoor(force = true)
        p.a.loadLobby(users = true)
        p.a.challenge(BSD_B)
        var arrived = 0
        p.b.onInviteArrived = { arrived += 1 }
        p.b.loadLobby(users = true)
        assertFalse(p.b.doorOpen)
        assertEquals(1, p.b.lobby?.me?.incoming?.size)
        assertTrue(p.b.visibleInvites.isEmpty() && !p.b.hasIncomingInvite, "문이 닫혔는데 받은 신청 표면이 섰다")
        assertEquals(0, arrived)
        p.b.appBuild = { 1 }
        p.b.refreshDoor(force = true)
        assertTrue(p.b.doorOpen)
        assertEquals(1, p.b.visibleInvites.size)
        p.b.hiddenPeerIDs = setOf(BSD_A)
        assertTrue(p.b.visibleInvites.isEmpty(), "차단한 사람의 신청은 걷는다")
        assertEquals(BumpSoccerDuelWireRulesCheck.door, p.server.calls(BSD_B, rpc = "bump_soccer_android_min_build").size)
    }

    private object BumpSoccerDuelWireRulesCheck {
        const val door = 2
    }

    @Test
    fun stalledHeartbeatIsAbandonedAfterThreeSeconds() = runTest {
        val p = pair()
        bsdAcceptedPair(p.a, p.b)
        playUntil(p, 1.0)
        p.rig.stallFor[BSD_A] = 10.0
        bsdRun(p.clock, p.net, listOf(p.a, p.b), steps = 30 * 5, until = { p.a.reportInFlight })
        assertTrue(p.a.reportInFlight)
        val sent = assertNotNull(p.a.reportSentUptime)
        val ticket = p.a.reportTicket
        p.a.abandonStalledReportIfNeeded(sent + 2.9)
        assertTrue(p.a.reportInFlight, "2.9초엔 안 놓는다")
        p.a.abandonStalledReportIfNeeded(sent + 3.0)
        assertFalse(p.a.reportInFlight, "3초면 놓는다")
        assertNotEquals(ticket, p.a.reportTicket)
        advanceTimeBy(3_000)
        p.a.sendReport(com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelReportKind.beat)
        runCurrent()
        assertTrue(p.a.reportInFlight)
        advanceTimeBy(7_100)
        runCurrent()
        assertTrue(p.a.reportInFlight, "늦게 온 옛 답이 새 보고 표를 지웠다")
        advanceTimeBy(3_000)
        runCurrent()
        assertFalse(p.a.reportInFlight)
        assertFalse(p.a.connectionTrouble)
    }

    @Test
    fun framesNullClosesChannelAndReturnReopens() = runTest {
        val p = pair()
        bsdAcceptedPair(p.a, p.b)
        val ch = p.rig.channels[BSD_A]!!.last()
        assertTrue(ch.isJoined && p.a.frameTopicOpen == "ls:bump_soccer:$BSD_MATCH")
        p.server.framesOff = true
        p.a.refreshState()
        runCurrent()
        assertNull(p.a.frameTopicOpen)
        assertFalse(ch.isJoined || p.a.framesJoined)
        p.server.framesOff = false
        p.a.refreshState()
        runCurrent()
        assertNotNull(p.a.frameTopicOpen)
        assertTrue(ch.isJoined && p.a.framesJoined)
    }

    @Test
    fun otherDeviceWritesNothingAndWatchesOnlyWhenVisible() = runTest {
        val p = pair()
        p.server.otherDeviceFor = setOf(BSD_A)
        bsdAcceptedPair(p.a, p.b)
        val m = assertNotNull(p.a.match)
        assertTrue(m.otherDevice && m.frameTopic == null && p.a.frameTopicOpen == null && p.a.pinger == null)
        assertEquals(BumpSoccerDuelScreen.waiting, p.a.screen)
        assertEquals(BumpSoccerDuelText.otherDevice, BumpSoccerDuelText.waitingLine(m))
        assertFalse(p.a.canResign || p.a.holdsActivity)
        val before = p.server.calls(BSD_A, "bump_soccer_state").size
        bsdRun(p.clock, p.net, listOf(p.a), steps = 30 * 10, bots = false)
        val visible = p.server.calls(BSD_A, "bump_soccer_state").size - before
        assertTrue(visible in 4..6, "화면이 보이면 2초마다 state — $visible")
        p.a.windowDidHide()
        val hidden0 = p.server.calls(BSD_A, "bump_soccer_state").size
        bsdRun(p.clock, p.net, listOf(p.a), steps = 30 * 10, bots = false)
        assertEquals(hidden0, p.server.calls(BSD_A, "bump_soccer_state").size, "안 보이면 조회하지 않는다")
        assertEquals(0, p.server.calls(BSD_A, "bump_soccer_report").size, "다른 기기 판은 쓰기 0")
    }

    @Test
    fun restartedAppResignsLostStateButWaitsAfterFinal() = runTest {
        // 5초 안 — 다시 켠 앱이 세션을 세운다(기권 없음).
        val q = pair()
        bsdAcceptedPair(q.a, q.b)
        playUntil(q, 2.0)
        val early = q.rig.store(BSD_A)
        early.isWindowVisible = true
        early.loadLobby(users = true)
        runCurrent()
        assertNotNull(early.session, "시작 5초 안에 다시 켠 앱은 판을 이어 세운다")
        assertEquals(0, q.server.calls(BSD_A, "bump_soccer_resign").size)

        val p = pair()
        bsdAcceptedPair(p.a, p.b)
        playUntil(p, 6.0)
        // 끝 보고가 서버에 있음 → 기권하지 않고 결과만 기다린다(상태 조회).
        p.server.match!!.players[BSD_A]!!.final = JsonObject(mapOf("fp" to JsonPrimitive("0123456789abcdef")))
        val waiting = p.rig.store(BSD_A)
        waiting.isWindowVisible = true
        waiting.loadLobby(users = true)
        runCurrent()
        assertNull(waiting.session)
        assertTrue(waiting.match?.meFinalSent == true && waiting.scoreUnknown && !waiting.canResign)
        assertEquals(BumpSoccerDuelText.resultChecking, BumpSoccerDuelText.waitingLine(waiting.match))
        assertEquals(BumpSoccerDuelText.resultSoon, BumpSoccerDuelText.waitingSubline(waiting.match))
        waiting.resign()
        runCurrent()
        assertEquals(0, p.server.calls(BSD_A, "bump_soccer_resign").size, "끝 보고를 보낸 판을 기권했다 — 이긴 판을 넘긴다")
        val polls0 = p.server.calls(BSD_A, "bump_soccer_state").size
        bsdRun(p.clock, p.net, listOf(waiting), steps = 30 * 3, bots = false)
        assertTrue(p.server.calls(BSD_A, "bump_soccer_state").size - polls0 >= 2, "결과를 기다리며 상태를 조회해야 한다")
        // 끝 보고 없음 · 시작 5초 넘음 → 판 상태를 잃은 앱 = 곧바로 lost_state 기권.
        p.server.match!!.players[BSD_A]!!.final = null
        val lost = p.rig.store(BSD_A)
        lost.isWindowVisible = true
        lost.loadLobby(users = true)
        runCurrent()
        val resigns = p.server.calls(BSD_A, "bump_soccer_resign")
        assertEquals(1, resigns.size)
        assertEquals("lost_state", resigns[0].args.str("p_reason"))
        assertEquals(BumpSoccerEndReason.resign, lost.match?.endReason)
        assertEquals("lost_state", lost.match?.endNote)
        assertTrue(lost.scoreUnknown, "기권으로 끝나 서버 점수가 없는 시작된 판 — '—'")
    }

    @Test
    fun lateStartTable() {
        assertEquals(BumpSoccerDuelStore.LateStart.waitResult, BumpSoccerDuelStore.lateStart(60_000.0, false, false, finalSent = true))
        assertEquals(BumpSoccerDuelStore.LateStart.start, BumpSoccerDuelStore.lateStart(60_000.0, sawPreStart = true, hadSession = false, finalSent = false))
        assertEquals(BumpSoccerDuelStore.LateStart.resign, BumpSoccerDuelStore.lateStart(5_001.0, sawPreStart = true, hadSession = true, finalSent = false))
        assertEquals(BumpSoccerDuelStore.LateStart.start, BumpSoccerDuelStore.lateStart(5_000.0, false, false, false))
    }

    @Test
    fun gameBlockedLinesAndRoomGone() = runTest {
        val p = pair()
        p.a.refreshDoor(force = true)
        p.a.loadLobby(users = true)
        p.server.challengeRefusal = "game_blocked"
        p.a.gameBlockHook = object : com.yehsung.aingcheck.core.stores.games.GameBlockHook {
            override fun reason(key: String): String? = if (key == "bump_soccer") "소마 그룹 사람끼리는 할 수 없는 게임이에요" else null
            override fun serverRefused() {}
        }
        p.a.challenge(BSD_B)
        assertEquals("소마 그룹 사람끼리는 할 수 없는 게임이에요", p.a.notice)
        p.a.gameBlockHook = null
        p.a.challenge(BSD_B)
        assertEquals(com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.blockedFallback, p.a.notice)
        p.server.challengeRefusal = "target_game_blocked"
        p.a.challenge(BSD_B)
        assertEquals(com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.blockedFallback, p.a.notice, "v2 — 옛 이름 target_game_blocked 도 같은 글")
        assertEquals(BumpSoccerDuelText.serverBusy, BumpSoccerDuelText.roomGoneReason("server_busy"))
        assertTrue(BumpSoccerDuelText.roomGoneReason("host_left") == null && BumpSoccerDuelText.roomGoneClosesRoom("host_left"))
        assertEquals(com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.blockedFallback, BumpSoccerDuelText.roomGoneReason("game_blocked"))
        assertTrue(BumpSoccerDuelText.roomGoneClosesRoom(null) && !BumpSoccerDuelText.roomGoneClosesRoom("server_busy"))
    }

    @Test
    fun resultButtonWaitsOneSecondAndResetClears() = runTest {
        val p = pair()
        bsdAcceptedPair(p.a, p.b)
        playUntil(p, 0.5)
        p.a.resign()
        runCurrent()
        assertTrue(p.a.match?.isFinished == true)
        assertFalse(p.a.acceptsResultButton || p.a.leaveResult())
        p.clock.advance(0.6)
        assertFalse(p.a.acceptsResultButton)
        p.clock.advance(0.5)
        assertTrue(p.a.acceptsResultButton)
        val ch = p.rig.channels[BSD_B]!!.last()
        assertTrue(ch.isJoined)
        p.b.reset()
        assertTrue(p.b.match == null && p.b.lobby == null && !p.b.doorOpen && p.b.frameTopicOpen == null && !ch.isJoined && p.b.session == null)
        assertTrue(p.a.leaveResult())
        assertNull(p.a.match)
    }

    @Test
    fun pingerEchoesAndPatienceOpensAtFirstPeerPing() {
        val a = LockstepPinger(0)
        val b = LockstepPinger(1)
        val pa = assertNotNull(a.next(100.0))
        assertTrue(LockstepPinger.isPing(pa) && pa.echo == -1L && pa.holdMs == 0L)
        b.receive(pa.copy(acks = listOf(4, 8)), 100.05)
        assertNull(b.startedAt, "받은 끝이 [0,0] 이 아닌 장은 핑이 아니다")
        b.receive(pa, 100.05)
        assertEquals(100.05, b.startedAt)
        val pb = assertNotNull(b.next(100.08))
        assertEquals(1L, pb.echo)
        assertEquals(30L, pb.holdMs)
        a.receive(pb, 100.12)
        assertEquals(listOf(90L), a.samplesMs, "메아리 − 상대가 든 시간")
        a.receive(pa, 100.2)
        assertEquals(1, a.samplesMs.size, "내 자리 장은 무시")
        assertNull(a.readyRTT(100.3), "10개 전엔 기다린다")
        for (k in 1..9) {
            val t = 200.0 + k * 0.3
            val f = assertNotNull(a.next(t))
            b.receive(f, t + 0.04)
            val g = assertNotNull(b.next(t + 0.05))
            a.receive(g, t + 0.09)
        }
        assertTrue(a.isComplete)
        assertEquals(80L, a.readyRTT(203.0), "표본 [90, 80×9] 의 p90")
        // 참을성(12-08): 상대가 안 보이면 몇 초가 지나도 준비를 안 낸다 · 상대 핑을 받고 8초에 8000.
        val lonely = LockstepPinger(0)
        lonely.next(100.0)
        assertTrue(lonely.readyRTT(108.0) == null && lonely.readyRTT(119.9) == null, "상대가 안 보이는데 참을성 시계가 흘렀다")
        val late = LockstepPinger(1)
        lonely.receive(assertNotNull(late.next(120.0)), 120.0)
        assertEquals(120.0, lonely.startedAt)
        assertNull(lonely.readyRTT(127.9))
        assertEquals(LockstepPinger.FALLBACK_RTT_MS, lonely.readyRTT(128.0))
        assertEquals("응답이 없어요", BumpSoccerDuelText.slowRTTLine(lonely.readyRTT(128.0)))
    }
}
