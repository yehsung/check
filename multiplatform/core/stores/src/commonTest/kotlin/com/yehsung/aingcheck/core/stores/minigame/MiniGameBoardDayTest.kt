package com.yehsung.aingcheck.core.stores.minigame

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.games.Reply
import com.yehsung.aingcheck.core.stores.games.StoreFixtures
import com.yehsung.aingcheck.core.stores.games.StoreHarness
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** 게임 화면을 켜 둔 채, 또는 떠나 있는 사이 한국 자정을 넘기면 오늘 순위를 다시 받는다(12-25 점검). */
@OptIn(ExperimentalCoroutinesApi::class)
class MiniGameBoardDayTest {
    private class Stub {
        /** 지금 서버의 오늘 순위. */
        var board: Reply = mine(30)
        fun route(r: RecordedRequest): Reply? = when {
            r.rpcName == "minigame_start_round" -> Reply.Json("""{"status":"ok","token":"t1"}""")
            r.rpcName == "minigame_board" -> board
            r.rpcName == "minigame_yesterday_winner" -> Reply.Json("[]")
            r.path == "/rest/v1/profiles" && r.method == "GET" -> Reply.Json("""[{"minigame_public":true}]""")
            else -> null
        }

        companion object {
            val nobody = Reply.Json("[]")
            fun mine(score: Int) = Reply.Json("""[{"user_id":"${StoreFixtures.USER}","display_name":"나","best_score":$score,"plays":1}]""")
        }
    }

    private val kinds = MiniGameExposure.visible.size

    /** 23:50 에 로그인한 스토어(시험 시계는 14:05 에서 시작한다). 어긋나기는 20초로 못박는다. */
    private suspend fun TestScope.tenMinutesBeforeMidnight(stub: Stub): Pair<StoreHarness, GamesStore> {
        advanceTimeBy((9 * 60 + 45) * 60_000L)
        val h = StoreHarness(this, route = stub::route)
        h.signIn()
        val store = GamesStore(h.context)
        store.miniGames.phonePauseRules = true
        store.miniGames.boardDaySpread = { 20.0 }
        return h to store
    }

    private fun StoreHarness.boards() = server.count("minigame_board")

    private fun TestScope.watch(store: GamesStore): Job = launch { store.miniGames.keepTodayBoards() }.also { runCurrent() }

    @Test
    fun theHubLeftOpenOverMidnightDropsYesterdaysRank() = runTest {
        val stub = Stub()
        val (h, store) = tenMinutesBeforeMidnight(stub)
        val watching = watch(store)
        store.miniGames.refreshSummariesIfStale()
        runCurrent()
        assertEquals(1, store.miniGames.myRank(MiniGameKind.flappy), "전제: 어제 1등이었다")
        assertEquals(kinds, h.boards())
        stub.board = Stub.nobody
        advanceTimeBy(10 * 60_000L + 19_000L)
        runCurrent()
        assertEquals(kinds, h.boards(), "자정에 바로 불렀다 — 모두가 한꺼번에 부른다")
        advanceTimeBy(2_000L)
        runCurrent()
        assertEquals(kinds * 2, h.boards(), "자정이 지났는데 순위를 안 받았다")
        assertNull(store.miniGames.myRank(MiniGameKind.flappy), "어제 등수가 '오늘'로 남았다")
        advanceTimeBy(20 * 60_000L)
        runCurrent()
        assertEquals(kinds * 2, h.boards(), "하루에 한 번이어야 한다")
        watching.cancel()
    }

    /** 새 날의 순위를 못 받았어도(끊김) 어제 등수를 '오늘'로 남기지 않는다. */
    @Test
    fun yesterdaysRankGoesEvenWhenTheNewBoardFails() = runTest {
        val stub = Stub()
        val (h, store) = tenMinutesBeforeMidnight(stub)
        val watching = watch(store)
        store.miniGames.refreshSummariesIfStale()
        runCurrent()
        assertEquals(1, store.miniGames.myRank(MiniGameKind.flappy), "전제: 어제 1등이었다")
        stub.board = Reply.Offline
        advanceTimeBy(10 * 60_000L + 21_000L)
        runCurrent()
        assertTrue(h.boards() > kinds, "전제: 새 날의 순위를 물었다")
        assertNull(store.miniGames.myRank(MiniGameKind.flappy), "못 받은 날에 어제 등수가 '오늘'로 남았다")
        watching.cancel()
    }

    /** 뒤에 있는 동안은 받지 않고, 돌아온 그 자리에서 받는다. */
    @Test
    fun comingBackAfterMidnightRefreshesRightAway() = runTest {
        val stub = Stub()
        val (h, store) = tenMinutesBeforeMidnight(stub)
        val watching = watch(store)
        store.miniGames.refreshSummariesIfStale()
        runCurrent()
        store.appDidEnterBackground()
        stub.board = Stub.nobody
        advanceTimeBy(30 * 60_000L)
        runCurrent()
        assertEquals(kinds, h.boards(), "뒤에 있는데 순위를 받았다")
        store.sceneDidComeForward()
        store.appDidBecomeActive()
        runCurrent()
        assertEquals(kinds * 2, h.boards())
        assertNull(store.miniGames.myRank(MiniGameKind.flappy))
        watching.cancel()
    }

