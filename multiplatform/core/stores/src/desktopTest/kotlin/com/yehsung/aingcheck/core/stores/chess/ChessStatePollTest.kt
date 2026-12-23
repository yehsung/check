// codex23 P02(체스 상태 조회가 실시간 구독 중에도 1.5초마다 지갑 잠금 두 개 + 판 잠금을 잡는다) — 오목 `GomokuWindowPollTest` 의 늦춘 주기 시험과 같은 결.
package com.yehsung.aingcheck.core.stores.chess

import com.yehsung.aingcheck.core.net.realtime.IdleReason
import com.yehsung.aingcheck.core.net.realtime.RealtimeLinkConstants
import com.yehsung.aingcheck.core.net.realtime.RealtimeState
import com.yehsung.aingcheck.core.rules.chess.ChessColor
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.gomoku.DuelStubServer
import com.yehsung.aingcheck.core.stores.gomoku.FakeDuelHost
import com.yehsung.aingcheck.core.stores.gomoku.contractClock
import com.yehsung.aingcheck.core.stores.gomoku.jsonReply
import com.yehsung.aingcheck.core.stores.gomoku.storeScope
import com.yehsung.aingcheck.core.wire.SwiftDate
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * 상대 차례 상태 조회 주기: 실시간 구독 중 + 소켓이 35초 안에 들렸고 + 차례쪽 깃발과 **내 남은 시간이 둘 다** 30초 넘게 남았으면 **4초**,
 * 어느 하나라도 30초 안쪽이거나 깃발을 모르거나 소켓이 35초 넘게 조용하면 **1.5초**, 미구독이면 깃발과 상관없이 **1초**(신호가 없다).
 * 어느 갈래도 하한 1초보다 짧지 않다. 손으로 적은 수로 잰다.
 * 내 시계를 함께 보는 까닭(codex23 Android-P02 2차): 초인종을 놓치면 그 늦음은 상대가 둔 뒤 흐르는 **내** 시계에서 빠진다.
 * 소켓 침묵을 보는 까닭(P02 3차 · Swift 60c8140b5 와 같은 문): 죽었는데 아직 Subscribed 로 남는 소켓(최대 50초)의 뒤 15초를 4초 층에서 뺀다.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class ChessStatePollTest {
    private val me = "00000000-0000-4000-8000-0000000000b1"
    private val opponent = ChessUser(
        id = "00000000-0000-4000-8000-0000000000a1", displayName = "상대", avatarURL = null, characterID = null,
        isWorking = true, isCapable = true, inMatch = true,
    )

    /**
     * 내가 흑, 백(상대) 차례, 백 시계가 [whiteSecondsLeft] 초 남은 채 [startedAt] 부터 흐른다. [startedAt] 이 null 이면 시계가 멈춰 있다.
     * 내(흑) 시계는 [blackSecondsLeft] 초에서 멈춰 있다.
     */
    private fun opponentTurn(startedAt: SwiftDate?, whiteSecondsLeft: Double, blackSecondsLeft: Double = 600.0): ChessMatchState = ChessMatchState(
        id = "11111111-2222-4333-8444-555555555555", stake = 3, myColor = ChessColor.black, opponent = opponent, fen = "", position = null,
        plyCount = 2, turn = ChessColor.white, lastMove = null, moves = emptyList(),
        clock = ChessServerClock(
            whiteMsLeft = (whiteSecondsLeft * 1000).toLong(), blackMsLeft = (blackSecondsLeft * 1000).toLong(), incrementMs = 3_000,
            turnStartedAt = startedAt, running = startedAt?.let { ChessColor.white },
        ),
        isInCheck = false, legalMoves = emptyList(), isFinished = false, outcome = null, endReason = null, rubyDelta = null,
        drawOfferBy = null, drawOfferedByMe = false, whiteGraceMs = 2_000, blackGraceMs = 2_000,
    )

    @Test
    fun statePollIsCalmOnlyWhenSubscribedAndFlagIsFar() {
        val now = contractClock
        fun interval(subscribed: Boolean, remaining: Double?) =
            ChessStore.statePollSeconds(subscribed, remaining?.let { now.addingTimeInterval(it) }, now)
        assertEquals(4.0, interval(true, 600.0))
        assertEquals(4.0, interval(true, 30.1))
        assertEquals(1.5, interval(true, 30.0), "깃발이 가까운데 늦췄다 — 시간 패 결과를 늦게 본다")
        assertEquals(1.5, interval(true, -5.0), "깃발이 이미 떨어졌는데 늦췄다")
        assertEquals(1.5, interval(true, null), "깃발 시각을 모르는데 늦췄다")
        assertEquals(1.0, interval(false, 600.0), "미구독은 신호가 없으니 늦추면 안 된다")
        assertEquals(1.0, interval(false, null))
        for (subscribed in listOf(true, false)) for (remaining in listOf(null, -5.0, 0.0, 29.9, 30.0, 30.1, 600.0)) {
            assertTrue(interval(subscribed, remaining) >= ChessStore.statePollFloorSeconds, "하한 밑 주기($subscribed, $remaining)")
        }
    }

    /**
     * 깃발 = min(차례쪽 마감, now + 내 남은 시간). 상대 깃발이 멀어도 **내 시계가 30초 안쪽이면 1.5초** — codex 예(내 3.5초 · 상대 2분)에서
     * 4초 층이면 놓친 초인종 하나로 내 차례를 보기 전에 시간 패가 난다. 마감을 모르면 내 시계와 상관없이 null(1.5초).
     */
    @Test
    fun ownLowClockKeepsTheSubscribedPaceEvenWhenTheOpponentFlagIsFar() {
        val now = contractClock
        fun flagAt(opponentFlag: Double?, mySeconds: Double) =
            ChessStore.statePollFlagAt(opponentFlag?.let { now.addingTimeInterval(it) }, (mySeconds * 1000).toLong(), now)
        fun interval(subscribed: Boolean, opponentFlag: Double?, mySeconds: Double) =
            ChessStore.statePollSeconds(subscribed, flagAt(opponentFlag, mySeconds), now)
        // 깃발 시각 자체: 이른 쪽.
        assertEquals(now.addingTimeInterval(3.5), flagAt(120.0, 3.5), "내 시계가 더 이른데 상대 깃발을 골랐다")
        assertEquals(now.addingTimeInterval(120.0), flagAt(120.0, 600.0))
        assertEquals(now.addingTimeInterval(-5.0), flagAt(-5.0, 600.0), "지난 마감(내 깃발+유예 지남)은 그대로")
        assertNull(flagAt(null, 3.5), "시계가 멈춰 마감을 모르면 모름 그대로")
        // 주기 표.
        assertEquals(4.0, interval(true, 600.0, 600.0))
        assertEquals(4.0, interval(true, 120.0, 30.1))
        assertEquals(1.5, interval(true, 120.0, 30.0), "내 시간이 30초인데 늦췄다")
        assertEquals(1.5, interval(true, 120.0, 3.5), "내 3.5초 · 상대 2분인데 늦췄다 — 놓친 초인종 하나면 시간 패")
        assertEquals(1.5, interval(true, 600.0, 0.0))
        assertEquals(1.5, interval(true, 600.0, -1.0), "서버가 준 음수 잔여도 가까운 쪽")
        assertEquals(1.5, interval(true, 20.0, 600.0), "상대 깃발이 가까운데 늦췄다(1차 규칙 그대로)")
        assertEquals(1.5, interval(true, null, 600.0))
        assertEquals(1.0, interval(false, 600.0, 3.5), "미구독은 1초 그대로")
        assertEquals(1.0, interval(false, 600.0, 600.0))
        for (subscribed in listOf(true, false)) for (opponentFlag in listOf(null, -5.0, 29.9, 30.1, 600.0)) {
            for (mySeconds in listOf(-1.0, 0.0, 3.5, 29.9, 30.0, 30.1, 600.0)) {
                assertTrue(interval(subscribed, opponentFlag, mySeconds) >= ChessStore.statePollFloorSeconds, "하한 밑 주기($subscribed, $opponentFlag, $mySeconds)")
            }
        }
    }

    /** 구독 중 상대 차례: 깃발이 멀면 4초마다, 깃발 30초 안쪽은 1.5초마다. 미구독으로 바뀌면 깃발이 멀어도 1초마다. */
    @Test
    fun subscribedOpponentTurnPollsEveryFourSecondsAndOneAndAHalfNearTheFlag() = runTest {
        var now = contractClock
        val t0 = now
        val server = DuelStubServer(this).apply {
            // 판을 덮지 않는 거절 응답 — 횟수만 센다(시계는 손으로 세운 값 그대로 남는다).
            respondWith("chess_state") { _, _ -> jsonReply("status" to "blackout") }
        }
        val host = FakeDuelHost(server.service { now }, me, AppConfig(duelsEnabled = true), clockNow = { now })
        val store = ChessStore(storeScope(), host)
        store.clock = { now }
        // 백(상대) 시계 120초 → 깃발은 t0+120. t0+90 부터 30초 안쪽이다.
        store.match = opponentTurn(startedAt = t0, whiteSecondsLeft = 120.0)
        store.phase = ChessPhase.playing
        host.realtimeState = RealtimeState.Subscribed(t0, t0)
        suspend fun states(offset: Double): Int {
            now = t0.addingTimeInterval(offset)
            // 살아 있는 소켓은 계속 들린다(하트비트 응답) — 이 시험은 깃발 층만 잰다. 조용한 소켓은 아래 시험이 따로 잰다.
            (host.realtimeState as? RealtimeState.Subscribed)?.let { host.realtimeState = it.copy(lastHeardAt = now) }
            store.pollTick(now)
            return server.count("chess_state")
        }
        assertEquals(0, states(0.0), "창이 안 보이는데 물었다")
        store.isWindowVisible = true
        assertEquals(1, states(0.0))
        assertEquals(1, states(3.9), "깃발이 먼데 4초 안에 다시 물었다 — 서버가 매번 지갑 잠금 둘 + 판 잠금을 잡는다")
        assertEquals(2, states(4.0))
        assertEquals(2, states(7.9))
        assertEquals(3, states(8.0))
        assertEquals(4, states(88.0)) // 깃발까지 32초 — 아직 4초 주기.
        assertEquals(4, states(89.9))
        assertEquals(5, states(90.0), "깃발 30초 안쪽인데 1.5초 주기로 돌아오지 않았다")
        assertEquals(5, states(91.4))
        assertEquals(6, states(91.5))
        // 실시간이 끊기면(재연결 중) 깃발이 멀어도 1초.
        store.match = opponentTurn(startedAt = now, whiteSecondsLeft = 600.0)
        host.realtimeState = RealtimeState.Connecting(attempt = 1, since = now)
        assertEquals(6, states(92.4))
        assertEquals(7, states(92.5), "미구독인데 1초마다 묻지 않는다")
    }

    /**
     * 구독 중 상대 차례 · 상대 깃발 120초인데 내 시계가 3.5초로 멈춰 있으면 1.5초마다 묻는다(4초 층 아님). 내 시계 30초 경계는
     * 30.0 이 1.5초, 30.1 이 4초.
     */
    @Test
    fun lowOwnClockPollsAtTheSubscribedPaceWhileTheOpponentFlagIsFar() = runTest {
        var now = contractClock
        val t0 = now
        val server = DuelStubServer(this).apply { respondWith("chess_state") { _, _ -> jsonReply("status" to "blackout") } }
        val host = FakeDuelHost(server.service { now }, me, AppConfig(duelsEnabled = true), clockNow = { now })
        val store = ChessStore(storeScope(), host)
        store.clock = { now }
        store.match = opponentTurn(startedAt = t0, whiteSecondsLeft = 120.0, blackSecondsLeft = 3.5)
        store.phase = ChessPhase.playing
        host.realtimeState = RealtimeState.Subscribed(t0, t0)
        store.isWindowVisible = true
        suspend fun states(offset: Double): Int {
            now = t0.addingTimeInterval(offset)
            store.pollTick(now)
            return server.count("chess_state")
        }
        assertEquals(1, states(0.0))
        assertEquals(1, states(1.4))
        assertEquals(2, states(1.5), "내 시계가 3.5초인데 늦췄다 — 놓친 초인종 하나면 내 차례를 보기 전에 시간 패")
        assertEquals(3, states(3.0))
        // 내 시계 30.0초 — 아직 가까운 쪽(경계 <=).
        store.match = opponentTurn(startedAt = t0, whiteSecondsLeft = 120.0, blackSecondsLeft = 30.0)
        assertEquals(3, states(4.4))
        assertEquals(4, states(4.5), "내 시간이 30초인데 늦췄다")
        // 내 시계 30.1초 · 상대 깃발 111.5초 — 둘 다 멀면 4초.
        store.match = opponentTurn(startedAt = t0, whiteSecondsLeft = 120.0, blackSecondsLeft = 30.1)
        assertEquals(4, states(6.0))
        assertEquals(4, states(8.4), "둘 다 먼데 4초 안에 다시 물었다")
        assertEquals(5, states(8.5))
    }

    /**
     * 소켓 침묵(P02 3차 · Swift `statePollStaysNearWhenMyOwnClockIsLowOrTheSocketIsSilent` 와 같은 표): 구독 중이어도 마지막으로 들은 지
     * [ChessStore.statePollCalmMaxSilenceSeconds](하트비트 25 + 10 = 35초)를 넘기면 두 시계가 멀어도 1.5초. 경계 35초는 들은 쪽(4초).
     * 미구독 · 링 없음 · 연결 중은 1.0초 그대로이고, 모든 갈래가 하한 위다.
     */
    @Test
    fun silentButSubscribedSocketDropsTheCalmTier() {
        val now = contractClock
        val heard = RealtimeState.Subscribed(since = now.addingTimeInterval(-600.0), lastHeardAt = now.addingTimeInterval(-1.0))
        // 상대(백) 차례 — 상대 시계가 흐르고 내(흑) 시계는 멈춰 있다.
        fun theirTurn(mine: Double, theirs: Double = 120.0) = ChessServerClock(
            whiteMsLeft = (theirs * 1000).toLong(), blackMsLeft = (mine * 1000).toLong(), incrementMs = 3_000,
            turnStartedAt = now, running = ChessColor.white,
        )
        fun poll(link: RealtimeState?, clock: ChessServerClock) = ChessStore.statePollSeconds(link, clock, ChessColor.black, now)

        // 기준선: 소켓이 들리고 두 시계가 다 멀면 4초.
        assertEquals(4.0, poll(heard, theirTurn(mine = 300.0)))
        // 내 시계 3.5초 · 상대 깃발 2분 → 1.5초(2차 규칙이 새 문에도 그대로).
        assertEquals(1.5, poll(heard, theirTurn(mine = 3.5)), "내 시계가 바닥인데 상대 깃발이 멀다고 늦췄다")
        assertEquals(1.5, poll(heard, theirTurn(mine = ChessStore.statePollNearFlagSeconds)))
        assertEquals(4.0, poll(heard, theirTurn(mine = ChessStore.statePollNearFlagSeconds + 0.5)))
        assertEquals(1.5, poll(heard, theirTurn(mine = 300.0, theirs = 20.0)), "상대 깃발이 가까운데 늦췄다")
        // 내 차례(깃발+유예 지나 되묻는 중) — 흐르는 내 시계의 마감이 곧 깃발(이미 지남) → 1.5초.
        val mine = ChessServerClock(
            whiteMsLeft = 120_000, blackMsLeft = 10_000, incrementMs = 3_000,
            turnStartedAt = now.addingTimeInterval(-12.0), running = ChessColor.black,
        )
        assertEquals(1.5, poll(heard, mine))
        // 시계가 멈췄으면 깃발을 모른다 → 늦추지 않는다.
        val stopped = ChessServerClock(whiteMsLeft = 300_000, blackMsLeft = 300_000, incrementMs = 3_000, turnStartedAt = null, running = null)
        assertEquals(1.5, poll(heard, stopped))

        // 소켓이 조용하다: 마지막으로 들은 지 35초를 넘기면 두 시계가 멀어도 1.5초(경계는 들은 쪽).
        val silence = ChessStore.statePollCalmMaxSilenceSeconds
        assertEquals(35.0, silence, "Swift statePollCalmMaxSilenceSeconds(하트비트 25 + 10)와 같은 값이어야 한다")
        assertEquals(RealtimeLinkConstants.heartbeatIntervalSeconds + 10.0, silence, "하트비트 주기에서 파생해야 한다")
        val edge = RealtimeState.Subscribed(since = now.addingTimeInterval(-600.0), lastHeardAt = now.addingTimeInterval(-silence))
        val quiet = RealtimeState.Subscribed(since = now.addingTimeInterval(-600.0), lastHeardAt = now.addingTimeInterval(-silence - 1.0))
        val justOver = RealtimeState.Subscribed(since = now.addingTimeInterval(-600.0), lastHeardAt = now.addingTimeInterval(-silence - 0.1))
        assertEquals(4.0, poll(edge, theirTurn(mine = 300.0)), "정확히 35초 전에 들은 소켓은 아직 들린 쪽")
        assertEquals(1.5, poll(justOver, theirTurn(mine = 300.0)), "35초를 넘긴 소켓을 믿고 늦췄다")
        assertEquals(1.5, poll(quiet, theirTurn(mine = 300.0)), "36초째 아무것도 못 들은 소켓을 믿고 늦췄다(죽었는데 아직 Subscribed)")
        assertEquals(1.5, poll(quiet, theirTurn(mine = 3.5)))
        // 구독한 지 오래지만 방금 들었으면 4초(since 가 아니라 lastHeardAt 을 본다).
        assertEquals(4.0, poll(RealtimeState.Subscribed(since = now.addingTimeInterval(-3_600.0), lastHeardAt = now), theirTurn(mine = 300.0)))
        // 그 창은 살아 있는 소켓이 반드시 무엇을 듣는 간격(하트비트 + 점검 틱 5초 · 허용 오차 1초)보다 길고,
        // 죽은 소켓을 끊는 무응답(하트비트 × 2)보다 짧다 — 앞쪽이 깨지면 멀쩡한 소켓이 늘 1.5초로 돌고, 뒤쪽이 깨지면 이 문이 헛돈다.
        assertTrue(silence > RealtimeLinkConstants.heartbeatIntervalSeconds + 6.0)
        assertTrue(silence < RealtimeLinkConstants.heartbeatIntervalSeconds * RealtimeLinkConstants.heartbeatMissesBeforeDead.toDouble())

        // 미구독 · 링 없음 · 연결 중은 1.0초 그대로(신호가 없다).
        assertEquals(1.0, poll(RealtimeState.Idle(IdleReason.disabled), theirTurn(mine = 300.0)))
        assertEquals(1.0, poll(null, theirTurn(mine = 300.0)))
        assertEquals(1.0, poll(RealtimeState.Connecting(attempt = 1, since = now), theirTurn(mine = 3.5)))
        // 모든 갈래가 하한 위다.
        for (link in listOf(heard, edge, quiet, RealtimeState.Idle(IdleReason.disabled), null)) {
            for (clock in listOf(theirTurn(mine = 300.0), theirTurn(mine = 3.5), mine, stopped)) {
                assertTrue(poll(link, clock) >= ChessStore.statePollFloorSeconds, "하한 밑 주기($link, $clock)")
            }
        }
    }

    /**
     * 구독 중 상대 차례 · 두 시계 다 멀다 · **소켓이 t0 뒤로 아무것도 못 듣는다**(죽었는데 아직 Subscribed): 35초까지는 4초 층,
     * 35초를 넘기면 1.5초마다 묻는다. 그 뒤 하트비트 응답이 들리면 다시 4초 층.
     * 없으면(P02 3차 전): 하트비트 두 번(50초) 동안 4초 층이 남아, Mac·iOS(35초)와 규칙이 갈린다.
     */
    @Test
    fun silentButSubscribedSocketPollsAtTheSubscribedPaceAfterThirtyFiveSeconds() = runTest {
        var now = contractClock
        val t0 = now
        val server = DuelStubServer(this).apply { respondWith("chess_state") { _, _ -> jsonReply("status" to "blackout") } }
        val host = FakeDuelHost(server.service { now }, me, AppConfig(duelsEnabled = true), clockNow = { now })
        val store = ChessStore(storeScope(), host)
        store.clock = { now }
        // 상대 깃발 600초 · 내 시계 600초 — 깃발 층은 내내 먼 쪽이다.
        store.match = opponentTurn(startedAt = t0, whiteSecondsLeft = 600.0, blackSecondsLeft = 600.0)
        store.phase = ChessPhase.playing
        host.realtimeState = RealtimeState.Subscribed(t0, t0)   // t0 에 마지막으로 들었다 — 그 뒤로 침묵.
        store.isWindowVisible = true
        suspend fun states(offset: Double): Int {
            now = t0.addingTimeInterval(offset)
            store.pollTick(now)
            return server.count("chess_state")
        }
        // 시각은 이진 소수(.25 · .5 · .75)만 쓴다 — 1.5초 경계가 부동소수 반올림으로 흔들리지 않게.
        assertEquals(1, states(0.0))
        assertEquals(1, states(3.75), "들리는 소켓 · 두 시계 먼데 4초 안에 다시 물었다")
        assertEquals(2, states(4.0))
        assertEquals(3, states(32.0))
        // 침묵 35.0초 — 아직 들린 쪽(경계). 마지막 조회 3초 전 → 4초 층이면 안 묻는다.
        assertEquals(3, states(35.0), "정확히 35초 침묵인데 1.5초 층으로 내렸다")
        // 침묵 35.5초 — 조용한 소켓. 마지막 조회 3.5초 전(4초 층이면 안 묻는다)이지만 1.5초 층이라 묻는다.
        assertEquals(4, states(35.5), "35초 넘게 아무것도 못 들은 소켓을 믿고 4초로 늦췄다")
        assertEquals(4, states(36.75))
        assertEquals(5, states(37.0), "조용한 소켓인데 1.5초마다 묻지 않는다")
        assertEquals(6, states(38.5))
        // 하트비트 응답이 들렸다 → 다시 4초 층(1.5초 뒤에는 안 묻고 4초 뒤에 묻는다).
        host.realtimeState = RealtimeState.Subscribed(t0, t0.addingTimeInterval(39.0))
        assertEquals(6, states(40.0), "소켓이 다시 들리는데 1.5초 층에 남았다")
        assertEquals(6, states(42.25))
        assertEquals(7, states(42.5))
        // 소켓이 끝내 끊겨 재연결 중이면 1초(미구독 층).
        host.realtimeState = RealtimeState.Connecting(attempt = 1, since = now)
        assertEquals(7, states(43.25))
        assertEquals(8, states(43.5), "미구독인데 1초마다 묻지 않는다")
    }

    /** 시계가 멈춰 깃발 시각을 모르면 구독 중에도 1.5초(늦추지 않는다). */
    @Test
    fun unknownFlagKeepsTheSubscribedPace() = runTest {
        var now = contractClock
        val t0 = now
        val server = DuelStubServer(this).apply { respondWith("chess_state") { _, _ -> jsonReply("status" to "blackout") } }
        val host = FakeDuelHost(server.service { now }, me, AppConfig(duelsEnabled = true), clockNow = { now })
        val store = ChessStore(storeScope(), host)
        store.clock = { now }
        store.match = opponentTurn(startedAt = null, whiteSecondsLeft = 600.0)
        store.phase = ChessPhase.playing
        host.realtimeState = RealtimeState.Subscribed(t0, t0)
        store.isWindowVisible = true
        suspend fun states(offset: Double): Int {
            now = t0.addingTimeInterval(offset)
            store.pollTick(now)
            return server.count("chess_state")
        }
        assertEquals(1, states(0.0))
        assertEquals(1, states(1.4))
        assertEquals(2, states(1.5), "깃발 시각을 모르는데 늦췄다")
    }
}
