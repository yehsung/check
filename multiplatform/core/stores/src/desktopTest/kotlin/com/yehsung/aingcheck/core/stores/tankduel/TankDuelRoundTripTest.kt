// 원본: 축구 1:1 왕복 시험(BumpSoccerDuelRoundTripTest.kt)을 탱크로 — 맥 Tests/checkTests/TankDuelStoreTests 와 같은 갈래(정산 · 보고 다름 · 망 모의)
//
// 탱크 1:1 왕복 — 가짜 서버(계약 계산) + 진짜 스토어 둘 + 메모리 입력 채널(Phoenix 봉투 글자 그대로). 망 모의(지연 · 잃음 · 순서 ·
// 한쪽 얼음 · 소켓 닫힘)는 이 위에서 허브 건넴을 비틀어 잰다 — 엔진 · 세션 단위 망 모의는 core:rules 골든(짝 판 7)이 이미 Swift 와 대조한다.
// 없으면(스텁만 있으면 초록으로 지나가는 결함):
//  · 두 앱이 다른 판을 두면(자리 뒤집기 · 입력 지연 값 · 받은 장 순서) 최종 보고가 갈려 판이 모두 무효가 된다.
//  · '골!' 을 예측 상태에서 띄우면 되감기로 사라질 골을 보여 준다(계약 §6-5 — 확정 뒤에만).
//  · 마지막 최종 보고를 낸 쪽이 판 조회를 안 하면 결과를 영영 못 받는다(§6-6).
package com.yehsung.aingcheck.core.stores.tankduel