    /** 폰이 깊이 잠든 동안 기다리기가 흐르지 않아도(메인 delay 의 시계) 자정을 제때 넘긴다. */
    @Test
    fun aPhoneThatSleptStillWakesRightAfterMidnight() = runTest {
        val stub = Stub()
        val (h, store) = tenMinutesBeforeMidnight(stub)
        var slept = false
        store.miniGames.sleep = { seconds ->
            // 첫 기다림 동안 폰이 5분 잤다 — 벽시계는 흐르고 기다리기는 그만큼 밀린다.
            if (!slept) { slept = true; delay(5 * 60_000L) }
            delay((seconds * 1000).toLong())
        }
        val watching = watch(store)
        store.miniGames.refreshSummariesIfStale()
        runCurrent()
        stub.board = Stub.nobody
        advanceTimeBy(10 * 60_000L + 22_000L)
        runCurrent()
        assertEquals(kinds * 2, h.boards(), "잔 만큼 늦게 깬다 — 그동안 어제 등수가 '오늘'로 남는다")
        watching.cancel()
    }

    /** 같은 날에 오가면 받지 않고, 날이 바뀌었어도 순위를 그리는 화면이 없으면 받지 않는다. */
    @Test
    fun aReturnTheSameDayOrAHiddenBoardAsksNothing() = runTest {
        val (h, store) = tenMinutesBeforeMidnight(Stub())
        val watching = watch(store)
        store.miniGames.refreshSummariesIfStale()
        runCurrent()
        store.appDidBecomeActive()
        runCurrent()
        advanceTimeBy(61_000L)
        store.appDidBecomeActive()
        runCurrent()
        assertEquals(kinds, h.boards(), "같은 날인데 오갈 때마다 받는다")
        watching.cancel()
        runCurrent()
        advanceTimeBy(15 * 60_000L)
        store.appDidBecomeActive()
        runCurrent()
        assertEquals(kinds, h.boards(), "순위를 안 보는 사람에게 호출이 갔다")
    }

    /** 게임 화면: 도는 판을 건드리지 않게 끝난 뒤에, 그 게임의 순위와 어제 1등만 받는다. 게임 탭으로 돌아가면 나머지를 받는다. */
    @Test
    fun aGameScreenWaitsForTheRoundAndRefreshesItsOwnBoard() = runTest {
        val stub = Stub()
        val (h, store) = tenMinutesBeforeMidnight(stub)
        val hub = store.miniGames
        hub.openScreen(MiniGameKind.flappy)
        val watching = watch(store)
        assertEquals(1, h.boards())
        val winners = h.server.count("minigame_yesterday_winner")
        hub.controller!!.tap()
        assertTrue(hub.controller!!.isPlaying, "전제: 판이 돈다")
        stub.board = Stub.nobody
        advanceTimeBy(11 * 60_000L)
        runCurrent()
        assertEquals(1, h.boards(), "판이 도는데 순위를 받았다")
        hub.controller!!.abandon()
        advanceTimeBy(6_000L)
        runCurrent()
        assertEquals(2, h.boards())
        assertEquals(winners + 1, h.server.count("minigame_yesterday_winner"), "어제 1등이 그제 사람으로 남는다")
        assertNull(hub.myRank(MiniGameKind.flappy))
        watching.cancel()
        hub.closeScreen(MiniGameKind.flappy)
        runCurrent()
        val back = watch(store)
        assertEquals(2 + kinds, h.boards(), "게임 탭의 나머지 칸이 비어 있다")
        back.cancel()
    }

    /** 자정 직전에 물은 응답이 늦게 와도 새 날의 순위를 덮지 않는다. */
    @Test
    fun aLateAnswerFromYesterdayIsDropped() = runTest {
        val stub = Stub()
        val (_, store) = tenMinutesBeforeMidnight(stub)
        val hub = store.miniGames
        hub.boardDaySpread = { 5.0 }
        val watching = watch(store)
        hub.refreshSummariesIfStale()
        runCurrent()
        val gate = CompletableDeferred<Unit>()
        stub.board = Reply.Gate(gate, Stub.mine(30))
        advanceTimeBy(10 * 60_000L - 1_000L)
        val late = launch { hub.loadBoard(MiniGameKind.flappy, withWinner = false) }
        runCurrent()
        stub.board = Stub.nobody
        advanceTimeBy(8_000L)
        runCurrent()
        assertNull(hub.myRank(MiniGameKind.flappy), "전제: 새 날의 순위를 받았다")
        gate.complete(Unit)
        late.join()
        assertNull(hub.myRank(MiniGameKind.flappy), "늦게 온 어제 순위가 덮었다")
        assertEquals(false, hub.boards[MiniGameKind.flappy]?.loading)
        watching.cancel()
    }

    @Test
    fun theSpreadStaysWithinAMinuteAndDiffers() = runTest {
        val hub = GamesStore(StoreHarness(this) { null }.context).miniGames
        val spreads = List(200) { hub.boardDaySpread() }
        assertTrue(spreads.all { it in 5.0..45.0 })
        assertTrue(spreads.toSet().size > 100, "모두 같은 때에 부른다")
    }
}
