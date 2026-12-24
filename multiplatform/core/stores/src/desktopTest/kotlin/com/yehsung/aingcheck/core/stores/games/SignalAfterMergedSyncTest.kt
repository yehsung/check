package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.session.context.SessionHost
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiOnlineStore
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiServing
import com.yehsung.aingcheck.core.stores.chess.ChessStore
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelStore
import com.yehsung.aingcheck.core.stores.gomoku.DuelStubServer
import com.yehsung.aingcheck.core.stores.gomoku.FakeDuelHost
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStore
import com.yehsung.aingcheck.core.stores.gomoku.HAND_ME
import com.yehsung.aingcheck.core.stores.gomoku.StubReply
import com.yehsung.aingcheck.core.stores.gomoku.contractClock
import com.yehsung.aingcheck.core.stores.gomoku.decodeFixture
import com.yehsung.aingcheck.core.stores.mahjong.MahjongStore
import com.yehsung.aingcheck.core.stores.mahjong.handleSignal
import com.yehsung.aingcheck.core.stores.mahjong.loadLobby
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStore
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStoreHost
import com.yehsung.aingcheck.core.wire.games.AlkkagiCall
import com.yehsung.aingcheck.core.wire.games.AlkkagiResponse
import com.yehsung.aingcheck.core.stores.chess.ChessInvite
import com.yehsung.aingcheck.core.stores.chess.ChessUser
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelInvite
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelUser
import com.yehsung.aingcheck.core.stores.gomoku.GOMOKU_FIXTURES
import com.yehsung.aingcheck.core.stores.gomoku.GomokuInvite
import com.yehsung.aingcheck.core.stores.gomoku.GomokuUser
import com.yehsung.aingcheck.core.stores.gomoku.HAND_MATCH
import com.yehsung.aingcheck.core.stores.gomoku.HAND_OTHER_MATCH
import com.yehsung.aingcheck.core.stores.gomoku.HAND_RIVAL
import com.yehsung.aingcheck.core.stores.gomoku.fixtureText
import com.yehsung.aingcheck.core.stores.gomoku.refreshWatch
import com.yehsung.aingcheck.core.stores.gomoku.startWatching
import com.yehsung.aingcheck.core.stores.chess.refreshWatch
import com.yehsung.aingcheck.core.stores.chess.startWatching
import com.yehsung.aingcheck.core.stores.tetris.refreshWatch
import com.yehsung.aingcheck.core.stores.tetris.startWatching
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelInvite
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelUser
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.GomokuStateResponse
import kotlinx.coroutines.delay
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.job
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * 〔판 22〕 조회가 도는 사이 온 신호가 그 뒤 신호를 막지 않는다. 앱 범위는 `Main.immediate` 라 몸통이 부른 자리에서 바로 돈다 — 합쳐져 멈춤 없이
 * 끝난 직렬화가 '도는 중' 칸에 끝난 Job 으로 남으면 받은 신청 · 상대 수의 초인종이 로그아웃 전까지 모두 버려진다.
 * 없으면: 1:1 오목 결과 화면에 상대의 [다시 신청]이 영영 안 뜨는데(12-24 손가락 시험 네 번 가운데 네 번) 초록이다.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class SignalAfterMergedSyncTest {
    private fun TestScope.immediateScope(): CoroutineScope {
        val job = SupervisorJob()
        backgroundScope.coroutineContext.job.invokeOnCompletion { job.cancel() }
        return CoroutineScope(UnconfinedTestDispatcher(testScheduler) + job)
    }

    /** 1초 걸리는 [rpc] 를 [refresh] 로 띄운 사이 신호 하나(합쳐짐) → 다 끝난 뒤의 신호가 새 조회를 내는가. */
    private fun check(rpc: String, make: TestScope.(CoroutineScope, FakeDuelHost) -> Pair<suspend () -> Unit, () -> Unit>) = runTest {
        val server = DuelStubServer(this)
        server.respondWith(rpc) { _, index -> if (index == 0) StubReply.Delayed(1.0, StubReply.Json("""{"message":"x"}""", 500)) else null }
        val host = FakeDuelHost(server.service { contractClock }, HAND_ME, AppConfig(duelsEnabled = true), clockNow = { contractClock })
        val scope = immediateScope()
        val (refresh, signal) = make(scope, host)
        scope.launch { refresh() }
        runCurrent()
        assertEquals(1, server.count(rpc), "$rpc — 먼저 도는 조회")
        signal()
        advanceTimeBy(3_000)
        runCurrent()
        val before = server.count(rpc)
        assertTrue(before >= 2, "$rpc — 도는 조회에 겹친 신호를 끝난 뒤 다시 읽지 않았다($before)")
        signal()
        advanceTimeBy(100)
        runCurrent()
        assertTrue(server.count(rpc) > before, "$rpc — 나중 신호가 굳은 직렬화에 막혀 버려졌다($before → ${server.count(rpc)})")
    }

    private class TetrisHost(base: FakeDuelHost) : TetrisDuelStoreHost, SessionHost by base {
        override var rubyBalance: Long? = 100
        override val appConfig: AppConfig = AppConfig(duelsEnabled = true)
    }

    @Test
    fun gomoku() = check("gomoku_inbox") { scope, host ->
        val store = GomokuStore(scope, host).also { it.clock = { contractClock } }
        Pair({ store.loadInbox() }, { store.handleSignal() })
    }

    @Test
    fun chess() = check("chess_lobby") { scope, host ->
        val store = ChessStore(scope, host).also { it.clock = { contractClock } }
        Pair({ store.refreshLobby() }, { store.handleSignal() })
    }

    @Test
    fun tetris() = check("tetris_lobby") { scope, host ->
        val store = TetrisDuelStore(TetrisHost(host), scope, clock = { contractClock })
        Pair({ store.refreshLobby() }, { store.handleSignal() })
    }

    @Test
    fun crossy() = check("crossy_duel_lobby") { scope, host ->
        val store = CrossyDuelStore(host, scope, clock = { contractClock })
        Pair({ store.refreshLobby() }, { store.handleSignal() })
    }

    @Test
    fun mahjong() = check("mahjong_lobby") { scope, host ->
        val store = MahjongStore(host, scope, clock = { contractClock }).also { it.timersEnabled = false }
        Pair({ store.loadLobby() }, { store.handleSignal() })
    }

    /** 알까기의 직렬 엔진은 도는 중 온 부름을 스스로 이어 간다 — 멈춤 없이 끝난 한 바퀴(여기서는 바로 답하는 서버)가 다음 부름을 막지 않는지만 본다. */
    @Test
    fun alkkagi() = runTest {
        val lobby = decodeFixture("Tests/checkTests/Fixtures/alkkagi-rpc", "alkkagi_lobby__light", AlkkagiResponse.serializer())
        var calls = 0
        val service = object : AlkkagiServing {
            override suspend fun call(call: AlkkagiCall): AlkkagiResponse {
                calls += 1
                return lobby
            }
        }
        val store = AlkkagiOnlineStore(immediateScope(), service, clock = { contractClock }).also { it.outsidePollStepSeconds = 3_600.0 }
        store.handleSignal()
        runCurrent()
        val before = calls
        assertTrue(before > 0, "첫 신호부터 조회가 안 나갔다")
        store.handleSignal()
        runCurrent()
        assertTrue(calls > before, "나중 신호가 굳은 직렬화에 막혀 버려졌다($before → $calls)")
    }

    /** 알까기도 도는 조회에 겹친 신호를 끝난 뒤 다시 읽고, 그다음 신호도 받는다. */
    @Test
    fun alkkagiReadsAgainAfterASignalDuringAQuery() = runTest {
        val service = SlowAlkkagi()
        val store = AlkkagiOnlineStore(immediateScope(), service, clock = { contractClock }).also { it.outsidePollStepSeconds = 3_600.0 }
        store.handleSignal()
        runCurrent()
        assertEquals(1, service.calls)
        store.handleSignal()
        advanceTimeBy(3_000)
        runCurrent()
        val before = service.calls
        assertTrue(before >= 2, "도는 조회에 겹친 신호를 끝난 뒤 다시 읽지 않았다($before)")
        store.handleSignal()
        runCurrent()
        assertTrue(service.calls > before)
    }

    private class SlowAlkkagi : AlkkagiServing {
        var calls = 0
        private val lobby = decodeFixture("Tests/checkTests/Fixtures/alkkagi-rpc", "alkkagi_lobby__light", AlkkagiResponse.serializer())
        override suspend fun call(call: AlkkagiCall): AlkkagiResponse {
            calls += 1
            delay(1_000)
            return lobby
        }
    }

    // MARK: 화면을 떠나는 순간의 취소

    /**
     * 주기 조회가 오가는 순간 화면을 떠나면(앱을 뒤로) 폴링 작업이 취소된다. 돌아온 뒤 같은 조회가 다시 나가는가 — '도는 중' 깃발이 선 채 남으면
     * 그 게임의 판 · 신청 조회가 로그아웃 전까지 한 번도 안 나간다. [calls] = 지금까지 나간 그 조회 수.
     */
    private fun TestScope.leaveDuringPoll(name: String, show: () -> Unit, visible: (Boolean) -> Unit, calls: () -> Int, again: () -> Unit) {
        show()
        advanceTimeBy(2_500) // 화면을 연 조회들이 끝난 뒤의 주기 조회를 고른다
        runCurrent()
        val opened = calls()
        var steps = 0
        while (calls() == opened && steps < 500) {
            advanceTimeBy(100)
            runCurrent()
            steps += 1
        }
        assertTrue(calls() > opened, "$name — 주기 조회가 안 나갔다")
        visible(false) // 답이 오기 전에 떠난다
        advanceTimeBy(3_000)
        runCurrent()
        visible(true)
        advanceTimeBy(2_500)
        runCurrent()
        visible(false) // 폴링이 스스로 낸 조회와 섞이지 않게 멈춘 채로 잰다
        advanceTimeBy(2_000)
        runCurrent()
        val before = calls()
        again()
        advanceTimeBy(100)
        runCurrent()
        assertTrue(calls() > before, "$name — 화면을 떠난 뒤 조회가 다시 나가지 않는다($before → ${calls()})")
    }

    private val refused: StubReply = StubReply.Json("""{"message":"x"}""", 500)

    private fun leaving(rpc: String, reply: StubReply = refused, make: TestScope.(CoroutineScope, FakeDuelHost, () -> SwiftDate) -> Triple<() -> Unit, (Boolean) -> Unit, () -> Unit>) = runTest {
        val server = DuelStubServer(this)
        server.respondWith(rpc) { _, _ -> StubReply.Delayed(1.0, reply) }
        val now = { contractClock.addingTimeInterval(testScheduler.currentTime / 1000.0) }
        val host = FakeDuelHost(server.service(now), HAND_ME, AppConfig(duelsEnabled = true), clockNow = now)
        val (show, visible, again) = make(immediateScope(), host, now)
        leaveDuringPoll(rpc, show, visible, { server.count(rpc) }, again)
    }

    private val expires = contractClock.addingTimeInterval(3_600.0)

    @Test
    fun gomokuInboxAfterLeaving() = leaving("gomoku_inbox") { scope, host, now ->
        val store = GomokuStore(scope, host).also { it.clock = now }
        store.outgoing = GomokuInvite(HAND_MATCH, GomokuUser(HAND_RIVAL, "구름빵", null, null, false, true, false), 3, expires)
        Triple({ store.windowDidShow() }, { store.windowOcclusionDidChange(it) }, { store.handleSignal() })
    }

    @Test
    fun gomokuMatchAfterLeaving() = leaving("gomoku_state") { scope, host, now ->
        val store = GomokuStore(scope, host).also { it.clock = now }
        val state = decodeFixture(GOMOKU_FIXTURES, "gomoku_state__ok_auto_moves", GomokuStateResponse.serializer()).state!!
        scope.launch { store.applyState(state) }
        Triple({ store.windowDidShow() }, { store.windowOcclusionDidChange(it) }, { store.handleSignal() })
    }

    @Test
    fun chessAfterLeaving() = leaving("chess_state") { scope, host, now ->
        val store = ChessStore(scope, host).also { it.clock = now }
        store.outgoing = ChessInvite(HAND_MATCH, ChessUser(HAND_RIVAL, "구름빵", null, null, false, true, false), 3, expires)
        Triple({ store.windowDidShow() }, { store.windowOcclusionDidChange(it) }, { scope.launch { store.refreshMatch(HAND_MATCH) } })
    }

    @Test
    fun tetrisAfterLeaving() = leaving("tetris_state") { scope, host, now ->
        val store = TetrisDuelStore(TetrisHost(host), scope, clock = now)
        store.outgoing = TetrisDuelInvite(HAND_MATCH, TetrisDuelUser(HAND_RIVAL, "구름빵", null, null, false, true, false), 3, expires)
        Triple({ store.windowDidShow() }, { store.windowOcclusionDidChange(it) }, { scope.launch { store.refreshMatch(HAND_MATCH) } })
    }

    @Test
    fun crossyAfterLeaving() = leaving("crossy_duel_state") { scope, host, now ->
        val store = CrossyDuelStore(host, scope, clock = now)
        store.outgoing = CrossyDuelInvite(HAND_MATCH, CrossyDuelUser(HAND_RIVAL, "구름빵"), 3, expires)
        Triple({ store.windowDidShow() }, { store.windowOcclusionDidChange(it) }, { scope.launch { store.refreshMatch(HAND_MATCH) } })
    }

    @Test
    fun mahjongAfterLeaving() = leaving("mahjong_lobby") { scope, host, now ->
        val store = MahjongStore(host, scope, clock = now).also { it.pollStepSeconds = 0.5 }
        Triple({ store.windowDidShow() }, { store.windowOcclusionDidChange(it) }, { store.handleSignal() })
    }

    @Test
    fun alkkagiAfterLeaving() = runTest {
        val service = SlowAlkkagi()
        val now = { contractClock.addingTimeInterval(testScheduler.currentTime / 1000.0) }
        val store = AlkkagiOnlineStore(immediateScope(), service, clock = now).also { it.outsidePollStepSeconds = 0.5 }
        leaveDuringPoll("alkkagi", { store.windowDidShow() }, { store.windowOcclusionDidChange(it) }, { service.calls }, { store.handleSignal() })
    }

    // MARK: 관전 중 앱을 뒤로 — 답은 다른 판의 것이라 버려진다(연속 실패로 관전이 내려가지 않게). 재는 것은 조회가 다시 나가는가뿐이다.

    private fun otherMatch(directory: String, name: String): StubReply = StubReply.Json(fixtureText("Tests/checkTests/Fixtures/$directory", name))

    @Test
    fun gomokuWatchAfterLeaving() = leaving("gomoku_watch_live", otherMatch("gomoku-rpc", "gomoku_watch__ok_since0")) { scope, host, now ->
        val store = GomokuStore(scope, host).also { it.clock = now; it.spectatorFeaturesEnabled = true }
        store.startWatching(HAND_OTHER_MATCH)
        Triple({ store.windowDidShow() }, { store.windowOcclusionDidChange(it) }, { scope.launch { store.refreshWatch() } })
    }

    @Test
    fun chessWatchAfterLeaving() = leaving("chess_watch_live", otherMatch("chess-rpc", "chess_watch__ok_active")) { scope, host, now ->
        val store = ChessStore(scope, host).also { it.clock = now; it.spectatorFeaturesEnabled = true }
        store.startWatching(HAND_OTHER_MATCH)
        Triple({ store.windowDidShow() }, { store.windowOcclusionDidChange(it) }, { scope.launch { store.refreshWatch() } })
    }

    @Test
    fun tetrisWatchAfterLeaving() = leaving("tetris_watch_live", StubReply.Json("""{"status":"ok","match":{"id":"$HAND_MATCH","status":"active"}}""")) { scope, host, now ->
        val store = TetrisDuelStore(TetrisHost(host), scope, clock = now).also { it.spectatorFeaturesEnabled = true }
        store.startWatching(HAND_OTHER_MATCH)
        Triple({ store.windowDidShow() }, { store.windowOcclusionDidChange(it) }, { scope.launch { store.refreshWatch() } })
    }
}
