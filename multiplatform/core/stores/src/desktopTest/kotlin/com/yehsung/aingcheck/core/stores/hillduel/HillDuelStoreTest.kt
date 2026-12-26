// 원본: Tests/checkTests/V04xxHillDuelStoreTests.swift @ bb540cd4(feat/hill-drive-1206 — 맥 1:1 검토 고침 포함) — Android
//
// 아잉 언덕 드라이브 1:1 스토어 — 맥 1:1 검토가 찾은 **열 규칙**(작업 지시 (1)~(10))과 안드로이드 생명주기를 **결과로** 잰다.
// 서버는 DuelStubServer(rpc 별 처리기 · 가상 시간 응답), 시계 둘(벽시계 · 단조)은 시험이 쥔다. 단언마다 값 하나만 바꾼 기준선을 같이 둔다
// (같은 입력만 견주면 영원히 초록 — 메모 comparison-baseline-must-differ).
package com.yehsung.aingcheck.core.stores.hillduel

import com.yehsung.aingcheck.core.net.realtime.RealtimeJoinRejection
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.stores.gomoku.StubReply
import com.yehsung.aingcheck.core.stores.gomoku.settle
import com.yehsung.aingcheck.core.wire.SupabaseSession
import com.yehsung.aingcheck.core.wire.games.HillDuelEndReason
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNotSame
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class HillDuelStoreTest {
    // MARK: 규칙 10 — 출발은 start_at 에 action() 으로만

    /** 없으면: 3-2-1 동안 밟은 가속이 엔진을 먼저 굴려(1:1 은 같은 순간 출발) 한쪽이 몇 m 앞서 나간다 · 또는 밟아 둔 가속을 출발에서 잃는다. */
    @Test
    fun rule10_engineStartsOnlyAtStartAtAndPreStartPressOnlySetsThePedal() = runTest {
        val r = hdRig()
        r.store.isWindowVisible = true
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = r.wallMs + 3_000)))
        settle()
        var shot = r.store.snapshot(r.up)
        assertEquals(HillDuelScreen.countdown, shot.screen)
        assertTrue(abs((shot.countdown ?: 0.0) - 3.0) < 0.001)
        assertEquals(180, shot.remainingSeconds)
        assertTrue(r.store.acceptsPedals, "3-2-1 동안 밟아 둘 수 있다")
        r.store.pedal(gas = true, down = true)
        val game = assertNotNull(r.store.game)
        assertTrue(r.store.gasHeld && game.gasHeld, "출발 전 누름은 페달 값을 바꾼다")
        r.advance(2.5)
        r.store.catchUpEngine(r.up)
        r.store.tick()
        assertEquals(0, game.tick, "출발 전에는 엔진이 구르지 않는다")
        assertEquals(HillGame.Phase.Ready, game.phase, "출발 전 누름이 엔진을 출발시켰다")
        assertEquals(0L, r.store.fedUnits)
        r.advance(0.5 + 2.0)
        r.store.catchUpEngine(r.up)
        assertEquals(240, game.tick, "출발 뒤 2초 = 240걸음")
        assertTrue(game.phase != HillGame.Phase.Ready)
        assertTrue(game.score > 0, "카운트다운에 밟은 가속을 첫 걸음부터 들었다")
        shot = r.store.snapshot(r.up)
        assertEquals(HillDuelScreen.playing, shot.screen)
        assertEquals(178, shot.remainingSeconds)
        r.store.catchUpEngine(r.up)
        assertEquals(240, game.tick, "같은 시각에 몇 번을 불러도 더 가지 않는다")

        // ★ 기준선: 페달을 안 밟은 같은 판은 같은 2초 뒤에도 0 m(밟은 쪽과 갈린다).
        val idle = hdRig()
        idle.store.applyState(hdDecodeState(hdState(nowMs = idle.wallMs, startMs = idle.wallMs + 3_000)))
        idle.advance(5.0)
        idle.store.catchUpEngine(idle.up)
        assertEquals(240, idle.store.game?.tick)
        assertEquals(0, idle.store.game?.score)
    }

    /** 시작 시각을 아직 모르는 판(상대 준비 전)은 페달이 듣지 않는다 — 기다리는 동안 눌린 손가락이 엔진에 실리지 않게. */
    @Test
    fun rule10_pedalsDoNotListenBeforeTheStartIsKnown() = runTest {
        val r = hdRig()
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = null, opReady = false)))
        assertEquals(HillDuelScreen.waiting, r.store.snapshot(r.up).screen)
        assertFalse(r.store.acceptsPedals)
        r.store.pedal(gas = true, down = true)
        assertFalse(r.store.gasHeld, "시작 시각 전 누름이 들어갔다")
        // ★ 기준선: 시작 시각이 서면 같은 누름이 들어간다.
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = r.wallMs + 3_000, meSeq = 2)))
        r.store.pedal(gas = true, down = true)
        assertTrue(r.store.gasHeld)
    }

    // MARK: 판 번호 — 앱이 서버보다 먼저 나간 동안만 잠근다

    /** 없으면: 서버가 번호를 따라온 뒤에도 켜 둔 앱은 껐다 켤 때까지 [신청] · [수락]이 잠긴다. */
    @Test
    fun theUpdateLockLiftsWhenTheServerCatchesUp() = runTest {
        val r = hdRig()
        assertFalse(r.store.updateRequired)
        r.store.applyLobby(hdDecodeLobby(hdLobby(incoming = 1, physics = 3)), users = true)
        assertTrue(r.store.updateRequired, "번호가 다른 동안은 잠근다")
        r.store.applyLobby(hdDecodeLobby(hdLobby(incoming = 1, physics = 4)), users = false)
        assertFalse(r.store.updateRequired, "서버가 따라왔는데 잠긴 채다")
        assertEquals(1, r.store.lobby?.me?.incoming?.size)
        // ★ 기준선: 다시 어긋나면 다시 잠근다(서버를 되돌린 때).
        r.store.applyLobby(hdDecodeLobby(hdLobby(physics = 3)), users = false)
        assertTrue(r.store.updateRequired)
    }

    // MARK: 규칙 3 — 방송이 붙어 있을 때만 3초 박자

    /** 없으면: 방송이 없는데도 3초마다만 보내 상대 진행 막대가 3초씩 멈춘다 · 또는 거리가 안 늘면 보고를 멈춰 15초 침묵 패가 된다. */
    @Test
    fun rule3_reportCadenceIsThreeSecondsOnlyWhileTheBroadcastIsAlive() = runTest {
        val r = hdRig()
        val start = r.wallMs - 1_000
        r.server.respondWith("hill_duel_report") { body, _ ->
            StubReply.Json(hdAction(hdState(nowMs = r.wallMs, startMs = start, meSeq = body.hdLong("p_seq") ?: 0)))
        }
        r.store.isWindowVisible = true
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = start)))
        settle()
        var ghostSeq = 0
        fun run(seconds: Double, ghost: Boolean = false) {
            var t = 0.0
            while (t < seconds - 0.0001) {
                if (ghost && Math.round(t * 10) % 2 == 0L) {
                    ghostSeq += 1
                    r.store.receiveFrameEvent(
                        HillDuelFrameChannelEvent.Frame(
                            HillDuelFrame(ghostSeq, ghostSeq * 24, ghostSeq * 10L, 0, 0, ghostSeq / 10, HillGame.DuelStatus.running),
                        ),
                    )
                }
                r.store.tick()
                settle()
                r.advance(0.1)
                t += 0.1
            }
        }
        val before = r.server.count("hill_duel_report")
        run(6.0)
        val plain = r.server.count("hill_duel_report") - before
        assertTrue(plain in 5..7, "방송 없으면 1초마다 — 6초에 ${plain}번")
        r.store.receiveFrameEvent(HillDuelFrameChannelEvent.Transport(com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent.Joined))
        run(3.0)
        val joinedNoFrames = r.server.count("hill_duel_report") - before - plain
        assertTrue(joinedNoFrames in 2..4, "붙었지만 상대 프레임이 없으면 1초마다 — 3초에 ${joinedNoFrames}번")
        run(9.0, ghost = true)
        val healthy = r.server.count("hill_duel_report") - before - plain - joinedNoFrames
        assertTrue(healthy in 2..4, "방송이 살아 있으면 3초마다 — 9초에 ${healthy}번")
        assertTrue(r.store.broadcastHealthy(r.up))
        // ★ 대조: 채널은 붙은 채 상대 프레임만 1초 넘게 끊겼다 — 다시 1초마다.
        run(6.0)
        val broken = r.server.count("hill_duel_report") - before - plain - joinedNoFrames - healthy
        assertTrue(r.store.framesJoined && !r.store.broadcastHealthy(r.up))
        assertTrue(broken in 5..7, "프레임이 1초 넘게 끊기면 1초마다 — 6초에 ${broken}번")
        val seqs = r.server.bodies("hill_duel_report").mapNotNull { it.hdLong("p_seq") }
        assertEquals(seqs.sorted(), seqs, "seq 는 늘기만")
        assertEquals(seqs.size, seqs.toSet().size)
        assertEquals(0, r.store.game?.score, "페달을 안 밟았다 — 거리 0 인데도 보냈다")
    }

    // MARK: 규칙 1 — 끝난 뒤에는 finished 가 될 때까지 1~2초마다 state

    /** 서버 장부 — 보고가 남긴 마지막 값(맥 HDSBook). */
    private class Book(val goalM: Int) {
        var seq = 0L
        var dist = 0
        var out = false
        var goal = false
        fun note(seq: Long, dist: Int, out: Boolean) {
            if (this.out || goal) return
            this.seq = max(this.seq, seq)
            this.dist = max(this.dist, min(dist, goalM))
            this.out = out
            goal = this.dist >= goalM
        }
    }

    private class EndRun(
        val rig: HdRig,
        val endedAt: Double?,
        val finishedAt: Double?,
        val reportsHalfSecondAfterEnd: Int?,
        val endDist: Int?,
        val statesAtFinish: Int?,
    )

    /** [kind] goal(25 m 결승) · fuel(가만히 — 30초에 커피 끝) · time(6초 판). state 는 [closeAt] 번째(0부터)부터 finished. */
    private fun TestScope.runToEnd(kind: String, closeAt: Int): EndRun {
        val r = hdRig()
        val goalM = if (kind == "goal") 25 else 1_000
        val limitS = if (kind == "time") 6 else 180
        val start = r.wallMs
        val book = Book(goalM)
        fun reply(closed: Boolean): StubReply = StubReply.Json(
            hdAction(
                hdState(
                    status = if (closed) "finished" else "active", nowMs = r.wallMs, startMs = start, meSeq = book.seq, meDist = book.dist,
                    meGoalMs = if (book.goal) start + 1 else null, meOutMs = if (book.out) start + 1 else null,
                    result = if (closed) "challenger_win" else null, winner = if (closed) HD_ME else null,
                    reason = if (closed) kind else null, finalMe = if (closed) book.dist else null, finalOp = if (closed) 0 else null,
                    goalM = goalM, limitS = limitS,
                ),
            ),
        )
        r.server.respondWith("hill_duel_report") { body, _ ->
            book.note(body.hdLong("p_seq") ?: 0, (body.hdLong("p_dist_m") ?: 0).toInt(), body.hdBool("p_out") ?: false)
            reply(closed = false)
        }
        r.server.respondWith("hill_duel_state") { _, index -> reply(closed = index >= closeAt) }
        r.store.isWindowVisible = true
        r.store.applyState(hdDecodeState(hdState(nowMs = start, startMs = start, goalM = goalM, limitS = limitS)))
        if (kind != "fuel") r.store.pedal(gas = true, down = true)
        var endedAt: Double? = null
        var finishedAt: Double? = null
        var reportsAfter: Int? = null
        var endDist: Int? = null
        var statesAtFinish: Int? = null
        var t = 0.0
        while (t < 40 && (finishedAt == null || t < finishedAt + 3) && (closeAt < Int.MAX_VALUE || endedAt == null || t < endedAt + 3)) {
            r.store.tick()
            settle()
            if (endedAt == null && r.store.game?.endReason != null) {
                endedAt = t
                endDist = r.store.game?.score
            }
            val e = endedAt
            if (e != null && reportsAfter == null && t >= e + 0.5) reportsAfter = r.server.count("hill_duel_report")
            if (finishedAt == null && r.store.match?.isFinished == true) {
                finishedAt = t
                statesAtFinish = r.server.count("hill_duel_state")
            }
            r.advance(0.05)
            t += 0.05
        }
        return EndRun(r, endedAt, finishedAt, reportsAfter, endDist, statesAtFinish)
    }

    /**
     * 없으면(계약 §6-5): 상대 보고와 같은 순간에 낸 결승 · 끝 보고는 서버가 판을 못 닫고 active 로 돌려준다 — 초인종만 기다리면 결과가 백스톱(약 1분)까지
     * 늦는다. 거꾸로 닫힌 뒤에도 계속 물으면 서버를 두드린다.
     */
    @Test
    fun rule1_afterGoalOrTimeUpAskStateEverySecondUntilFinishedThenStop() = runTest {
        for (kind in listOf("goal", "time")) {
            val closeAt = 4
            val run = runToEnd(kind, closeAt)
            val r = run.rig
            val ended = assertNotNull(run.endedAt, "$kind: 엔진이 끝나지 않았다")
            val finished = assertNotNull(run.finishedAt, "$kind: 판이 끝나지 않았다 — active 를 받고 묻기를 멈췄다")
            assertEquals(if (kind == "goal") HillGame.EndReason.goal else HillGame.EndReason.timeUp, r.store.game?.endReason)
            assertEquals(HillDuelOutcome.win, r.store.match?.outcome)
            assertEquals(if (kind == "goal") HillDuelEndReason.goal else HillDuelEndReason.time, r.store.match?.endReason)
            assertEquals(closeAt + 1, r.server.count("hill_duel_state"), "$kind: 닫힌 뒤에도 물었거나 덜 물었다")
            assertEquals(run.statesAtFinish, r.server.count("hill_duel_state"), "$kind: 닫힌 뒤 3초 동안 또 물었다")
            // 1초마다: 넷은 active · 다섯째 finished → 끝에서 4초 남짓. 걸음마다(0.05초) 물었다면 0.3초 안에 닫혔다(기준선이 갈린다).
            assertTrue(finished - ended in 3.5..8.5, "$kind: 끝 뒤 ${finished - ended}초에 닫혔다 — 1~2초마다가 아니다")
            assertEquals(run.reportsHalfSecondAfterEnd, r.server.count("hill_duel_report"), "$kind: 끝 보고가 적힌 뒤에도 보고를 냈다")
            assertFalse(r.store.gasHeld, "$kind: 끝나면 페달을 놓는다")
        }
    }

    /** 연료 끝: p_out 으로 곧바로 알리고(침묵 패를 막는다) · 굳은 뒤에는 보고 대신 1초마다 state(3초에 2~4번). */
    @Test
    fun rule1_fuelOutReportsOnceWithPOutThenPollsState() = runTest {
        val run = runToEnd("fuel", Int.MAX_VALUE)
        val r = run.rig
        val ended = assertNotNull(run.endedAt)
        assertEquals(HillGame.EndReason.outOfCoffee, r.store.game?.endReason)
        assertTrue(abs(ended - 30) < 0.2, "가만히 있으면 30초에 커피가 떨어진다 — $ended")
        val reports = r.server.bodies("hill_duel_report")
        assertEquals(true, reports.last().hdBool("p_out"))
        assertEquals(1, reports.count { it.hdBool("p_out") == true }, "굳은 뒤에도 p_out 보고를 또 냈다")
        val polls = r.server.count("hill_duel_state")
        assertTrue(polls in 2..4, "굳은 뒤 3초에 state ${polls}번 — 1초마다 한 번이어야 한다")
    }

    // MARK: 규칙 2 — 3초 넘게 답이 없는 보고는 놓고 새로, 늦은 답은 번호표로 버린다

    /** 없으면: 멎은 보고 하나가 그동안 모든 보고를 막아 15초 침묵 패 · 놓을 때 번호표를 안 바꾸면 늦게 온 옛 답이 지금 나가 있는 보고의 자리를 푼다. */
    @Test
    fun rule2_stalledReportIsAbandonedAfterThreeSecondsAndItsLateAnswerIsIgnored() = runTest {
        val r = hdRig()
        val start = r.wallMs - 10_000
        r.server.respondWith("hill_duel_report") { body, index ->
            val seq = body.hdLong("p_seq") ?: 0
            // 첫 보고의 답만 상대 999 m 를 싣는다 — 버려지지 않으면 상대 막대가 튄다.
            val reply = StubReply.Json(hdAction(hdState(nowMs = r.wallMs, startMs = start, meSeq = seq, opDist = if (index == 0) 999 else 100)))
            when (index) {
                0 -> StubReply.Delayed(8.0, reply)
                2 -> StubReply.Delayed(12.0, reply)
                else -> reply
            }
        }
        r.store.isWindowVisible = true
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = start, meSeq = 5)))
        settle()
        assertEquals(1, r.server.count("hill_duel_report"))
        assertTrue(r.store.reportInFlight)
        r.advance(2.9)
        r.store.tick()
        settle()
        assertEquals(1, r.server.count("hill_duel_report"), "★ 기준선: 3초 전엔 나가 있는 보고를 기다린다")
        assertTrue(r.store.reportInFlight)
        r.advance(0.2)
        r.store.tick()
        settle()
        assertEquals(2, r.server.count("hill_duel_report"), "3초 넘게 멎은 보고를 놓고 새로 내야 한다")
        assertFalse(r.store.reportInFlight)
        assertEquals(7L, r.store.match?.mySeq)
        assertEquals(100, r.store.match?.opponentServerDist)
        assertFalse(r.store.connectionTrouble, "멎음 한 번은 연결 문제로 띄우지 않는다")
        // 셋째 보고(12초 걸림)를 낸 채로 첫 보고의 늦은 답(8초)이 닿게 둔다.
        r.advance(1.1)
        r.store.tick()
        settle()
        assertEquals(3, r.server.count("hill_duel_report"))
        advanceTimeBy(8_500)
        runCurrent()
        assertTrue(r.store.reportInFlight, "늦게 온 첫 보고의 답이 셋째 보고의 자리를 풀었다")
        assertEquals(100, r.store.match?.opponentServerDist, "버린 답의 상대 거리가 들어왔다")
        assertEquals(listOf(6L, 7L, 8L), r.server.bodies("hill_duel_report").mapNotNull { it.hdLong("p_seq") })
        advanceTimeBy(4_000)
        runCurrent()
        assertFalse(r.store.reportInFlight)
        assertEquals(8L, r.store.match?.mySeq)
    }

    // MARK: 규칙 4 — frames null 이면 채널 닫기 · 다시 오면 열기

    @Test
    fun rule4_framesNullClosesTheChannelAndReturningFramesReopenIt() = runTest {
        val r = hdRig()
        val spy = HdSpyChannel()
        r.store.makeFrameChannel = { spy }
        val start = r.wallMs - 5_000
        fun state(seq: Long, frames: Boolean) = hdDecodeState(hdState(nowMs = r.wallMs, startMs = start, meSeq = seq, frames = frames))
        r.store.applyState(state(3, frames = true))
        assertEquals(listOf("hill_duel:$HD_MATCH"), spy.connects)
        r.store.receiveFrameEvent(HillDuelFrameChannelEvent.Transport(com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent.Joined))
        r.store.receiveFrameEvent(HillDuelFrameChannelEvent.Frame(HillDuelFrame(1, 600, 6_000, 0, 0, 61, HillGame.DuelStatus.running)))
        assertTrue(r.store.broadcastHealthy(r.up))
        r.store.applyState(state(4, frames = true))
        assertEquals(0, spy.disconnects, "★ 기준선: 켜진 채 온 state 는 그대로 둔다")
        assertTrue(r.store.framesJoined)
        assertEquals(1, spy.connects.size)
        r.store.applyState(state(5, frames = false))
        assertEquals(1, spy.disconnects, "방송이 꺼졌는데 채널이 남았다")
        assertNull(r.store.frameTopicOpen)
        assertFalse(r.store.framesJoined)
        assertFalse(r.store.broadcastHealthy(r.up), "방송이 닫혔으니 보고는 1초 박자로 돌아간다")
        r.store.applyState(state(6, frames = true))
        assertEquals(2, spy.connects.size, "방송이 다시 켜지면 다시 연다")
    }

    /**
     * 없으면(12-07 안드로이드 1:1 검토 · 맥도 같은 자리): 정책이 방송 토픽을 거절해도 보고 응답마다 [HillDuelStore.applyState] 가 채널을 다시 열어
     * 1초마다 소켓을 새로 붙였다 거절당한다(방송이 없으니 보고가 1초 박자 — 3분 판 내내 180번). 같은 판 · 같은 토큰이면 다시 열지 않고,
     * 로그인 토큰이 바뀌거나 서버가 방송을 껐다 켜면 한 번 더 열어 본다.
     */
    @Test
    fun rule4_rejectedBroadcastStaysClosedUntilTheTokenOrTheSwitchChanges() = runTest {
        val r = hdRig()
        val spy = HdSpyChannel()
        r.store.makeFrameChannel = { spy }
        val start = r.wallMs - 5_000
        fun state(seq: Long, frames: Boolean = true) = hdDecodeState(hdState(nowMs = r.wallMs, startMs = start, meSeq = seq, frames = frames))
        val unauthorized = HillDuelFrameChannelEvent.Transport(RealtimeTransportEvent.JoinRejected(RealtimeJoinRejection.Unauthorized))
        r.store.applyState(state(3))
        assertEquals(1, spy.connects.size)
        r.store.receiveFrameEvent(unauthorized)
        assertNull(r.store.frameTopicOpen)
        for (seq in 4L..8L) r.store.applyState(state(seq)) // 보고 응답 다섯 번(1초 박자)
        assertEquals(1, spy.connects.size, "거절당한 방송을 보고 응답마다 다시 열었다")
        assertFalse(r.store.broadcastHealthy(r.up), "방송이 없으니 보고는 1초 박자")
        // 토큰이 바뀌면 한 번 더 열어 본다(거절이 옛 토큰 탓일 수 있다).
        r.host.session = SupabaseSession("access-token-2", null, HD_ME)
        r.store.applyState(state(9))
        assertEquals(listOf("access-token", "access-token-2"), spy.connectTokens, "새 토큰으로 다시 열어야 한다")
        r.store.receiveFrameEvent(unauthorized)
        r.store.applyState(state(10))
        r.store.applyState(state(11))
        assertEquals(2, spy.connects.size, "같은 토큰으로 또 열었다")
        // 서버가 방송을 껐다가(frames null) 다시 켜면 연다(규칙 4).
        r.store.applyState(state(12, frames = false))
        assertEquals(2, spy.connects.size)
        r.store.applyState(state(13))
        assertEquals(3, spy.connects.size, "서버가 방송을 다시 켰는데 열지 않았다")

        // ★ 기준선: 끊김(Closed)은 1초 뒤 다시 연다 — 붙으면 실패 수를 다시 세어, 잇달아 세 번 실패해야 접는다.
        val flaky = hdRig()
        val fs = HdSpyChannel()
        flaky.store.makeFrameChannel = { fs }
        flaky.store.applyState(hdDecodeState(hdState(nowMs = flaky.wallMs, startMs = flaky.wallMs - 5_000, meSeq = 3, frames = true)))
        val joined = HillDuelFrameChannelEvent.Transport(RealtimeTransportEvent.Joined)
        val closed = HillDuelFrameChannelEvent.Transport(RealtimeTransportEvent.Closed(null))
        repeat(4) {
            flaky.store.receiveFrameEvent(joined)
            flaky.store.receiveFrameEvent(closed)
            advanceTimeBy(1_100)
            runCurrent()
        }
        assertEquals(5, fs.connects.size, "붙었다 끊기기 네 번 — 매번 다시 열어야 한다(붙으면 다시 센다)")
        flaky.store.receiveFrameEvent(joined)
        repeat(4) {
            flaky.store.receiveFrameEvent(closed)
            advanceTimeBy(1_100)
            runCurrent()
        }
        assertEquals(8, fs.connects.size, "붙지 못한 채 잇단 끊김은 세 번까지만 다시 연다")
        assertNotNull(flaky.store.framesGaveUpToken)
        flaky.store.applyState(hdDecodeState(hdState(nowMs = flaky.wallMs, startMs = flaky.wallMs - 5_000, meSeq = 4, frames = true)))
        assertEquals(8, fs.connects.size, "접은 방송을 보고 응답이 다시 열었다")
    }

    // MARK: 규칙 5 — 문이 닫혀 있으면 받은 신청 · 알림도 숨긴다

    /** 없으면: 옛 앱(문 닫힘)이 수락할 수 없는 신청을 배지 · 카드 칩 · 방 칸 · 알림으로 띄운다. */
    @Test
    fun rule5_closedDoorHidesInvitesAndTheirAlertsUntilItOpens() = runTest {
        val r = hdRig(build = 100)
        var minBuild = 101L
        r.server.respondWith("hill_duel_android_min_build") { _, _ -> StubReply.Json("$minBuild") }
        r.server.respondWith("hill_duel_lobby") { _, _ -> StubReply.Json(hdLobby(incoming = 1, nowMs = r.wallMs)) }
        val arrived = mutableListOf<String>()
        r.store.onInviteArrived = { arrived += it.matchId ?: "" }
        r.store.refreshDoor(force = true)
        assertFalse(r.store.doorOpen, "min 101 > build 100 이면 닫힘")
        r.store.loadLobby(users = true)
        assertEquals(1, r.store.lobby?.me?.incoming?.size, "서버 사실은 든다")
        assertTrue(r.store.visibleInvites.isEmpty(), "문이 닫혔는데 받은 신청이 보인다")
        assertFalse(r.store.hasIncomingInvite)
        assertEquals(emptyList(), arrived, "문이 닫혔는데 알림이 울렸다")
        // 닫힌 문에선 신청 · 수락을 보내지 않는다.
        r.store.challenge(HD_PEER)
        r.store.respond("eeeeeeee-0000-4000-8000-000000000000", accept = true)
        assertEquals(0, r.server.count("hill_duel_challenge"))
        assertEquals(0, r.server.count("hill_duel_respond"))

        // ★ 기준선: 같은 로비 · 문만 열리면(min 100 ≤ build 100) 보이고, 다음 로비에서 한 번 알린다.
        minBuild = 100
        r.store.refreshDoor(force = true)
        assertTrue(r.store.doorOpen)
        assertEquals(1, r.store.visibleInvites.size)
        r.store.loadLobby(users = false)
        assertEquals(1, arrived.size, "문이 열린 뒤 로비에서 한 번 알린다")
        r.store.loadLobby(users = false)
        assertEquals(1, arrived.size, "같은 신청은 한 번만")
        // 문이 다시 닫히면(서버가 문을 올림) 같은 로비 값에서도 다시 숨는다.
        minBuild = 101
        r.store.refreshDoor(force = true)
        assertFalse(r.store.doorOpen)
        assertTrue(r.store.visibleInvites.isEmpty())

        // build 를 모르면(머리글 없음) 닫힘.
        val unknown = hdRig(build = null)
        unknown.server.respondWith("hill_duel_android_min_build") { _, _ -> StubReply.Json("1") }
        unknown.store.refreshDoor(force = true)
        assertFalse(unknown.store.doorOpen, "build 를 모르는데 문이 열렸다")
        // 서버에 함수가 없으면(PGRST202) 닫힘.
        val missing = hdRig()
        missing.server.respondWith("hill_duel_android_min_build") { _, _ -> StubReply.missingFunction("hill_duel_android_min_build") }
        missing.store.doorOpen = true
        missing.store.refreshDoor(force = true)
        assertFalse(missing.store.doorOpen)
    }

    @Test
    fun rule5_clientBuildIsReadFromTheAppHeader() {
        assertEquals(142L, HillDuelStore.parseClientBuild("android/142"))
        assertEquals(7L, HillDuelStore.parseClientBuild("android/7"))
        assertNull(HillDuelStore.parseClientBuild(null))
        assertNull(HillDuelStore.parseClientBuild("android"))
        assertNull(HillDuelStore.parseClientBuild("android/x"))
    }

    // MARK: 규칙 6 — 판 상태 묻기는 한 번에 하나

    /** 없으면: 망이 멎으면 1초마다 조회가 쌓여 수십 개가 한꺼번에 돌아온다. */
    @Test
    fun rule6_onlyOneStateQueryInFlightAndALateAnswerDoesNotFreeTheNewOne() = runTest {
        val r = hdRig()
        r.server.respondWith("hill_duel_state") { _, _ ->
            StubReply.Delayed(8.0, StubReply.Json(hdAction(hdState(nowMs = r.wallMs, startMs = null, opReady = false))))
        }
        r.store.isWindowVisible = true
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = null, opReady = false)))
        settle()
        assertEquals(1, r.server.count("hill_duel_state"), "상대 준비를 기다리는 동안 state 를 묻는다")
        for (step in 1..2) {
            r.advance(1.0)
            advanceTimeBy(1_000)
            r.store.tick()
            runCurrent()
            assertEquals(1, r.server.count("hill_duel_state"), "${step}초: 앞 조회가 나가 있는데 또 물었다")
        }
        r.advance(1.1)
        advanceTimeBy(1_100)
        r.store.tick()
        runCurrent()
        assertEquals(2, r.server.count("hill_duel_state"), "3초 넘게 멎은 조회는 놓고 새로 묻는다")
        // 첫 조회의 늦은 답(가상 8초)이 둘째 조회(가상 3.1초에 나감 · 11.1초에 옴)의 자리를 풀지 않는다.
        advanceTimeBy(5_000)
        runCurrent()
        assertNotNull(r.store.statePollSentUptime, "늦게 온 옛 답이 지금 나가 있는 조회의 자리를 풀었다")
        advanceTimeBy(4_000)
        runCurrent()
        assertNull(r.store.statePollSentUptime)

        // ★ 기준선: 답이 곧바로 오면 같은 걸음에서 1초마다 묻는다(3초에 4번).
        val quick = hdRig()
        quick.server.respondWith("hill_duel_state") { _, _ ->
            StubReply.Json(hdAction(hdState(nowMs = quick.wallMs, startMs = null, opReady = false)))
        }
        quick.store.isWindowVisible = true
        quick.store.applyState(hdDecodeState(hdState(nowMs = quick.wallMs, startMs = null, opReady = false)))
        settle()
        repeat(3) {
            quick.advance(1.0)
            quick.store.tick()
            settle()
        }
        assertEquals(4, quick.server.count("hill_duel_state"))
    }

    // MARK: 규칙 7 — 새 판 시작 때 앞 판 페달 내림

    @Test
    fun rule7_aNewMatchReleasesThePreviousMatchPedals() = runTest {
        val r = hdRig()
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = r.wallMs + 3_000)))
        r.store.pedal(gas = true, down = true)
        r.store.pedal(gas = false, down = true)
        val first = assertNotNull(r.store.game)
        assertTrue(r.store.gasHeld && r.store.brakeHeld && first.gasHeld)
        // ★ 기준선: 같은 판의 새 state 는 페달을 그대로 둔다.
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = r.wallMs + 3_000, meSeq = 2)))
        assertTrue(r.store.gasHeld && first.gasHeld)
        // 다른 판(새 id)이 서면 — 앞 판에서 누르던 손가락이 새 판 출발에 실리지 않는다.
        val other = "dddddddd-0000-4000-8000-0000000000d2"
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = r.wallMs + 3_000, matchID = other)))
        assertEquals(other, r.store.match?.id)
        val second = assertNotNull(r.store.game)
        assertNotSame(first, second, "새 판은 새 엔진")
        assertFalse(r.store.gasHeld || r.store.brakeHeld, "앞 판 페달이 새 판에 남았다")
        assertFalse(second.gasHeld, "새 엔진이 앞 판 가속을 물려받았다")
        r.advance(4.0)
        r.store.catchUpEngine(r.up)
        assertEquals(0, second.score, "누르지 않은 새 판이 저절로 달렸다")
    }

    // MARK: 규칙 8 — 로그인 토큰이 바뀌면 방송 채널 토큰도

    @Test
    fun rule8_aRefreshedLoginTokenIsPushedToTheOpenFrameChannelOnce() = runTest {
        val r = hdRig()
        val spy = HdSpyChannel()
        r.store.makeFrameChannel = { spy }
        r.server.respondWith("hill_duel_report") { body, _ ->
            StubReply.Json(hdAction(hdState(nowMs = r.wallMs, startMs = r.wallMs - 1_000, meSeq = body.hdLong("p_seq") ?: 0, frames = true)))
        }
        r.store.isWindowVisible = true
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = r.wallMs - 1_000, frames = true)))
        settle()
        assertEquals(listOf("access-token"), spy.connectTokens)
        r.store.receiveFrameEvent(HillDuelFrameChannelEvent.Transport(com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent.Joined))
        r.advance(0.25)
        r.store.tick()
        settle()
        assertTrue(spy.sent >= 1, "붙은 채널로 프레임을 보낸다")
        assertEquals(emptyList(), spy.pushedTokens, "★ 기준선: 토큰이 그대로면 밀지 않는다")
        r.host.session = SupabaseSession("access-token-2", null, HD_ME)
        r.advance(0.25)
        r.store.tick()
        settle()
        assertEquals(listOf("access-token-2"), spy.pushedTokens, "바뀐 토큰을 열린 채널에 밀어야 한다")
        assertEquals("access-token-2", r.store.frameAccessToken)
        r.advance(0.25)
        r.store.tick()
        settle()
        assertEquals(1, spy.pushedTokens.size, "같은 토큰을 또 밀었다")
    }

    // MARK: 규칙 9 — 유령(스토어 몫: 순서 늦은 프레임 버림 · 1초 흐림)

    @Test
    fun rule9_ghostDropsLateFramesAndGoesStaleAfterOneSecond() = runTest {
        val r = hdRig()
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = r.wallMs - 5_000)))
        fun frame(seq: Int, tick: Int, d: Int) = HillDuelFrameChannelEvent.Frame(HillDuelFrame(seq, tick, tick * 10L, 0, 0, d, HillGame.DuelStatus.running))
        r.store.receiveFrameEvent(frame(3, 600, 50))
        r.store.receiveFrameEvent(frame(2, 576, 48))
        assertEquals(3, r.store.ghost.latest?.seq, "순서 늦은 장이 들어왔다")
        assertEquals(1, r.store.ghost.samples.size)
        r.store.receiveFrameEvent(frame(4, 590, 49))
        assertEquals(3, r.store.ghost.latest?.seq, "걸음이 거꾸로인 장이 들어왔다")
        r.store.receiveFrameEvent(frame(5, 624, 52))
        assertEquals(52, r.store.snapshot(r.up).opponentDistance, "들어간 프레임은 상대 거리를 앞당긴다")
        r.advance(0.9)
        assertFalse(r.store.snapshot(r.up).ghostStale, "★ 기준선: 1초 안이면 흐리지 않다")
        r.advance(0.2)
        val shot = r.store.snapshot(r.up)
        assertTrue(shot.hasGhost && shot.ghostStale, "1초 넘게 안 오면 흐리게")
        r.store.receiveFrameEvent(frame(6, 648, 54))
        assertFalse(r.store.snapshot(r.up).ghostStale, "다시 오면 풀린다")
        // 끝난 판에는 넣지 않는다(표시 전용 — 결과 카드 뒤 유령이 움직이지 않게).
        r.store.applyState(
            hdDecodeState(hdState(status = "finished", nowMs = r.wallMs, startMs = r.wallMs - 5_000, meSeq = 9, result = "draw", reason = "time", finalMe = 0, finalOp = 54)),
        )
        r.store.receiveFrameEvent(frame(7, 672, 56))
        assertEquals(6, r.store.ghost.latest?.seq)
    }

    // MARK: 상대 끝(결승 · 커피 끝 · 3분) 뒤 방송 멎음은 끊김이 아니다 — 12-07 검토 F1(맥 24449481 · 42bf9774 · 아이폰 6e61f22a · 243f4edb 와 같은 뜻)

    private fun frameOf(seq: Int, tick: Int, distance: Int, status: HillGame.DuelStatus) =
        HillDuelFrameChannelEvent.Frame(HillDuelFrame(seq, tick, tick * 10L, 0, 0, distance, status))

    /**
     * 없으면: 상대가 결승 · 커피 끝을 내면 그쪽 방송은 끝난 뒤 1초만 오고 멎는다 — 아직 달리는 내 판에 유령이 0.2 로 흐려지고 '연결 확인 중'이
     * 뜬다. 끝난 상대는 끊김이 아니다: 흐리지 않고 마지막 자리에 서고, 상태는 칩(결승 · 커피 끝)이 말한다. 끝 장을 놓쳐 마지막 장이 '달림'이어도
     * 서버 state 의 상대 끝(goal_at · out_at)이 먼저다. ★ 기준선: 같은 흐름에 마지막 장이 달림이면 흐림 · 칩 없음.
     */
    @Test
    fun f1_opponentDoneIsNotStaleAndTheServerEndComesFirst() = runTest {
        for (status in listOf(HillGame.DuelStatus.finished, HillGame.DuelStatus.outOfCoffee)) {
            val r = hdRig()
            r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = r.wallMs - 60_000, opDist = 600)))
            // 끝 장(결승 · 커피 끝)까지 받고 1.5초 — 상대 앱은 끝난 뒤 1초만 보내고 멎었다.
            r.store.receiveFrameEvent(frameOf(1, 7_000, 601, HillGame.DuelStatus.running))
            r.store.receiveFrameEvent(frameOf(2, 7_024, 602, status))
            r.advance(1.5)
            r.store.advanceGhost(r.up)
            val done = r.store.snapshot(r.up)
            assertTrue(r.store.ghost.isStale(r.up), "$status: 유령 장부는 1초 넘게 멎었다(그래도 화면은 끊김이 아니어야 한다)")
            assertTrue(done.hasGhost && !done.ghostStale, "$status: 끝난 상대 유령이 흐리다 · '연결 확인 중' 자리")
            assertEquals(status, done.opponentStatus)
            assertEquals(if (status == HillGame.DuelStatus.finished) "결승" else "커피 끝", HillDuelNoticeText.ghostChip(done.opponentStatus), "칩 낱말")
            val pose = assertNotNull(r.store.ghost.pose())
            assertTrue(pose.status == status && pose.distance == 602, "$status: 유령이 마지막 장(끝 장)에 서지 않았다 — $pose")

            // ★ 기준선: 같은 시각 · 같은 흐름인데 마지막 장이 달림이면 끊김이다(흐림 · 칩 없음).
            val running = hdRig()
            running.store.applyState(hdDecodeState(hdState(nowMs = running.wallMs, startMs = running.wallMs - 60_000, opDist = 600)))
            running.store.receiveFrameEvent(frameOf(1, 7_000, 601, HillGame.DuelStatus.running))
            running.store.receiveFrameEvent(frameOf(2, 7_024, 602, HillGame.DuelStatus.running))
            running.advance(1.5)
            val cut = running.store.snapshot(running.up)
            assertTrue(cut.ghostStale && cut.opponentStatus == HillGame.DuelStatus.running, "기준선: 달림 장 뒤 1.5초 멎음은 끊김")
            assertNull(HillDuelNoticeText.ghostChip(cut.opponentStatus))

            // 서버 끝 표가 먼저: 끝 장을 놓쳐 마지막 장이 달림인데 state 가 상대 끝을 싣는다 → 끝 · 흐리지 않음.
            val goalMs = if (status == HillGame.DuelStatus.finished) running.wallMs - 1_000 else null
            val outMs = if (status == HillGame.DuelStatus.outOfCoffee) running.wallMs - 1_000 else null
            running.store.applyState(
                hdDecodeState(hdState(nowMs = running.wallMs, startMs = running.wallMs - 61_500, opDist = 620, opGoalMs = goalMs, opOutMs = outMs)),
            )
            val told = running.store.snapshot(running.up)
            assertTrue(told.opponentStatus == status && !told.ghostStale, "$status: 서버가 상대 끝을 실었는데 끊김으로 그린다 — $told")
        }
    }

    /**
     * 경계: 상대 결승 직후 **늦게 온 옛 장**(끝 장보다 앞 걸음의 '달림')은 버려져 상대를 '달림'으로 되돌리지 않는다. **늦게 온 옛 state**(같은 내 seq ·
     * 상대 끝 칸 없음)도 서버에 선 상대 결승 · 커피 끝을 지우지 않는다 — 끝 장을 놓친 판(마지막 장 '달림')에서 지우면 '연결 확인 중'이 다시 떴다.
     * ★ 기준선: 상대 끝을 알기 전 같은 멎음은 끊김이다.
     */
    @Test
    fun f1_opponentDoneSurvivesALateOldFrameAndALateOldState() = runTest {
        fun HdRig.state(seq: Long, goal: Boolean, out: Boolean = false) = hdDecodeState(
            hdState(
                nowMs = wallMs, startMs = HD_WALL0 * 1000 - 60_000, meSeq = seq, opDist = 990,
                opGoalMs = if (goal) wallMs - 500 else null, opOutMs = if (out) wallMs - 500 else null,
            ),
        )
        // (가) 늦게 온 옛 장: 끝 장까지 받고 1.5초 뒤, 그보다 앞 걸음의 '달림' 장이 늦게 닿는다.
        val r = hdRig()
        r.store.applyState(r.state(3, goal = false))
        r.store.receiveFrameEvent(frameOf(1, 7_000, 700, HillGame.DuelStatus.running))
        r.store.receiveFrameEvent(frameOf(3, 7_024, 702, HillGame.DuelStatus.finished))
        r.advance(1.5)
        r.store.receiveFrameEvent(frameOf(2, 7_012, 701, HillGame.DuelStatus.running))
        r.store.advanceGhost(r.up)
        val late = r.store.snapshot(r.up)
        assertTrue(r.store.ghost.latest?.status == HillGame.DuelStatus.finished && r.store.ghost.isStale(r.up), "늦게 온 옛 장이 최신 장 · 도착 시각을 바꿨다")
        assertTrue(late.opponentStatus == HillGame.DuelStatus.finished && !late.ghostStale, "늦게 온 옛 '달림' 장이 상대를 되돌려 끊김으로 그린다")
        assertEquals(702, r.store.ghost.pose()?.distance, "유령이 끝 장 자리를 떠났다")

        // (나) 늦게 온 옛 state: 끝 장을 놓친 판(마지막 장 '달림').
        val missed = hdRig()
        missed.store.applyState(missed.state(3, goal = false))
        missed.store.receiveFrameEvent(frameOf(1, 7_000, 700, HillGame.DuelStatus.running))
        missed.store.receiveFrameEvent(frameOf(2, 7_012, 701, HillGame.DuelStatus.running))
        missed.advance(1.5)
        val before = missed.store.snapshot(missed.up)
        assertTrue(before.ghostStale && before.opponentStatus == HillGame.DuelStatus.running, "★ 기준선: 상대 끝을 알기 전 1.5초 멎음은 끊김이다")
        missed.store.applyState(missed.state(4, goal = true)) // 보고 응답이 상대 결승을 싣는다
        assertFalse(missed.store.snapshot(missed.up).ghostStale)
        missed.store.applyState(missed.state(4, goal = false)) // 늦게 온 옛 state(같은 내 seq · 상대 끝 칸 없음)
        val after = missed.store.snapshot(missed.up)
        assertEquals(true, missed.store.match?.opponentGoal, "늦게 온 옛 state 가 서버에 선 상대 결승을 지웠다")
        assertTrue(after.opponentStatus == HillGame.DuelStatus.finished && !after.ghostStale, "늦게 온 옛 state 로 '연결 확인 중'이 다시 떴다")
        // 같은 판 안에서만 든다 — 새 판은 앞 판의 상대 끝을 들고 오지 않는다.
        missed.store.applyState(hdDecodeState(hdState(nowMs = missed.wallMs, startMs = missed.wallMs - 5_000, matchID = "dddddddd-0000-4000-8000-0000000000d2")))
        assertEquals(false, missed.store.match?.opponentGoal, "새 판이 앞 판의 상대 결승을 들고 왔다")

        // (다) 커피 끝도 같다(out_at — 결승과 다른 칸이라 따로 든다 · 12-07 안드로이드 검토: 이 칸만 빼도 세 기기 시험이 모두 초록이었다).
        val ranOut = hdRig()
        ranOut.store.applyState(ranOut.state(3, goal = false))
        ranOut.store.receiveFrameEvent(frameOf(1, 7_000, 700, HillGame.DuelStatus.running))
        ranOut.store.receiveFrameEvent(frameOf(2, 7_012, 701, HillGame.DuelStatus.running))
        ranOut.advance(1.5)
        assertTrue(ranOut.store.snapshot(ranOut.up).ghostStale, "★ 기준선: 상대 커피 끝을 알기 전 1.5초 멎음은 끊김이다")
        ranOut.store.applyState(ranOut.state(4, goal = false, out = true)) // 보고 응답이 상대 커피 끝을 싣는다
        assertFalse(ranOut.store.snapshot(ranOut.up).ghostStale)
        ranOut.store.applyState(ranOut.state(4, goal = false)) // 늦게 온 옛 state(같은 내 seq · 상대 끝 칸 없음)
        val outAfter = ranOut.store.snapshot(ranOut.up)
        assertEquals(true, ranOut.store.match?.opponentOut, "늦게 온 옛 state 가 서버에 선 상대 커피 끝을 지웠다")
        assertTrue(outAfter.opponentStatus == HillGame.DuelStatus.outOfCoffee && !outAfter.ghostStale, "늦게 온 옛 state 로 상대 커피 끝이 '연결 확인 중'이 됐다")
        ranOut.store.applyState(hdDecodeState(hdState(nowMs = ranOut.wallMs, startMs = ranOut.wallMs - 5_000, matchID = "dddddddd-0000-4000-8000-0000000000d2")))
        assertEquals(false, ranOut.store.match?.opponentOut, "새 판이 앞 판의 상대 커피 끝을 들고 왔다")
    }

    /**
     * 경계: 상대 커피 끝(서버 out_at)으로 방송이 멎은 것은 끊김이 아니지만, **내 쪽이 진짜로 끊기면**(보고가 연달아 실패) '연결 확인 중'은 선다 —
     * 유령은 흐리지 않고(상대 끝) 알림은 보고 실패(`connectionTrouble` → 판 그림 아래 알약)가 낸다. ★ 기준선: 보고 한 번 실패는 아직 띄우지 않는다.
     */
    @Test
    fun f1_afterTheOpponentRanOutTwoFailedReportsStillSayConnectionCheck() = runTest {
        val r = hdRig()
        val start = r.wallMs - 30_000
        r.server.respondWith("hill_duel_report") { _, _ -> StubReply.Json("""{"message": "boom"}""", 500) }
        r.store.isWindowVisible = true
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = start, meSeq = 5, opDist = 420, opOutMs = r.wallMs - 2_000)))
        r.store.receiveFrameEvent(frameOf(1, 3_000, 420, HillGame.DuelStatus.outOfCoffee))
        settle() // 판 루프 첫 걸음 — 첫 보고(실패)
        assertEquals(1, r.server.count("hill_duel_report"))
        assertFalse(r.store.reportInFlight)
        assertFalse(r.store.connectionTrouble, "★ 기준선: 한 번 실패는 아직 띄우지 않는다")
        r.advance(1.5)
        val quiet = r.store.snapshot(r.up)
        assertTrue(r.store.ghost.isStale(r.up))
        assertTrue(!quiet.ghostStale && quiet.opponentStatus == HillGame.DuelStatus.outOfCoffee, "상대 커피 끝 멎음은 끊김이 아니다")
        r.store.tick()
        settle()
        assertEquals(2, r.server.count("hill_duel_report"))
        val cut = r.store.snapshot(r.up)
        assertTrue(r.store.connectionTrouble, "내 보고가 두 번 연달아 실패했는데 '연결 확인 중'이 안 선다")
        assertTrue(!cut.ghostStale && cut.opponentStatus == HillGame.DuelStatus.outOfCoffee, "상대 커피 끝 유령은 흐리지 않는다(알림은 보고 실패가 낸다)")
    }

    /** 경계 — 판 끝: 3분이 되면 상대 앱도 끝나 1초 방송하고 멎는다. 판정이 닫힐 때까지(끝 + 3초 유예 + 정산) 유령을 흐리지 않는다. ★ 기준선: 3분 전(2:58) 같은 멎음은 끊김. */
    @Test
    fun f1_silenceAfterTheThreeMinutesIsNotStale() = runTest {
        val r = hdRig()
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = r.wallMs - 177_000, opDist = 640)))
        fun catchUp() = repeat(120) { r.store.catchUpEngine(r.up) }
        fun frame(seq: Int, seconds: Double): HillDuelFrameChannelEvent.Frame {
            val tick = (seconds * HillGame.stepsPerSecond).toInt()
            return frameOf(seq, tick, 640, HillGame.DuelStatus.running)
        }
        r.store.receiveFrameEvent(frame(1, 177.0))
        r.advance(1.5) // 178.5초
        catchUp()
        assertTrue(r.store.snapshot(r.up).ghostStale, "★ 기준선: 3분 전 1.5초 멎음은 끊김이다")
        // 상대는 180초에 끝나 1초 더 보내고(181초까지) 멎는다.
        val startUp = assertNotNull(r.store.startUptime)
        var seq = 1
        var t = 179.0
        while (t <= 181.0) {
            r.advance(t - (r.up - startUp))
            seq += 1
            r.store.receiveFrameEvent(frame(seq, min(t, 180.0)))
            t += 0.5
        }
        r.advance(1.5) // 182.5초 — 마지막 장 1.5초 뒤
        catchUp()
        val shot = r.store.snapshot(r.up)
        assertTrue(r.store.ghost.isStale(r.up) && r.store.game?.endReason != null && shot.waitingForResult)
        assertTrue(shot.screen == HillDuelScreen.playing && !shot.ghostStale, "3분 끝 뒤 판정을 기다리는데 유령을 흐린다")
    }

    // MARK: G1 — 결과 카드가 뜨면 뒤의 판 그림 · 남은 시간이 멈춘다(12-07 결정 · 세 기기)

    /**
     * 없으면: 끝난 판 화면이 결과 카드 · 받은 신청 초읽기로 다시 그려질 때마다 엔진 · 유령을 지금으로 밀어 — 결과 카드 뒤에서 차가 굴러가고
     * 남은 시간이 줄고, 끝 무렵 멎은 유령이 1초 뒤 흐려졌다. 끝난 것을 본 순간에 멈춘다(엔진을 더 돌리지 않음).
     * ★ 기준선: 같은 판이 끝나기 전에는 같은 시각 흐름에 엔진 · 남은 시간 · 유령 머리가 간다.
     */
    @Test
    fun g1_aFinishedMatchFreezesTheEngineTheGhostAndTheClock() = runTest {
        val r = hdRig()
        val start = r.wallMs - 2_000
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = start, meSeq = 3)))
        r.store.pedal(gas = true, down = true)
        repeat(3) { r.store.catchUpEngine(r.up) }
        val game = assertNotNull(r.store.game)
        // ★ 기준선: 판 중 1초 — 엔진 · 남은 시간이 간다.
        val liveTick = game.tick
        val liveClock = assertNotNull(r.store.snapshot(r.up).remainingSeconds)
        r.advance(1.0)
        r.store.catchUpEngine(r.up)
        assertEquals(liveTick + HillGame.stepsPerSecond, game.tick, "기준선: 판 중 1초에 120걸음")
        assertEquals(liveClock - 1, r.store.snapshot(r.up).remainingSeconds, "기준선: 판 중 1초에 남은 시간 1초 줄어듦")
        // 상대 방송 두 장 — 머리는 첫 장에 선다(250ms 늦춤).
        r.store.receiveFrameEvent(frameOf(1, 300, 20, HillGame.DuelStatus.running))
        r.store.receiveFrameEvent(frameOf(2, 324, 21, HillGame.DuelStatus.running))
        r.store.advanceGhost(r.up)
        val headAtEnd = assertNotNull(r.store.ghost.playhead)
        assertTrue(headAtEnd < 324.0, "기준선: 머리가 최신 장 앞에 있어야 멈춤을 잴 수 있다 — $headAtEnd")

        // 서버가 판을 닫는다(상대 기권) — 결과 카드가 뜬다.
        r.store.applyState(
            hdDecodeState(
                hdState(
                    status = "finished", nowMs = r.wallMs, startMs = start, meSeq = 4, meDist = 12, opDist = 21,
                    result = "challenger_win", winner = HD_ME, reason = "resign", finalMe = 12, finalOp = 21,
                ),
            ),
        )
        val tickAtEnd = game.tick
        val shotAtEnd = r.store.snapshot(r.up)
        assertEquals(HillDuelScreen.finished, shotAtEnd.screen)
        assertFalse(shotAtEnd.ghostStale, "끝난 순간 유령은 막 왔다")
        r.advance(5.0)
        repeat(5) {
            r.store.catchUpEngine(r.up)
            r.store.advanceGhost(r.up)
        }
        r.store.pedal(gas = true, down = false) // 손을 떼는 것도 엔진을 밀지 않는다
        val later = r.store.snapshot(r.up)
        assertEquals(tickAtEnd, game.tick, "결과 카드 뒤에서 엔진이 더 굴렀다")
        assertEquals(shotAtEnd.remainingSeconds, later.remainingSeconds, "결과 카드 뒤 남은 시간이 줄었다")
        assertEquals(headAtEnd, r.store.ghost.playhead, "결과 카드 뒤 유령이 더 갔다")
        assertFalse(later.ghostStale, "결과 카드 뒤 멈춘 유령이 5초 뒤 흐려졌다(끊김으로 그린다)")
        assertTrue(r.store.ghost.isStale(r.up), "기준선: 유령 장부 자체는 5초 멎었다")
    }

    /**
     * G1 경계(12-07 안드로이드 검토) — 끝나기 **전에** 멎어 흐렸던 유령(상대 연결이 끊겨 15초 뒤 닫힌 판)도 결과 카드 뒤에선 흐리지 않는다.
     * 없으면: 안드로이드는 끝난 순간의 흐림을 굳혀 결과 카드 뒤 유령이 흐린 채 남았다 — 맥 9c0a5c82 · 아이폰 Swift 코어는 끝난 판 한 장을
     * 흐리지 않는다(`shot.ghostStale = false` — 방송은 이 앱이 닫았다). 화면 기준 아이폰과 같은 뜻으로.
     * ★ 기준선: 같은 멎음이 판 중에는 흐림이다(끊김).
     */
    @Test
    fun g1_aGhostDimmedBeforeTheEndIsNotDimmedBehindTheResult() = runTest {
        val r = hdRig()
        val start = r.wallMs - 20_000
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = start, meSeq = 9)))
        repeat(20) { r.store.catchUpEngine(r.up) }
        r.store.receiveFrameEvent(frameOf(1, 2_400, 90, HillGame.DuelStatus.running))
        r.advance(2.0) // 상대 방송이 2초 멎었다(연결 끊김)
        r.store.catchUpEngine(r.up)
        r.store.advanceGhost(r.up)
        val live = r.store.snapshot(r.up)
        assertTrue(live.screen == HillDuelScreen.playing && live.hasGhost && live.ghostStale, "★ 기준선: 판 중 2초 멎음은 끊김(흐림) — $live")

        // 서버가 판을 닫는다(상대 연결 끊김 — 내 승). 결과 카드가 뜬다.
        r.store.applyState(
            hdDecodeState(
                hdState(
                    status = "finished", nowMs = r.wallMs, startMs = start, meSeq = 10, meDist = 120, opDist = 90,
                    result = "challenger_win", winner = HD_ME, reason = "disconnect", finalMe = 120, finalOp = 90,
                ),
            ),
        )
        val atEnd = r.store.snapshot(r.up)
        assertEquals(HillDuelScreen.finished, atEnd.screen)
        assertTrue(r.store.ghost.isStale(r.up), "기준선: 유령 장부 자체는 멎어 있다")
        assertFalse(atEnd.ghostStale, "끝나기 전에 흐렸던 유령이 결과 카드 뒤에서도 흐리다(아이폰 · 맥은 끝난 판 유령을 흐리지 않는다)")
        r.advance(5.0)
        assertFalse(r.store.snapshot(r.up).ghostStale, "결과 카드 뒤 유령이 5초 뒤 흐려졌다")
    }

    // MARK: G2 — 출발 30초가 지난 판에서 앱을 다시 켜면 다시 켠 자리에서 끝난다(12-07 결정)

    /** 다시 켠 앱 — 서버 장부가 보고를 적어 돌려준다(커피 끝이면 out_at). 판은 안 닫는다. */
    private fun TestScope.restartRig(startAgoMs: Double, meSeq: Long, meDist: Int, meOutAtAgoMs: Double? = null): HdRig {
        val r = hdRig()
        val start = r.wallMs - startAgoMs
        var seq = meSeq
        var outAt: Double? = meOutAtAgoMs?.let { r.wallMs - it }
        r.server.respondWith("hill_duel_report") { body, _ ->
            seq = max(seq, body.hdLong("p_seq") ?: 0)
            if (body.hdBool("p_out") == true && outAt == null) outAt = r.wallMs
            StubReply.Json(hdAction(hdState(nowMs = r.wallMs, startMs = start, meSeq = seq, meDist = meDist, meOutMs = outAt)))
        }
        r.server.respondWith("hill_duel_state") { _, _ ->
            StubReply.Json(hdAction(hdState(nowMs = r.wallMs, startMs = start, meSeq = seq, meDist = meDist, meOutMs = outAt)))
        }
        r.store.isWindowVisible = true
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = start, meSeq = meSeq, meDist = meDist, meOutMs = outAt)))
        return r
    }

    /** 판 루프를 [seconds] 돌린다(0.05초 걸음 — 걸음마다 엔진은 2초까지 따라잡는다). */
    private fun TestScope.runLoop(r: HdRig, seconds: Double) {
        var t = 0.0
        while (t < seconds) {
            r.store.tick()
            settle()
            r.advance(0.05)
            t += 0.05
        }
    }

    /**
     * 없으면: 출발 30초 뒤에 앱을 다시 켜면 새 엔진(출발선부터 · 손 뗌 — 이어 붙일 수 없다)은 따라잡는 사이 커피가 떨어져 판이 다시 켠 자리
     * (서버 거리 그대로)에서 끝나는데, 끝 · 결과 문구가 '커피가 떨어졌어요'라 사용자는 왜 멈췄는지 모른다. 규칙은 그대로(보고는 서버 거리 · `p_out`)
     * 두고 문구만 다시 켬을 말한다. ★ 기준선 셋 — 다시 켬 표시가 서도 다시 켠 자리에서 끝나지 않은 판은 커피 끝 그대로:
     * (가) 처음부터 이 앱이 돈 판이 손 떼고 40초 · (나) 출발 10초에 다시 켜 이어 달리다 떨어진 커피 · (다) 다시 켜기 전에 서버에 이미 커피 끝이 적힌 판.
     */
    @Test
    fun g2_restartAfterThirtySecondsEndsTheRunWhereItRestarted() = runTest {
        // (본) 출발 40초 뒤 다시 켠 앱 — 서버엔 내 보고 7번 · 120 m.
        val r = restartRig(startAgoMs = 40_000.0, meSeq = 7, meDist = 120)
        assertTrue(r.store.resumedRun, "서버에 내 보고(7번)가 있는데 이 앱은 아직 안 냈다 — 다시 켬 표시")
        runLoop(r, 1.5)
        val game = assertNotNull(r.store.game)
        assertEquals(HillGame.EndReason.outOfCoffee, game.endReason, "손 뗀 새 엔진은 출발 30초에 커피가 떨어진다")
        assertTrue(r.store.stoppedByRestart, "다시 켠 자리까지 따라잡는 사이 커피가 떨어졌는데 다시 켠 자리 끝으로 안 본다")
        val shot = r.store.snapshot(r.up)
        assertTrue(shot.screen == HillDuelScreen.playing && shot.waitingForResult && shot.stoppedByRestart, "판정 기다림 · 다시 켬 끝 — $shot")
        assertEquals(120, shot.myDistance, "다시 켠 판의 거리는 서버 거리 그대로")
        val reports = r.server.bodies("hill_duel_report")
        assertEquals(8L, reports.first().hdLong("p_seq"), "다시 켜면 me.seq + 1 부터")
        val out = reports.filter { it.hdBool("p_out") == true }
        assertEquals(1, out.size, "커피 끝은 p_out 한 번 — 규칙은 그대로")
        assertEquals(120L, out.single().hdLong("p_dist_m"), "다시 켠 자리(서버 거리 그대로)에서 굳는다")
        assertEquals(true, r.store.match?.myServerOut)
        assertEquals(HillDuelNoticeText.restartStopped, HillDuelNoticeText.reasonText(HillDuelEndReason.fuel, won = false, stoppedByRestart = true))
        // 판이 닫혀도(결과) 표시는 남는다 — 결과 카드가 같은 문구를 쓴다.
        r.store.applyState(
            hdDecodeState(
                hdState(
                    status = "finished", nowMs = r.wallMs, startMs = r.wallMs - 41_500, meSeq = 9, meDist = 120, meOutMs = r.wallMs - 1_000,
                    result = "challenger_win", winner = HD_PEER, reason = "fuel", finalMe = 120, finalOp = 300,
                ),
            ),
        )
        assertTrue(r.store.snapshot(r.up).stoppedByRestart)

        // ★ (가) 다시 켜지 않은 판: 준비 전(내 보고 0)에 엔진을 짓고 처음부터 이 앱이 돈다 — 손 떼고 40초면 30초에 커피 끝(다시 켬 아님).
        val fresh = hdRig()
        fresh.store.applyState(hdDecodeState(hdState(nowMs = fresh.wallMs, startMs = null, meReady = false, opReady = false, meSeq = 0)))
        assertFalse(fresh.store.resumedRun, "기준선: 내 보고가 없을 때 지은 엔진은 다시 켬이 아니다")
        fresh.store.applyState(hdDecodeState(hdState(nowMs = fresh.wallMs, startMs = fresh.wallMs, meSeq = 1)))
        repeat(40 * 20) {
            fresh.advance(0.05)
            fresh.store.catchUpEngine(fresh.up)
        }
        assertEquals(HillGame.EndReason.outOfCoffee, fresh.store.game?.endReason)
        assertFalse(fresh.store.stoppedByRestart, "기준선 (가): 처음부터 돈 판의 커피 끝을 다시 켬으로 본다")
        assertFalse(fresh.store.snapshot(fresh.up).stoppedByRestart)

        // ★ (나) 출발 10초에 다시 켠 앱: 다시 켠 자리에서는 아직 달린다 — 그 뒤 손 뗀 채 30초에 떨어진 커피는 여느 커피 끝.
        val early = restartRig(startAgoMs = 10_000.0, meSeq = 3, meDist = 40)
        assertTrue(early.store.resumedRun)
        runLoop(early, 1.0)
        assertNull(early.store.game?.endReason, "기준선 (나): 출발 10초에 다시 켜면 아직 커피가 있다")
        runLoop(early, 21.0)
        assertEquals(HillGame.EndReason.outOfCoffee, early.store.game?.endReason)
        assertFalse(early.store.stoppedByRestart, "기준선 (나): 다시 켠 뒤 달리다 떨어진 커피를 다시 켠 자리 끝으로 본다")

        // ★ (다) 앞 앱이 이미 커피 끝을 낸 판을 다시 켰다(out_at 있음) — 다시 켬 표시가 서지 않는다(판은 앞 앱이 끝냈다).
        val alreadyOut = restartRig(startAgoMs = 40_000.0, meSeq = 9, meDist = 120, meOutAtAgoMs = 9_000.0)
        assertFalse(alreadyOut.store.resumedRun, "기준선 (다): 서버에 이미 굳은 내 판을 다시 켬으로 본다")
        runLoop(alreadyOut, 1.5)
        assertEquals(HillGame.EndReason.outOfCoffee, alreadyOut.store.game?.endReason)
        assertFalse(alreadyOut.store.stoppedByRestart)
        assertEquals(0, alreadyOut.server.bodies("hill_duel_report").count { it.hdBool("p_out") == true }, "이미 굳은 커피 끝을 또 보냈다")
    }

    // MARK: H3 — 남은 시간은 판 시계(서버 출발 + 제한 시간 · 서버 시계 보정)다(12-07 결정 · 세 기기)

    /** 엔진이 스스로 센 남은 초(지난 셈 — 엔진이 서면 같이 선다). 기준선 전용. */
    private fun engineClock(r: HdRig): Int? = r.store.game?.duelTicksLeft?.let { ceil(it.toDouble() / HillGame.stepsPerSecond).toInt() }

    /**
     * 없으면: 남은 시간이 엔진 걸음이라 내 판이 먼저 끝나면(커피 끝 · 결승 · 다시 켠 자리) 상대가 아직 달리는데 시계가 선다(손 뗀 엔진은 30초에 커피 끝 →
     * '2:30' 에 굳음) · 다른 기기 판(엔진 없음)은 판 내내 '3:00'. 판 시계는 상대가 달리는 동안 실제 남은 시간을 센다.
     * ★ 기준선: 같은 판 · 같은 시각에 엔진이 센 남은 초는 150 에 서 있다(이 장면이 결함을 잰다).
     */
    @Test
    fun h3_theClockIsTheMatchClockAfterMyRunEndsAndWithoutAnEngine() = runTest {
        // (가) 처음부터 이 앱이 돈 판 — 손 떼고 40초(커피는 30초에 떨어졌다), 상대는 달린다.
        val r = hdRig()
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = null, meReady = false, opReady = false, meSeq = 0)))
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = r.wallMs, meSeq = 1)))
        repeat(40 * 20) {
            r.advance(0.05)
            r.store.catchUpEngine(r.up)
        }
        assertEquals(HillGame.EndReason.outOfCoffee, r.store.game?.endReason)
        assertFalse(r.store.resumedRun || r.store.stoppedByRestart)
        assertEquals(150, engineClock(r), "★ 기준선: 엔진이 센 남은 초는 커피 끝(30초)에 선다")
        assertEquals(140, r.store.snapshot(r.up).remainingSeconds, "내 판이 먼저 끝났는데 남은 시간이 판 시계(출발 40초 뒤 = 2:20)가 아니다")
        r.advance(10.0)
        r.store.catchUpEngine(r.up)
        assertEquals(150, engineClock(r))
        assertEquals(130, r.store.snapshot(r.up).remainingSeconds, "상대가 달리는 동안 남은 시간이 안 흐른다")

        // (나) 출발 40초 뒤 다시 켠 앱 — 다시 켠 자리에서 끝난 판도 시계는 흐른다.
        val revived = restartRig(startAgoMs = 40_000.0, meSeq = 7, meDist = 120)
        runLoop(revived, 1.5)
        assertTrue(revived.store.stoppedByRestart)
        assertEquals(150, engineClock(revived), "★ 기준선: 다시 켠 엔진은 30초 자리에 섰다")
        assertEquals(139, revived.store.snapshot(revived.up).remainingSeconds, "다시 켠 판의 남은 시간이 판 시계(출발 41.5초 뒤 = 2:19)가 아니다")

        // (다) 다른 기기가 두는 판(이 기기엔 엔진이 없다) — 판 내내 3:00 이 아니라 판 시계.
        val watcher = hdRig()
        watcher.store.applyState(hdDecodeState(hdState(nowMs = watcher.wallMs, startMs = watcher.wallMs - 50_000, myDevice = "other")))
        assertNull(watcher.store.game, "기준선: 다른 기기 판엔 엔진이 없다")
        assertEquals(130, watcher.store.snapshot(watcher.up).remainingSeconds)
        watcher.advance(10.0)
        assertEquals(120, watcher.store.snapshot(watcher.up).remainingSeconds, "다른 기기 판의 남은 시간이 안 흐른다")

        // ★ 기준선: 출발 전(3-2-1)은 제한 시간 그대로.
        val countdown = hdRig()
        countdown.store.applyState(hdDecodeState(hdState(nowMs = countdown.wallMs, startMs = countdown.wallMs + 2_500)))
        assertEquals(180, countdown.store.snapshot(countdown.up).remainingSeconds)
    }

    /**
     * 결과 카드가 뜨면 남은 시간은 멈추되(G1) 그 값은 **판이 끝난 시각의 판 시계**다 — 3분 끝으로 닫힌 판은 0:00, 결승으로 닫힌 판은 그 순간의 남은 시간.
     * 없으면: 내 커피가 30초에 떨어진 뒤 3분 끝으로 닫힌 판의 결과 카드 뒤 시계가 '2:30'(엔진이 선 자리)이었다.
     * ★ 기준선: 같은 판 엔진이 센 남은 초는 150.
     */
    @Test
    fun h3_aFinishedMatchFreezesAtTheMatchClockOfItsEnd() = runTest {
        val r = hdRig()
        val start = r.wallMs
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = null, meReady = false, opReady = false, meSeq = 0)))
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = start, meSeq = 1)))
        repeat(60 * 20) {
            r.advance(0.05)
            r.store.catchUpEngine(r.up)
        }
        r.advance(124.0) // 출발 184초 — 3분 + 유예 3초 뒤 정산
        r.store.catchUpEngine(r.up)
        r.store.applyState(
            hdDecodeState(
                hdState(
                    status = "finished", nowMs = r.wallMs, startMs = start, meSeq = 9, meDist = 120, meOutMs = start + 30_000, opDist = 640,
                    result = "opponent_win", winner = HD_PEER, reason = "time", finalMe = 120, finalOp = 640,
                ),
            ),
        )
        assertEquals(150, engineClock(r), "★ 기준선: 엔진은 커피 끝(30초)에 섰다")
        val atEnd = r.store.snapshot(r.up)
        assertEquals(HillDuelScreen.finished, atEnd.screen)
        assertEquals(0, atEnd.remainingSeconds, "3분 끝으로 닫힌 판의 결과 뒤 남은 시간이 0:00 이 아니다")
        r.advance(5.0)
        assertEquals(0, r.store.snapshot(r.up).remainingSeconds)

        // 결승으로 닫힌 판 — 서버가 닫은 순간(출발 97초 = 1:23)에 선다 · 결과가 늦게 와도 · 5초 뒤에도 그대로.
        val goal = hdRig()
        val goalStart = goal.wallMs - 97_000
        goal.store.applyState(hdDecodeState(hdState(nowMs = goal.wallMs, startMs = goalStart, meSeq = 30, meDist = 900)))
        goal.advance(2.0) // 결과가 2초 늦게 왔다(서버 finished_at 은 닫은 순간)
        goal.store.applyState(
            hdDecodeState(
                hdState(
                    status = "finished", nowMs = goalStart + 97_000, startMs = goalStart, meSeq = 31, meDist = 900, opDist = 1_000, opGoalMs = goalStart + 97_000,
                    result = "opponent_win", winner = HD_PEER, reason = "goal", finalMe = 900, finalOp = 1_000,
                ),
            ),
        )
        assertEquals(83, goal.store.snapshot(goal.up).remainingSeconds, "결승으로 닫힌 판의 남은 시간이 닫힌 순간의 판 시계가 아니다")
        goal.advance(5.0)
        assertEquals(83, goal.store.snapshot(goal.up).remainingSeconds, "결과 카드 뒤 남은 시간이 움직였다")
    }

    // MARK: H4 — 3분이 지나 판정을 기다리는 사이 다시 켠 앱은 '다시 켬'이 아니라 3분 끝(12-07 결정)

    /**
     * 없으면: 3분이 지난 뒤(판정 기다림) 앱을 다시 켜면 새 엔진이 따라잡는 사이 커피가 떨어져 끝 알약이 '앱을 다시 켜서 이 판은 여기서 멈췄어요'였다 —
     * 판은 다시 켬이 아니라 3분으로 끝났다. ★ 기준선: 같은 판을 3분 **전**(출발 178초)에 다시 켜면 다시 켬 그대로.
     */
    @Test
    fun h4_restartAfterTheThreeMinutesIsATimeUpNotARestartStop() = runTest {
        val late = restartRig(startAgoMs = 181_500.0, meSeq = 40, meDist = 640)
        assertTrue(late.store.resumedRun, "기준선: 서버에 내 보고가 있는데 이 앱은 아직 안 냈다 — 다시 켬 표시")
        runLoop(late, 1.5)
        assertEquals(HillGame.EndReason.outOfCoffee, late.store.game?.endReason, "기준선: 손 뗀 새 엔진은 따라잡는 사이 커피가 떨어진다")
        assertTrue(late.store.resumedAfterTimeUp, "3분 뒤 다시 켠 앱을 3분 끝으로 안 본다")
        assertFalse(late.store.stoppedByRestart, "3분 뒤 다시 켠 앱을 다시 켠 자리 끝으로 본다")
        val shot = late.store.snapshot(late.up)
        assertTrue(shot.screen == HillDuelScreen.playing && shot.waitingForResult && shot.resumedAfterTimeUp && !shot.stoppedByRestart, "판정 기다림 · 3분 끝 — $shot")
        assertEquals(0, shot.remainingSeconds, "3분 뒤 다시 켠 판의 남은 시간이 0:00 이 아니다")
        assertEquals(640, shot.myDistance, "거리는 서버 거리 그대로")

        // ★ 기준선: 3분 전에 다시 켠 앱(출발 178초) — 다시 켠 자리 끝(다시 켬 글).
        val early = restartRig(startAgoMs = 178_000.0, meSeq = 40, meDist = 640)
        runLoop(early, 1.5)
        assertTrue(early.store.stoppedByRestart, "기준선: 3분 전 다시 켠 앱은 다시 켠 자리 끝")
        assertFalse(early.store.resumedAfterTimeUp)
        assertFalse(early.store.snapshot(early.up).resumedAfterTimeUp)
        // 새 판은 표시를 들고 가지 않는다.
        late.store.applyState(hdDecodeState(hdState(nowMs = late.wallMs, startMs = late.wallMs - 5_000, matchID = "dddddddd-0000-4000-8000-0000000000d2")))
        assertFalse(late.store.resumedAfterTimeUp, "새 판이 앞 판의 3분 끝 표시를 들고 왔다")
    }

    // MARK: 12-07 세 기기 대조 검토 — H1 글 · H3 · H4 경계

    /**
     * H5 · H7(12-07 결정 — 앞 물결 H1 의 '판돈 없으면 남은 초만'을 바꿈): 받은 신청 카드 · 보낸 신청 줄의 둘째 줄은 같은 한 줄이다 —
     * '판돈 5루비 · 이기면 +5 · 42초 남음', 판돈 없는 신청은 다른 대결 게임과 같게 '판돈 없이 · 42초 남음'(H5), 보낸 신청도 아이폰 꼴
     * '판돈 3루비 · 이기면 +3 · 51초 남음'(H7 — 옛 안드로이드 '3루비 · 51초 남음'). 없으면: 판돈 없는 받은 신청이 '42초 남음'만이었다.
     * ★ 기준선: 판돈 있는 신청은 앞 물결과 같은 글.
     */
    @Test
    fun h5h7_inviteLinesCarryTheStakeWordsEvenWithoutAStake() {
        assertEquals("구름빵님의 신청", HillDuelNoticeText.incomingFrom("구름빵"))
        assertEquals("사용자님의 신청", HillDuelNoticeText.incomingFrom("  "), "이름이 비면 '사용자'")
        assertEquals("판돈 5루비 · 이기면 +5", HillDuelNoticeText.inviteStake(5), "★ 기준선: 판돈 있는 신청은 판돈 줄이 있다")
        assertEquals("판돈 없이", HillDuelNoticeText.inviteStake(0), "판돈 없는 신청의 판돈 글이 '판돈 없이'가 아니다(H5)")
        val now = 1_800_000_000_000.0
        assertEquals("판돈 5루비 · 이기면 +5 · 42초 남음", HillDuelNoticeText.inviteDetail(5, now + 41_200, now), "★ 기준선")
        assertEquals("판돈 없이 · 42초 남음", HillDuelNoticeText.inviteDetail(0, now + 41_200, now), "판돈 없는 받은 신청이 다른 대결 게임 꼴이 아니다(H5)")
        assertEquals("판돈 3루비 · 이기면 +3 · 51초 남음", HillDuelNoticeText.inviteDetail(3, now + 50_001, now), "보낸 신청 줄이 아이폰 꼴이 아니다(H7)")
        assertEquals("판돈 5루비 · 이기면 +5", HillDuelNoticeText.inviteDetail(5, null, now), "만료 시각을 모르면 판돈 글만")
        assertEquals("판돈 없이", HillDuelNoticeText.inviteDetail(0, null, now))
        assertEquals("판돈 없이 · 0초 남음", HillDuelNoticeText.inviteDetail(0, now - 3_000, now), "지난 신청은 0초(음수 아님)")
        assertEquals(0, HillDuelNoticeText.inviteDetail(0, now + 41_200, now).split("이기면").size - 1, "판돈 없는 신청에 '이기면 +0' 이 섰다")
    }

    /**
     * 없으면(H6 — 세 기기 대조 검토): 코어의 창 밖 신청 둘째 줄([HillDuelNoticeText.inviteSubtitle])이 옛 Swift 맥 배너 글('1:1 · 판돈 5루비' ·
     * '1:1 · 판돈 없이')에 머물러 Swift 코어(맥 7f6c30cf — 아이폰 받은 신청 카드 글에 게임 이름)와 뜻이 갈렸다. 글은 Swift 코어 시험
     * (`outsideInviteText` · 아이폰 `outgoingRowText`)과 같은 값으로 잰다. ★ 기준선: 판돈 있는 신청의 둘째 줄 = 신청 줄 판돈 글.
     */
    @Test
    fun h6_outsideInviteTextMatchesTheSwiftCore() {
        assertEquals("구름빵님의 1:1 언덕 드라이브 신청", HillDuelNoticeText.inviteTitle("구름빵"))
        assertEquals("사용자님의 1:1 언덕 드라이브 신청", HillDuelNoticeText.inviteTitle(" "), "이름이 비면 '사용자'")
        assertEquals("판돈 5루비 · 이기면 +5", HillDuelNoticeText.inviteSubtitle(5), "★ 기준선: 판돈 있는 신청의 둘째 줄")
        assertEquals("판돈 없이", HillDuelNoticeText.inviteSubtitle(0), "판돈 없는 창 밖 신청 둘째 줄이 '판돈 없이'가 아니다")
        assertEquals(HillDuelNoticeText.inviteStake(3), HillDuelNoticeText.inviteSubtitle(3), "창 밖 둘째 줄과 신청 줄 판돈 글이 갈렸다")
    }

    /**
     * H3 경계(서버 시계 보정): 기기 시계가 서버보다 크게 앞서거나(−1일) 뒤져도(+2시간) 남은 시간은 **서버** 출발 시각 + 3분이다 — 보정이 빠지면 2:20 이
     * 아니라 0:00(기기가 앞섬) · 3:00(기기가 뒤짐)이 선다. 끝난 판은 서버 시각끼리(`finished_at − start_at`)라 기기 시계와 무관하다.
     * 앱의 실제 길(state 조회 → 서버 지금 재기 → 판 들이기)로 잰다. ★ 기준선: 어긋남 0 도 같은 값.
     */
    @Test
    fun h3_theMatchClockFollowsTheServerClockWhateverTheDeviceClockSays() = runTest {
        for ((label, skewMs) in listOf("어긋남 0(기준선)" to 0.0, "기기가 2시간 늦음" to 7_200_000.0, "기기가 하루 빠름" to -86_400_000.0)) {
            val r = hdRig()
            var serverStart = 0.0
            var finished = false
            r.server.respondWith("hill_duel_state") { _, _ ->
                val serverNow = r.wallMs + skewMs
                if (serverStart == 0.0) serverStart = serverNow - 40_000
                StubReply.Json(
                    hdAction(
                        if (!finished) hdState(nowMs = serverNow, startMs = serverStart, meSeq = 6, meDist = 120, opDist = 300)
                        else hdState(
                            status = "finished", nowMs = serverStart + 70_400, startMs = serverStart, meSeq = 9, meDist = 300, opDist = 1_000,
                            opGoalMs = serverStart + 70_400, result = "opponent_win", winner = HD_PEER, reason = "goal", finalMe = 300, finalOp = 1_000,
                        ),
                    ),
                )
            }
            r.store.refreshState(HD_MATCH)
            assertEquals(140, r.store.snapshot(r.up).remainingSeconds, "$label: 남은 시간이 서버 출발 40초 뒤(2:20)가 아니다")
            r.advance(10.0)
            assertEquals(130, r.store.snapshot(r.up).remainingSeconds, "$label: 10초 뒤 2:10 이 아니다")
            r.advance(25.0) // 출발 75초 — 상대는 70.4초에 결승, 결과는 늦게 닿는다
            finished = true
            r.store.refreshState(HD_MATCH)
            assertEquals(HillDuelScreen.finished, r.store.snapshot(r.up).screen, "$label: 기준선 — 끝난 판")
            assertEquals(110, r.store.snapshot(r.up).remainingSeconds, "$label: 끝난 판이 서버가 닫은 순간(출발 70.4초 = 1:50)의 판 시계가 아니다")
        }
    }

    /**
     * 없으면(H3 · H4 경계 — 세 기기 대조): 판 시계가 3분을 넘었는데 엔진이 아직 따라잡는 중이면(엔진은 한 번에 2초씩만 따라잡는다) 남은 시간은 0:00 인데
     * 판정 알약이 없었다 — (가) 3분 뒤 다시 켠 앱의 첫 장 · (나) 2:50 에 뒤로 가 엔진을 먹이지 못하다 3:05 에 돌아온 앱의 첫 장. 맥 · 아이폰(Swift
     * `clockEnded`)은 첫 장부터 판정 기다림이다. ★ 기준선: 같은 판 엔진은 아직 안 끝났고 · 3분 전(2:50)에 돌아온 장은 판정 기다림이 아니다.
     */
    @Test
    fun h3h4_pastThreeMinutesIsWaitingEvenBeforeTheEngineCatchesUp() = runTest {
        val late = restartRig(startAgoMs = 181_000.0, meSeq = 40, meDist = 640)
        val first = late.store.snapshot(late.up)
        assertNull(late.store.game?.endReason, "★ 기준선: 첫 장은 엔진이 따라잡기 전이다")
        assertEquals(0, first.remainingSeconds)
        assertTrue(first.screen == HillDuelScreen.playing && first.waitingForResult, "3분 뒤 다시 켠 앱의 첫 장이 판정 기다림이 아니다 — $first")
        assertEquals(HillGame.DuelStatus.running, first.myStatus, "기준선: 알약 글은 3분 끝 갈래(달림)")

        val r = hdRig()
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = null, meReady = false, opReady = false, meSeq = 0)))
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = r.wallMs, meSeq = 1)))
        repeat(10 * 20) {
            r.advance(0.05)
            r.store.catchUpEngine(r.up)
        }
        assertNull(r.store.game?.endReason, "기준선: 출발 10초 — 엔진은 달린다")
        r.advance(160.0) // 출발 170초 — 뒤에 있어 엔진을 못 먹였다
        val before = r.store.snapshot(r.up)
        assertEquals(10, before.remainingSeconds)
        assertFalse(before.waitingForResult, "★ 기준선: 3분 전(2:50)에 돌아온 장은 판정 기다림이 아니다")
        r.advance(15.0) // 출발 185초
        val back = r.store.snapshot(r.up)
        assertNull(r.store.game?.endReason, "기준선: 엔진은 아직 출발 10초 자리")
        assertEquals(0, back.remainingSeconds)
        assertTrue(back.screen == HillDuelScreen.playing && back.waitingForResult, "3분 뒤에 돌아온 앱의 첫 장이 판정 기다림이 아니다 — $back")
        assertFalse(back.resumedAfterTimeUp || back.stoppedByRestart, "돌아온 앱은 다시 켬이 아니다")
    }

    // MARK: 안드로이드 생명주기 — ON_PAUSE · ON_STOP · 돌아옴

    /** 없으면: ON_PAUSE 에 눌린 가속이 굳어 뒤에서 차가 혼자 달린다 · 앱을 쓸어 올려 죽이면 서버가 마지막 거리를 모른다. */
    @Test
    fun lifecycle_pauseReleasesPedalsAndFlushesAReportNow() = runTest {
        val r = hdRig()
        val start = r.wallMs - 1_000
        r.server.respondWith("hill_duel_report") { body, _ ->
            StubReply.Json(hdAction(hdState(nowMs = r.wallMs, startMs = start, meSeq = body.hdLong("p_seq") ?: 0)))
        }
        r.server.respondWith("hill_duel_state") { _, _ -> StubReply.Json(hdAction(hdState(nowMs = r.wallMs, startMs = start, meSeq = 1))) }
        r.server.respondWith("hill_duel_lobby") { _, _ -> StubReply.Json(hdLobby(nowMs = r.wallMs)) }
        r.store.isWindowVisible = true
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = start)))
        settle()
        r.store.pedal(gas = true, down = true)
        val game = assertNotNull(r.store.game)
        assertTrue(game.gasHeld)
        r.advance(0.3)
        val before = r.server.count("hill_duel_report")
        r.store.sceneWillResignActive()
        settle()
        assertFalse(r.store.gasHeld || game.gasHeld, "ON_PAUSE 뒤에도 가속이 눌려 있다")
        assertEquals(before + 1, r.server.count("hill_duel_report"), "ON_PAUSE 에 곧바로 한 번 보고해야 한다(박자 1초를 기다리지 않는다)")
        // ON_STOP: 가림 + 곧바로 보고.
        r.advance(0.3)
        r.store.appDidEnterBackground()
        settle()
        assertTrue(r.store.isWindowOccluded)
        assertEquals(before + 2, r.server.count("hill_duel_report"))
        // 돌아옴: 가림을 풀고 상태를 다시 읽는다.
        val states = r.server.count("hill_duel_state")
        r.store.appDidBecomeActive(screenVisible = true)
        settle()
        assertFalse(r.store.isWindowOccluded)
        assertTrue(r.server.count("hill_duel_state") > states, "돌아오면 판 상태를 다시 읽는다")

        // ★ 기준선: 3-2-1 중의 ON_PAUSE 는 페달만 놓고 보고하지 않는다(출발 전 거리는 없다).
        val countdown = hdRig()
        countdown.store.applyState(hdDecodeState(hdState(nowMs = countdown.wallMs, startMs = countdown.wallMs + 3_000)))
        countdown.store.pedal(gas = true, down = true)
        countdown.store.sceneWillResignActive()
        settle()
        assertFalse(countdown.store.gasHeld)
        assertEquals(0, countdown.server.count("hill_duel_report"))
    }

    /** 화면 숨김 · 닫힘도 페달을 놓는다 — 닫기는 기권이 아니다(진행 판은 남는다). */
    @Test
    fun windowCloseReleasesPedalsButKeepsTheMatch() = runTest {
        val r = hdRig()
        r.store.isWindowVisible = true
        r.store.applyState(hdDecodeState(hdState(nowMs = r.wallMs, startMs = r.wallMs + 3_000)))
        r.store.pedal(gas = true, down = true)
        r.store.windowDidClose()
        assertFalse(r.store.gasHeld)
        assertNotNull(r.store.match, "닫기가 판을 접었다")
        assertEquals(0, r.server.count("hill_duel_resign"))
    }

    /** 무효 판: no_show 는 루비 0 · void 는 끝 알림 없음(기준선: 결승 판은 알림 한 번). */
    @Test
    fun voidMatchesMoveNoRubyAndSkipTheFinishHook() = runTest {
        for ((reason, expectHook) in listOf("no_show" to 1, "void" to 0, "goal" to 1)) {
            val r = hdRig()
            var hooks = 0
            r.store.onMatchFinished = { hooks += 1 }
            r.store.applyState(
                hdDecodeState(
                    hdState(
                        status = "finished", nowMs = r.wallMs, startMs = r.wallMs - 10_000, result = if (reason == "goal") "challenger_win" else "draw",
                        winner = if (reason == "goal") HD_ME else null, reason = reason, finalMe = 10, finalOp = 0,
                    ),
                ),
            )
            assertEquals(expectHook, hooks, reason)
            assertEquals(if (reason == "goal") 3L else 0L, r.store.match?.rubyDelta, reason)
        }
    }
}