import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWaitLevel
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelSeat
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelOutcome
import com.yehsung.aingcheck.core.stores.lockstep.MemoryLockstepHub
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class TankDuelRoundTripTest {
    private class Pair2(val rig: BsdRig, val net: BsdDelivery, val a: TankDuelStore, val b: TankDuelStore) {
        val server get() = rig.server
        val clock get() = rig.clock
        val hub get() = rig.hub
    }

    private suspend fun TestScope.pair(lag: Int = 2, seed: Long = 20_261_207): Pair2 {
        val clock = BsdClock()
        val rig = BsdRig(this, clock, BsdServer(clock, seed), MemoryLockstepHub())
        val a = rig.store(BSD_A)
        val b = rig.store(BSD_B)
        return Pair2(rig, BsdDelivery(rig.hub, lag), a, b)
    }

    private fun bothDone(p: Pair2) = p.a.match?.isFinished == true && p.b.match?.isFinished == true

    @Test
    fun fullMatchSettlesWhenBothFinalsAgree() = runTest {
        val p = pair(lag = 2)
        val (a, b) = p.a to p.b
        var finishedA = 0
        var finishedB = 0
        var startedA = 0
        var invitesB = 0
        val holding = mutableListOf<Boolean>()
        a.onMatchFinished = { finishedA += 1 }
        b.onMatchFinished = { finishedB += 1 }
        a.onMatchStarted = { startedA += 1 }
        b.onInviteArrived = { invitesB += 1 }
        a.onHoldingActivityChange = { holding += it }
        bsdAcceptedPair(a, b)
        assertTrue(invitesB == 1 && startedA == 1, "받은 신청 $invitesB · 시작 $startedA")
        // 씨앗이 홀수 → 받은 사람(B)이 왼쪽 · 신청자(A)가 오른쪽 — A 화면은 뒤집힌다.
        assertEquals(TankDuelSeat.right, a.match?.seat)
        assertEquals(TankDuelSeat.left, b.match?.seat)
        assertTrue(a.screen == TankDuelScreen.waiting && b.screen == TankDuelScreen.waiting && a.session == null)
        assertTrue(a.framesJoined && b.framesJoined, "판 채널에 붙어야 핑을 한다")
        assertEquals(listOf(true), holding, "이 기기가 두는 진행 판 — 화면 켜 두기를 붙든다")

        var goalChecks = 0
        var earlyFlash = 0
        var predictedAhead = 0
        var sawCountdown = false
        val flashes = mutableListOf<Long>()
        bsdRun(p.clock, p.net, listOf(a, b), steps = 30 * 60, kicks = listOf(false, true), each = {
            for (s in listOf(a, b)) {
                val session = s.session ?: continue
                if (s.screen == TankDuelScreen.countdown) sawCountdown = true
                val pr = session.engine.engine
                val c = session.confirmedState.engine
                if (pr.scores.sum() > c.scores.sum()) predictedAhead += 1
                val g = s.pointFlash
                if (g != null) {
                    goalChecks += 1
                    if (g.tick > session.confirmedTick) earlyFlash += 1
                    if (s === a && flashes.lastOrNull() != g.tick) flashes += g.tick
                }
            }
        }, until = { bothDone(p) })

        val m = assertNotNull(p.server.match)
        assertEquals("finished", m.status, "서버 판이 안 닫혔다")
        assertTrue(m.endReason in listOf("target", "time", "golden"), "정상 판정이어야 한다 — ${m.endReason}")
        for (user in listOf(BSD_A, BSD_B)) {
            val readies = p.server.calls(user, "tank_duel_report", "ready")
            assertEquals(1, readies.size, "준비 보고는 한 번")
            val rtt = readies[0].args.long("p_rtt_ms") ?: -1
            assertTrue(rtt in 100..300, "핑 p90 ${rtt}ms — 늦음 2걸음 왕복이면 133ms 언저리")
            assertEquals("android", readies[0].args.str("p_platform"))
        }
        assertEquals(2L to 4L, m.delay, "탱크 지연 정책 — 왕복 133ms 면 D 2 · De 4")
        assertTrue(sawCountdown, "3-2-1 을 거쳐야 한다")
        val fa = assertNotNull(a.session?.final)
        val fb = assertNotNull(b.session?.final)
        assertTrue(fa.fingerprint == fb.fingerprint && fa.endTick == fb.endTick && fa.chain == fb.chain, "두 엔진이 다른 판을 두었다")
        val goals = assertNotNull(m.goals)
        assertEquals(goals.first, a.session?.confirmedState?.engine?.scores?.get(0)?.toLong())
        val ma = assertNotNull(a.match)
        val mb = assertNotNull(b.match)
        assertTrue(ma.myFinalGoals == goals.second && ma.theirFinalGoals == goals.first && mb.myFinalGoals == goals.first, "A 는 오른쪽 — 내 골 = R")
        val mirror = (ma.outcome to mb.outcome) in listOf(
            TankDuelOutcome.win to TankDuelOutcome.loss, TankDuelOutcome.loss to TankDuelOutcome.win,
            TankDuelOutcome.draw to TankDuelOutcome.draw,
        )
        assertTrue(mirror, "두 결과가 거울이 아니다 — ${ma.outcome} · ${mb.outcome}")
        assertTrue(finishedA == 1 && finishedB == 1, "판 끝 알림(미션)은 한 번씩")
        assertEquals(listOf(true, false), holding, "판이 끝나면 화면 켜 두기를 놓는다")
        for (user in listOf(BSD_A, BSD_B)) {
            val pl = assertNotNull(m.players[user])
            assertTrue(pl.beats >= 3, "하트비트가 너무 적다 — ${pl.beats}")
            assertTrue(pl.maxGap <= 3_400, "하트비트 틈 ${pl.maxGap}ms")
            assertEquals(0L, pl.awayMs)
        }
        assertTrue(goals.first + goals.second > 0, "점수가 하나도 안 났다 — 시험 봇이 못 맞힌다")
        assertTrue(goalChecks > 0 && earlyFlash == 0, "확정 전 골! — $earlyFlash/$goalChecks")
        assertTrue(predictedAhead > 0, "★ 기준선: 예측이 확정보다 앞선 골이 없었다 — '확정 뒤에만'을 못 가른다")
        assertEquals((goals.first + goals.second).toInt(), flashes.size, "골! 은 골마다 한 번")
        assertEquals(1, p.server.calls(BSD_A, "tank_duel_report", "final").size)
        assertEquals(1, p.server.calls(BSD_B, "tank_duel_report", "final").size)
        val body = p.server.calls(BSD_A, "tank_duel_report", "final")[0].args["p_final"] as JsonObject
        assertEquals(setOf("winner_side", "scores", "end_tick", "fp", "chain", "reason", "late_p50", "late_p95"), body.keys)
        val fp = body.str("fp") ?: ""
        assertTrue(fp.length == 16 && fp == fp.lowercase() && fp.all { it in "0123456789abcdef" })
        assertEquals(listOf(goals.first, goals.second), (body["scores"] as JsonArray).map { it.toString().toLong() })
        assertTrue(a.screen == TankDuelScreen.finished && b.screen == TankDuelScreen.finished && !a.takesKeys)
        assertTrue(p.hub.delivered > 100)
        for (s in listOf(a, b)) {
            val mm = assertNotNull(s.match)
            assertEquals("판돈 없는 판 · 전적에 남아요", TankDuelText.resultFootnote(mm.isVoid, mm.stake, mm.rubyDelta ?: 0))
            assertTrue(!s.scoreUnknown, "세션이 있는 판은 점수를 안다")
        }
    }

    // ---- 〔판 20〕 판 중 [나가기] — '지금 나가면 이 판은 져요'가 사실이어야 한다

    /** 없으면: 떠난 사람의 탱크가 가만히 선 채 판이 끝까지 이어진다(상대는 몇 분을 기다린다). */
    @Test
    fun leavingWhileConnectedEndsTheMatchAtOnce() = runTest {
        val p = pair()
        bsdAcceptedPair(p.a, p.b)
        bsdRun(p.clock, p.net, listOf(p.a, p.b), steps = 30 * 30, until = { p.a.screen == TankDuelScreen.playing })
        p.a.leaveMatch()
        bsdRun(p.clock, p.net, listOf(p.b), steps = 30 * 5, until = { p.b.match?.isFinished == true })
        assertEquals(TankDuelOutcome.win, p.b.match?.outcome, "상대가 바로 이기지 않는다")
        assertEquals(1, p.server.calls(BSD_A, "tank_duel_resign").size)
        assertEquals(TankDuelOutcome.loss, p.a.match?.outcome)
        assertTrue(p.a.session == null && !p.a.framesJoined)
    }

    /** 없으면: 앞서 있던 사람이 나가도 시간이 다 돼 이긴다. */
    @Test
    fun leavingWhileAheadStillLoses() = runTest {
        val p = pair()
        bsdAcceptedPair(p.a, p.b)
        bsdRun(p.clock, p.net, listOf(p.a, p.b), steps = 30 * 170, kicks = listOf(false, true), until = { p.a.myScore > p.a.theirScore && !p.a.playedOut })
        assertTrue(p.a.myScore > p.a.theirScore && p.a.canResign, "기준선: A 가 앞선 판 — ${p.a.myScore} : ${p.a.theirScore}")
        p.a.leaveMatch()
        bsdRun(p.clock, p.net, listOf(p.b), steps = 30 * 5, until = { p.b.match?.isFinished == true })
        assertEquals(TankDuelOutcome.win, p.b.match?.outcome)
        assertEquals(TankDuelOutcome.loss, p.a.match?.outcome, "앞선 채 나간 사람이 지지 않았다")
    }

    /** 없으면: 끊긴 채 나간 뒤에도 앱이 보고를 이어 가, 다시 붙는 순간 자리 비움이 풀려 판이 안 끝난다. */
    @Test
    fun leavingWhileOfflineEndsByAwayAndTheResultIsThereOnReturn() = runTest {
        val p = pair()
        bsdAcceptedPair(p.a, p.b)
        bsdRun(p.clock, p.net, listOf(p.a, p.b), steps = 30 * 30, until = { p.a.screen == TankDuelScreen.playing })
        val rpcs = listOf("tank_duel_resign", "tank_duel_state", "tank_duel_lobby", "tank_duel_report")
        for (rpc in rpcs) p.rig.offline += BSD_A to rpc
        p.a.leaveMatch()
        p.a.isWindowVisible = false
        // 보고 길만 다시 열려도 떠난 앱은 보고하지 않는다.
        p.rig.offline -= BSD_A to "tank_duel_report"
        val reports = p.server.calls(BSD_A, "tank_duel_report").size
        val steps = bsdRun(p.clock, p.net, listOf(p.a, p.b), steps = 30 * 25, until = { p.b.match?.isFinished == true })
        assertEquals(reports, p.server.calls(BSD_A, "tank_duel_report").size, "떠난 판을 앱이 계속 보고한다")
        assertEquals(TankDuelOutcome.win, p.b.match?.outcome)
        assertEquals("disconnect", p.server.match?.endReason)
        assertTrue(steps in 30 * 14..30 * 23, "약 18초 뒤 끝나야 한다 — ${steps / 30}초")
        // 다시 붙어 돌아오면 결과가 보인다.
        for (rpc in rpcs) p.rig.offline -= BSD_A to rpc
        p.a.refreshState()
        assertTrue(p.a.match?.isFinished == true && p.a.match?.outcome == TankDuelOutcome.loss)
    }

    /** 없으면: 끊긴 채 나간 뒤 곧 다시 붙으면 판이 되살아나거나, 기권이 끝내 안 간다. */
    @Test
    fun reconnectingSoonAfterLeavingSendsTheResignInsteadOfResuming() = runTest {
        val p = pair()
        bsdAcceptedPair(p.a, p.b)
        bsdRun(p.clock, p.net, listOf(p.a, p.b), steps = 30 * 30, until = { p.a.screen == TankDuelScreen.countdown })
        p.rig.offline += BSD_A to "tank_duel_resign"
        p.a.leaveMatch()
        runCurrent()
        assertTrue(p.a.awaitingResult && !p.a.canResign && p.a.match?.isFinished == false)
        p.rig.offline.clear()
        p.a.refreshState()
        runCurrent()
        assertNull(p.a.session, "떠난 판이 되살아났다")
        assertEquals(TankDuelOutcome.loss, p.a.match?.outcome)
    }

    /** 없으면: 내 점수를 보낸 뒤 나가면 이긴 판을 기권으로 바꾼다. */
    @Test
    fun leavingAfterPlayingItOutSendsNoResign() = runTest {
        val p = pair()
        bsdAcceptedPair(p.a, p.b)
        // 최종 보고가 서버에 닿지 못한다 — 보고 깃발이 내려간 사이에도 결과는 이미 정해졌다.
        bsdRun(p.clock, p.net, listOf(p.a, p.b), steps = 30 * 200, until = {
            if (p.a.session?.confirmedState?.engine?.scores?.any { it >= 2 } == true) p.rig.offline += BSD_A to "tank_duel_report"
            p.a.session?.final != null
        })
        assertNotNull(p.a.session?.final, "기준선: 끝까지 둔 판")
        assertTrue(p.a.playedOut && !p.a.canResign)
        p.a.leaveMatch()
        runCurrent()
        assertEquals(0, p.server.calls(BSD_A, "tank_duel_resign").size, "이미 끝난 결과를 기권으로 바꿨다")
        assertNotNull(p.a.session, "최종 보고를 다시 내려면 판을 쥐고 있어야 한다")
    }

    @Test
    fun differentFinalsVoidDispute() = runTest {
        val p = pair()
        p.server.tamperFinalOf = BSD_B
        var finished = 0
        p.a.onMatchFinished = { finished += 1 }
        p.b.onMatchFinished = { finished += 1 }
        bsdAcceptedPair(p.a, p.b)
        bsdRun(p.clock, p.net, listOf(p.a, p.b), steps = 30 * 60, until = { bothDone(p) })
        assertEquals("void_dispute", p.server.match?.endReason)
        for (s in listOf(p.a, p.b)) {
            val m = assertNotNull(s.match)
            assertEquals(TankDuelEndReason.voidDispute, m.endReason)
            assertTrue(m.isVoid && m.rubyDelta == 0L)
            assertEquals(TankDuelText.noStakeResult, TankDuelText.resultFootnote(m.isVoid, m.stake, 0))
        }
        assertEquals(0, finished, "무효 판은 미션에 안 센다")
    }

    /** 망 모의 — 지연 · 잃음 · 순서 · 한쪽 얼음 · 소켓 닫힘: 판은 정상 판정으로 닫히고 두 엔진의 끝 지문 · 사슬 · 끝 걸음이 같다. */
    @Test
    fun netSimConditionsKeepBothEnginesInStep() = runTest {
        data class Cond(val name: String, val lag: Int, val drop: Double = 0.0, val reorder: Boolean = false, val freezeB: Pair<Int, Int>? = null, val closeAAt: Int? = null)
        val conds = listOf(
            Cond("지연 1걸음", lag = 1),
            Cond("지연 3걸음 + 잃음 15%", lag = 3, drop = 0.15),
            Cond("순서 뒤집힘 + 지연 2걸음", lag = 2, reorder = true),
            Cond("B 얼음 2초", lag = 1, freezeB = 30 * 7 to 30 * 9),
            Cond("A 소켓 닫힘", lag = 1, closeAAt = 30 * 8),
        )
        for ((i, c) in conds.withIndex()) {
            val p = pair(lag = c.lag, seed = 20_261_207L + i * 2)
            val rnd = Random(77 + i)
            if (c.drop > 0) p.net.keep = { rnd.nextDouble() >= c.drop }
            p.net.reorder = c.reorder
            bsdAcceptedPair(p.a, p.b)
            var rollbacks = 0
            var curtainA = false
            var closedSent = false
            var rejoined = false
            bsdRun(p.clock, p.net, listOf(p.a, p.b), steps = 30 * 60, on = { step, idx ->
                !(idx == 1 && c.freezeB != null && step >= c.freezeB.first && step < c.freezeB.second)
            }, each = { step ->
                if (c.closeAAt != null && step == c.closeAAt) {
                    p.rig.channels[BSD_A]?.lastOrNull()?.simulateClose(1006)
                    closedSent = true
                }
                if (closedSent && c.closeAAt != null && step > c.closeAAt && p.a.framesJoined) rejoined = true
                if (p.a.waitLevel != LockstepWaitLevel.none) curtainA = true
                rollbacks = (p.a.session?.stats?.rollbacks ?: 0) + (p.b.session?.stats?.rollbacks ?: 0)
            }, until = { bothDone(p) })
            val m = assertNotNull(p.server.match, c.name)
            assertTrue(m.endReason in listOf("target", "time", "golden"), "${c.name}: 정상 판정이어야 한다 — ${m.endReason}")
            val fa = assertNotNull(p.a.session?.final, c.name)
            val fb = assertNotNull(p.b.session?.final, c.name)
            assertTrue(fa.fingerprint == fb.fingerprint && fa.chain == fb.chain && fa.endTick == fb.endTick, "${c.name}: 두 엔진이 갈렸다")
            if (c.lag >= 1 && c.freezeB == null && c.closeAAt == null) assertTrue(rollbacks > 0, "${c.name}: ★ 되감기가 한 번도 안 일어났다")
            if (c.freezeB != null) assertTrue(curtainA, "${c.name}: 상대가 얼었는데 A 가 안 멈췄다")
            if (closedSent) {
                assertTrue(rejoined, "${c.name}: 닫힌 뒤 다시 붙지 않았다")
                val closes = p.server.calls(BSD_A, "tank_duel_report", "beat").mapNotNull { it.args["p_rt_close"] as? JsonObject }
                assertEquals(1, closes.size, "${c.name}: 채널 닫힘은 다음 하트비트에 한 번 — $closes")
                assertEquals("closed", closes[0].str("reason"))
                assertEquals(1006L, closes[0].long("code"))
            }
        }
    }

    // ---- 〔판 22〕 끊긴 채 나간 뒤 기권이 저절로 간다(refreshState 를 직접 부르지 않고 시간만 흘린다)

    private suspend fun TestScope.left(p: Pair2): Unit {
        bsdAcceptedPair(p.a, p.b)
        bsdRun(p.rig.clock, p.net, listOf(p.a, p.b), steps = 30 * 30, until = { p.a.screen == TankDuelScreen.playing })
        assertEquals(TankDuelScreen.playing, p.a.screen, "기준선: 도는 판")
        p.rig.offline += BSD_A to "tank_duel_resign"
        p.a.leaveMatch()
        runCurrent()
        assertEquals(0, resigns(p), "기준선: 첫 기권은 못 갔다")
        assertTrue(p.a.match?.isFinished == false)
    }

    private fun resigns(p: Pair2) = p.rig.server.calls(BSD_A, "tank_duel_resign").size

    private fun TestScope.pass(seconds: Int) {
        advanceTimeBy(seconds * 1_000L)
        runCurrent()
    }

    /** 없으면: 아주 짧게 끊겨 실시간이 그대로면 다시 붙음이 없어 기권이 끝내 안 간다. 다시 보낸 것도 실패하면 또 보낸다. */
    @Test
    fun leftResignGoesByItselfOnceTheServerIsReachable() = runTest {
        val p = pair()
        left(p)
        pass(7) // 2초 · 6초의 다시 보내기도 끊긴 채
        assertEquals(0, resigns(p))
        p.rig.offline.clear()
        pass(8)
        assertEquals(1, resigns(p), "이어졌는데 기권이 저절로 안 갔다")
        assertEquals(TankDuelOutcome.loss, p.a.match?.outcome)
        pass(120)
        assertEquals(1, resigns(p), "끝난 판에 기권을 또 보냈다")
    }

    /** 없으면: 첫 기권이 답을 기다리는 사이 다시 붙으면 건너뛰고, 그 첫 요청이 실패하면 다시 없다. */
    @Test
    fun leftResignSurvivesAReconnectWhileTheFirstOneIsStillWaiting() = runTest {
        val p = pair()
        bsdAcceptedPair(p.a, p.b)
        bsdRun(p.rig.clock, p.net, listOf(p.a, p.b), steps = 30 * 30, until = { p.a.screen == TankDuelScreen.playing })
        p.rig.slowOffline += BSD_A to "tank_duel_resign"
        p.a.leaveMatch()
        pass(10)
        p.a.handleSignal() // 다시 붙음 = 초인종이 판을 다시 읽는다
        runCurrent()
        assertEquals(0, resigns(p), "기준선: 첫 요청이 아직 답을 기다린다")
        p.rig.slowOffline.clear()
        pass(20 + 3) // 30초에 첫 요청이 실패 → 2초 뒤 다시
        assertEquals(1, resigns(p), "첫 기권이 늦게 실패한 뒤 다시 가지 않았다")
        assertEquals(TankDuelOutcome.loss, p.a.match?.outcome)
    }

    /** 없으면: 서버가 먼저 끝낸 판에 기권을 계속 보내거나, 판이 안 풀려 다른 1:1 이 막힌다. */
    @Test
    fun leftResignStopsWhenTheMatchHasAlreadyEnded() = runTest {
        val p = pair()
        left(p)
        p.b.resign()
        assertTrue(p.b.match?.isFinished == true, "기준선: 상대 쪽에서 판이 끝났다")
        p.rig.offline.clear()
        pass(3)
        assertTrue(p.a.match?.isFinished == true, "끝난 판인데 아직 두는 중이라 다른 1:1 을 막는다")
        val sent = resigns(p)
        assertTrue(sent <= 1)
        pass(120)
        assertEquals(sent, resigns(p))
    }

    /** 없으면: 앞 사람이 못 보낸 기권이 다음 사람의 로그인으로 나간다. */
    @Test
    fun leftResignIsDroppedWhenSomeoneElseSignsIn() = runTest {
        val p = pair()
        left(p)
        p.a.reset()
        p.rig.offline.clear()
        pass(120)
        assertEquals(0, resigns(p), "로그인이 바뀌었는데 앞 사람의 기권이 나갔다")
    }
}
