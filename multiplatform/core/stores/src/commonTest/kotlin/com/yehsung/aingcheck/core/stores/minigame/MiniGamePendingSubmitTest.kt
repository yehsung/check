// 원본: Tests/checkTests/V0339MiniGamePendingSubmitTests.swift @ 1a5eeca6 (재시작 보존 · TTL · 계정별 · 토큰 대기 FIFO · 백오프 · 모르는 status · no_token 되살림 · 잃은 판 안내)
package com.yehsung.aingcheck.core.stores.minigame

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.games.MemoryPrefs
import com.yehsung.aingcheck.core.stores.games.Reply
import com.yehsung.aingcheck.core.stores.games.StoreFixtures
import com.yehsung.aingcheck.core.stores.games.StoreHarness
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MiniGamePendingSubmitTest {
    private class Stub {
        var tokens = 0
        val submits = ArrayDeque<Reply>()
        val starts = ArrayDeque<Reply>()
        fun route(r: RecordedRequest): Reply? = when {
            r.rpcName == "minigame_start_round" -> {
                tokens += 1
                starts.removeFirstOrNull() ?: Reply.Json("""{"status":"ok","token":"t$tokens"}""")
            }
            r.rpcName == "minigame_submit_score" -> submits.removeFirstOrNull() ?: ok
            r.rpcName == "minigame_board" || r.rpcName == "minigame_yesterday_winner" -> Reply.Json("[]")
            r.path == "/rest/v1/profiles" && r.method == "GET" -> Reply.Json("""[{"minigame_public":true}]""")
            else -> null
        }

        companion object {
            val ok = Reply.Json("""{"status":"ok","best_score":13,"plays":1,"improved":true}""")
            fun status(s: String) = Reply.Json("""{"status":"$s"}""")
        }
    }

    private suspend fun TestScope.make(stub: Stub = Stub(), prefs: MemoryPrefs = MemoryPrefs()): Pair<StoreHarness, GamesMiniGameHub> {
        val h = StoreHarness(this, prefs = prefs, route = stub::route)
        h.signIn()
        return h to GamesMiniGameHub(h.context)
    }

    private fun StoreHarness.submitTokens(): List<String> =
        server.bodies("minigame_submit_score").map { Regex("\"p_token\":\"([^\"]+)\"").find(it)!!.groupValues[1] }

    private fun StoreHarness.submitScores(): List<Int> =
        server.bodies("minigame_submit_score").map { Regex("\"p_score\":(\\d+)").find(it)!!.groupValues[1].toInt() }

    private val key = GamesMiniGameHub.pendingKey(StoreFixtures.USER)

    /** 망 실패로 인편을 남기고 앱이 죽은 자리(첫 허브는 거둔다 — 타이머·메모리가 사라진다). 토큰은 t1. */
    private suspend fun TestScope.leaveOnePendingBehind(prefs: MemoryPrefs): StoreHarness {
        val stub = Stub()
        stub.submits += Reply.Offline
        val (h, hub) = make(stub, prefs)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        hub.recordScore(MiniGameKind.flappy, 11)
        runCurrent()
        assertEquals(listOf("t1"), hub.pendingSubmits.map { it.token }, "인편이 토큰과 함께 남지 않았다")
        assertNotNull(prefs.getString(key), "인편이 저장소에 없다 — 앱이 죽으면 점수가 사라진다")
        hub.reset()
        assertNotNull(prefs.getString(key), "reset 이 영속 인편을 지웠다")
        return h
    }

    @Test
    fun pendingSubmitsSurviveARestartAndResendWithTheSameToken() = runTest {
        val prefs = MemoryPrefs()
        leaveOnePendingBehind(prefs)
        val (h, restarted) = make(prefs = prefs)
        assertTrue(restarted.hasPendingSubmit(MiniGameKind.flappy), "재시작한 허브가 인편을 못 읽었다")
        assertEquals(11, restarted.pendingSubmit?.score)
        assertEquals(1, restarted.pendingSubmit?.attempts, "재시작이 백오프를 0 으로 되돌렸다")
        restarted.retryPendingSubmitIfAny()
        advanceUntilIdle()
        assertEquals(listOf("t1"), h.submitTokens(), "재시작 뒤 다른 토큰으로 나갔다 — 같은 토큰이어야 멱등이다")
        assertEquals(listOf(11), h.submitScores())
        assertEquals(emptyList(), restarted.pendingSubmits)
        assertNull(prefs.getString(key), "성공 뒤 저장소의 인편이 안 지워졌다")
        assertNull(restarted.submitNotice)
        // 인편이 비워진 뒤에야 다음 토큰.
        assertEquals(listOf("minigame_submit_score", "minigame_start_round"), h.gameRpcs().filter { it == "minigame_submit_score" || it == "minigame_start_round" })
    }

    /** 부르는 자리: 앱이 켜지면(GamesStore.appDidBecomeActive — PhoneAppModel.activateStores 가 부른다) 인편이 나간다. */
    @Test
    fun theAppBecomingActivePushesTheRestoredPending() = runTest {
        val prefs = MemoryPrefs()
        leaveOnePendingBehind(prefs)
        val stub = Stub()
        val h = StoreHarness(this, prefs = prefs, route = stub::route)
        h.signIn()
        val store = GamesStore(h.context)
        assertEquals(0, h.server.count("minigame_submit_score"), "전제: 아직 안 나갔다")
        store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(listOf("t1"), h.submitTokens())
        assertNull(prefs.getString(key))
    }

    /** 화면을 여는 것도 방아쇠다 — 선발급보다 먼저 인편이 나간다(반대면 인편의 토큰이 죽는다). */
    @Test
    fun openingTheScreenPushesThePendingBeforeAnyToken() = runTest {
        val prefs = MemoryPrefs()
        leaveOnePendingBehind(prefs)
        val (h, restarted) = make(prefs = prefs)
        restarted.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        assertEquals(listOf("minigame_submit_score", "minigame_start_round"), h.gameRpcs().filter { it == "minigame_submit_score" || it == "minigame_start_round" })
        assertEquals(listOf("t1"), h.submitTokens())
    }

    /**
     * 〔12-18 미니게임 끊긴 점수 · 대표 테트리스 446,568점〕 서버가 몇 시간 멈춘 사이 끝낸 판: 토큰은 30분이 지나 죽었지만 **같은 날**이면
     * 새 토큰을 받아 올린다(예전엔 30분에 버렸다). 재시작해도 남아 있다.
     */
    @Test
    fun aPendingWhoseTokenAgedOutIsResentWithAFreshTokenTheSameDay() = runTest {
        val prefs = MemoryPrefs()
        leaveOnePendingBehind(prefs)
        advanceTimeBy(4 * 3_600_000L)
        val stub = Stub().apply { tokens = 10 }
        val (h, restarted) = make(stub, prefs)
        restarted.retryPendingSubmitIfAny()
        advanceUntilIdle()
        assertEquals(listOf("t11"), h.submitTokens(), "죽은 토큰(t1)을 보냈거나 새 토큰으로 안 올렸다")
        assertEquals(listOf(11), h.submitScores())
        assertEquals(listOf("minigame_start_round", "minigame_submit_score"), h.gameRpcs().filter { it == "minigame_submit_score" || it == "minigame_start_round" }.take(2))
        assertEquals(emptyList(), restarted.pendingSubmits)
        assertNull(prefs.getString(key))
        assertNull(restarted.submitNotice, "올라갔는데 못 올렸다고 말했다")
    }

    /** 자정을 넘긴 판은 지금처럼 버리고 **한 번** 말한다(서버는 받은 날에 적는다 — 어제 판이 오늘 순위에 들어가지 않게). 14:05 에 끝낸 판 → 다음 날 00:10. */
    @Test
    fun aRoundFromBeforeMidnightIsDroppedAfterItAndToldOnce() = runTest {
        val prefs = MemoryPrefs()
        leaveOnePendingBehind(prefs)
        advanceTimeBy((10 * 3_600 + 5 * 60) * 1_000L)
        val (h, restarted) = make(prefs = prefs)
        restarted.retryPendingSubmitIfAny()
        advanceUntilIdle()
        assertEquals(emptyList(), restarted.pendingSubmits, "어제 판이 살아 있다")
        assertEquals(0, h.server.count("minigame_submit_score"), "어제 판을 보냈다")
        assertNull(prefs.getString(key), "저장소에 어제 인편이 남았다")
        assertNull(restarted.submitNotice, "화면이 없는데 안내를 세웠다")
        restarted.openScreen(MiniGameKind.flappy)
        // 〔12-18 맞춤 ⑧〕 맥 · 아이폰과 같은 글자.
        assertEquals(GamesMiniGameText.submitDayPassed, restarted.submitNotice)
        restarted.closeScreen(MiniGameKind.flappy)
        restarted.openScreen(MiniGameKind.flappy)
        assertNull(restarted.submitNotice, "두 번 말했다")
    }

    /** 기준선: 자정 5분 전(23:55)이면 살아 있다 — 위 시험의 버림이 날 때문임을 가른다. */
    @Test
    fun aRoundIsStillAliveJustBeforeMidnight() = runTest {
        val prefs = MemoryPrefs()
        leaveOnePendingBehind(prefs)
        advanceTimeBy((9 * 3_600 + 50 * 60) * 1_000L)
        val (h, restarted) = make(prefs = prefs)
        restarted.retryPendingSubmitIfAny()
        advanceUntilIdle()
        assertEquals(listOf(11), h.submitScores(), "rpcs=${h.server.requests.map { it.rpcName ?: it.path }} pending=${restarted.pendingSubmits} notice=${restarted.submitNotice}")
        assertEquals(emptyList(), restarted.pendingSubmits)
    }

    /** 기준선: 토큰 TTL 안(29분)이면 **같은 토큰**으로 보낸다(되돌리지 않는다 — 멱등). */
    @Test
    fun aPendingInsideTheTtlIsStillAlive() = runTest {
        val prefs = MemoryPrefs()
        leaveOnePendingBehind(prefs)
        advanceTimeBy(29 * 60_000L)
        val (h, restarted) = make(prefs = prefs)
        restarted.retryPendingSubmitIfAny()
        advanceUntilIdle()
        assertEquals(listOf("t1"), h.submitTokens())
    }

    /** 〔12-18〕 망이 돌아오면(PhoneAppModel.networkDidReturn → GamesStore.networkDidReturn) 백오프를 기다리지 않고 바로 민다. */
    @Test
    fun theNetworkReturningPushesThePending() = runTest {
        val prefs = MemoryPrefs()
        leaveOnePendingBehind(prefs)
        val stub = Stub()
        val h = StoreHarness(this, prefs = prefs, route = stub::route)
        h.signIn()
        val store = GamesStore(h.context)
        assertEquals(0, h.server.count("minigame_submit_score"), "전제: 아직 안 나갔다")
        store.networkDidReturn()
        advanceUntilIdle()
        assertEquals(listOf("t1"), h.submitTokens())
        assertNull(prefs.getString(key))
    }

    /** 오래 끊겨 [failures] 번 실패한 인편 하나(21번이면 다섯 분 간격, 12번이면 두 분 간격). */
    private suspend fun TestScope.longOutage(stub: Stub, failures: Int = 21): Pair<StoreHarness, GamesStore> {
        repeat(failures) { stub.submits += Reply.Offline }
        val h = StoreHarness(this, route = stub::route)
        h.signIn()
        val store = GamesStore(h.context)
        store.miniGames.openScreen(MiniGameKind.flappy)
        runCurrent()
        store.miniGames.recordScore(MiniGameKind.flappy, 11)
        runCurrent()
        while (stub.submits.isNotEmpty()) { advanceTimeBy(1_000L); runCurrent() }
        assertEquals(failures, store.miniGames.pendingSubmit?.attempts, "전제: 간격이 늘었다")
        return h to store
    }

    /** 오래 끊겨 백오프가 5분이어도, 망이 돌아오거나 앱으로 돌아오면 **그 자리에서** 같은 토큰으로 한 번만 올라간다. */
    @Test
    fun aReconnectReleasesTheLongBackoffAndSubmitsOnce() = runTest {
        for (signal in listOf<(GamesStore) -> Unit>({ it.networkDidReturn() }, { it.appDidBecomeActive() })) {
            val stub = Stub()
            val (h, store) = longOutage(stub)
            store.miniGames.retryPendingSubmitIfAny()
            runCurrent()
            assertEquals(21, h.server.count("minigame_submit_score"), "기준선: 다른 방아쇠는 백오프를 풀지 않는다")
            // 망 돌아옴 · 실시간 재연결 · 앱 복귀가 한꺼번에 와도 한 번이다.
            signal(store)
            store.networkDidReturn()
            store.networkDidReturn()
            runCurrent()
            assertEquals(22, h.server.count("minigame_submit_score"), "바로 안 올라갔거나 두 번 나갔다")
            assertEquals(setOf("t1"), h.submitTokens().toSet(), "다른 토큰으로 나갔다 — 같은 토큰이어야 두 번 올라가지 않는다")
            assertEquals(emptyList(), store.miniGames.pendingSubmits)
            store.networkDidReturn()
            advanceTimeBy(600_000L)
            runCurrent()
            assertEquals(22, h.server.count("minigame_submit_score"), "이미 올린 점수를 또 보냈다")
            store.miniGames.reset()
        }
    }

    /** 끊겼다 붙기를 1초마다 거듭해도 10초에 한 번만 두드리고, 그 사이의 신호를 잃지 않는다. */
    @Test
    fun aFlappingConnectionIsNotHammered() = runTest {
        val stub = Stub()
        val (h, store) = longOutage(stub)
        repeat(10) { stub.submits += Reply.Offline }
        val before = h.server.count("minigame_submit_score")
        repeat(30) { store.networkDidReturn(); runCurrent(); advanceTimeBy(1_000L); runCurrent() }
        val pushed = h.server.count("minigame_submit_score") - before
        assertTrue(pushed in 3..4, "30초에 $pushed 번 — 10초에 한 번이어야 한다")
        // 마지막 신호 뒤 망이 정말 이어졌다: 다섯 분이 아니라 간격이 끝나는 때 올라간다.
        stub.submits.clear()
        store.networkDidReturn()
        advanceTimeBy(10_100L)
        runCurrent()
        assertEquals(emptyList(), store.miniGames.pendingSubmits, "간격 안에 온 신호를 버렸다")
        store.miniGames.reset()
    }

    /** 끊긴 연결에 매달린 요청이 떠 있는 동안 망이 돌아왔다 — 그 요청이 실패해도 긴 간격을 또 기다리지 않는다. */
    @Test
    fun aRequestStuckAcrossTheReconnectDoesNotWaitOutTheLongBackoff() = runTest {
        val stub = Stub()
        val (h, store) = longOutage(stub, failures = 12)
        val gate = CompletableDeferred<Unit>()
        stub.submits += Reply.Gate(gate, Reply.Offline)
        advanceTimeBy(120_000L)
        runCurrent()
        assertTrue(store.miniGames.isSubmitting, "전제: 요청이 떠 있다")
        store.networkDidReturn()
        gate.complete(Unit)
        advanceTimeBy(31_000L)
        runCurrent()
        assertEquals(emptyList(), store.miniGames.pendingSubmits, "다시 이어졌는데 긴 간격을 기다린다")
        assertEquals(setOf("t1"), h.submitTokens().toSet())
        store.miniGames.reset()
    }

    /** 〔12-18〕 끊김이 길면 두드리는 간격을 늘린다 — 앞 세 번은 그대로(2 · 8 · 30초), 열 번을 넘기면 2분, 스무 번을 넘기면 5분. */
    @Test
    fun aLongOutageSlowsTheRetries() {
        assertEquals(listOf(2.0, 8.0, 30.0, 30.0), (1..4).map { GamesMiniGameHub.pendingRetryDelay(it) })
        assertEquals(30.0, GamesMiniGameHub.pendingRetryDelay(10), 0.0)
        assertEquals(120.0, GamesMiniGameHub.pendingRetryDelay(11), 0.0)
        assertEquals(120.0, GamesMiniGameHub.pendingRetryDelay(20), 0.0)
        assertEquals(300.0, GamesMiniGameHub.pendingRetryDelay(21), 0.0)
    }

    /** ★ 다른 계정 인편을 제출하지 않는다: 앞 사람의 키에 인편이 있어도 지금 계정은 안 본다 · 앞 사람의 값은 지우지도 않는다 · 나중에 그 사람이 돌아오면 이어서 올린다. */
    @Test
    fun anotherAccountsPendingIsNeverSubmitted() = runTest {
        val prefs = MemoryPrefs()
        leaveOnePendingBehind(prefs)
        val stored = requireNotNull(prefs.getString(key))
        // 그 인편이 앞 사람(OTHER)의 것인 자리 — 지금 로그인은 USER 다.
        val otherKey = GamesMiniGameHub.pendingKey(StoreFixtures.OTHER)
        prefs.remove(key)
        prefs.putString(otherKey, stored)
        val (h, hub) = make(prefs = prefs)
        assertFalse(hub.hasPendingSubmit(MiniGameKind.flappy), "다른 계정 인편이 보인다 — 남의 점수를 내 이름으로 올린다")
        hub.retryPendingSubmitIfAny()
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        assertEquals(0, h.server.count("minigame_submit_score"), "남의 인편을 제출했다")
        assertEquals(stored, prefs.getString(otherKey), "남의 인편을 지웠다")
    }

    /** 로그아웃: 메모리·타이머는 비우고 영속본은 남긴다 · 떠 있던 응답은 상태를 안 건드린다 · 백오프 타이머가 다음 세션으로 밀지 않는다. */
    @Test
    fun signOutClearsMemoryKeepsTheStoreAndStopsTheTimer() = runTest {
        val stub = Stub()
        val prefs = MemoryPrefs()
        val gate = CompletableDeferred<Unit>()
        stub.submits += Reply.Gate(gate, Stub.ok)
        val (h, hub) = make(stub, prefs)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        hub.recordScore(MiniGameKind.flappy, 5)
        runCurrent()
        assertEquals(1, h.server.count("minigame_submit_score"))
        h.sessionStore.signOut()
        runCurrent()
        hub.reset()
        assertEquals(emptyList(), hub.pendingSubmits, "로그아웃했는데 메모리에 앞 사람의 인편이 남았다")
        gate.complete(Unit)
        runCurrent()
        assertNotNull(prefs.getString(key), "늦게 온 응답이 reset 뒤 영속본을 건드렸다(같은 사람이 돌아오면 token_used 로 접힌다)")
        assertEquals(emptyList(), h.achievementRefreshes, "reset 뒤 닿은 응답이 상태를 건드렸다")
        advanceTimeBy(5 * 60_000L)
        runCurrent()
        assertEquals(1, h.server.count("minigame_submit_score"), "로그아웃 뒤에도 타이머가 밀었다")
    }

    /** 토큰을 기다리는 인편들은 순서대로 토큰을 받아 나간다 — 기다리는 인편마다 토큰을 청하면 서로의 토큰을 죽인다. 살아 있는 판 칸으로 가지 않는다. */
    @Test
    fun waitingScoresTakeArrivingTokensInOrder() = runTest {
        val stub = Stub()
        val first = CompletableDeferred<Unit>()
        stub.starts += Reply.Gate(first, Reply.Json("""{"status":"ok","token":"t1"}"""))
        val second = CompletableDeferred<Unit>()
        stub.starts += Reply.Gate(second, Reply.Json("""{"status":"ok","token":"t2"}"""))
        val submitGate = CompletableDeferred<Unit>()
        stub.submits += Reply.Gate(submitGate, Stub.ok)
        val (h, hub) = make(stub)
        hub.beginRound(MiniGameKind.flappy)
        runCurrent()
        assertEquals(1, h.server.count("minigame_start_round"), "전제: 판 시작이 토큰을 청했다")
        hub.recordScore(MiniGameKind.flappy, 4)
        hub.recordScore(MiniGameKind.flappy, 6)
        runCurrent()
        assertEquals(listOf(4, 6), hub.pendingSubmits.map { it.score })
        assertEquals(1, h.server.count("minigame_start_round"), "기다리는 인편마다 토큰을 청했다")
        first.complete(Unit)
        runCurrent()
        assertEquals(listOf(4), h.submitScores(), "도착한 토큰으로 앞 인편이 나가지 않았다")
        assertNull(hub.roundToken, "기다리는 점수가 있는데 토큰이 판 칸으로 갔다")
        assertEquals(1, h.server.count("minigame_start_round"), "앞 인편이 끝나기 전에 뒤 인편의 토큰을 청했다")
        submitGate.complete(Unit)
        runCurrent()
        assertEquals(2, h.server.count("minigame_start_round"), "앞 인편이 끝났는데 뒤 인편의 토큰을 안 청한다")
        second.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf("t1", "t2"), h.submitTokens())
        assertEquals(listOf(4, 6), h.submitScores())
        assertEquals(emptyList(), hub.pendingSubmits)
    }

    /** 토큰도 왕복도 없이 끝난 판: 인편으로 남고, 토큰 요청이 실패하면 백오프 뒤 다시 청해서 결국 올라간다. */
    @Test
    fun aRoundThatEndsWithNoTokenAndNoRequestInFlightStillGetsUploaded() = runTest {
        val stub = Stub()
        stub.starts += Reply.Offline
        val (h, hub) = make(stub)
        hub.recordScore(MiniGameKind.flappy, 8)
        assertEquals(GamesMiniGameText.submitRetrying, hub.submitNotice, "토큰 없는 판의 문구가 '올리는 중'이 아니다")
        runCurrent()
        assertEquals(1, h.server.count("minigame_start_round"), "기다리는 점수를 위해 토큰을 청하지 않는다")
        advanceTimeBy(1_900)
        runCurrent()
        assertEquals(1, h.server.count("minigame_start_round"), "백오프 전에 다시 청했다")
        advanceUntilIdle()
        assertEquals(listOf(8), h.submitScores(), "도착한 토큰으로 점수가 나가지 않았다")
        assertEquals(emptyList(), hub.pendingSubmits)
        assertNull(hub.submitNotice)
    }

    /** 모르는 status: 점수를 버리지 않되 타이머로 두드리지 않고, 방아쇠에서만 다시 보낸다. 꼬리도 방아쇠가 아니다. */
    @Test
    fun anUnknownStatusKeepsTheScoreButDoesNotHammer() = runTest {
        val stub = Stub()
        stub.submits += Stub.status("banana")
        val (h, hub) = make(stub)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        hub.recordScore(MiniGameKind.flappy, 17)
        advanceUntilIdle()
        assertEquals(GamesMiniGameText.submitRetrying, hub.submitNotice)
        assertEquals(listOf("t1"), hub.pendingSubmits.map { it.token }, "모르는 status 에 점수를 버렸다")
        assertEquals(1, h.server.count("minigame_submit_score"), "모르는 status 를 타이머로 두드린다")
        assertEquals(1, h.server.count("minigame_start_round"))
        hub.retryPendingSubmitIfAny(fromTrigger = false)
        advanceUntilIdle()
        assertEquals(1, h.server.count("minigame_submit_score"), "꼬리가 붙든 인편을 풀었다 — 응답이 곧 다음 제출을 부르는 고리다")
        hub.retryPendingSubmitIfAny()
        advanceUntilIdle()
        assertEquals(listOf("t1", "t1"), h.submitTokens(), "방아쇠에서도 다시 안 나간다")
    }

    /** `no_token` 은 점수를 버리지 않고 새 토큰으로 한 번 다시 올린다 — 아직 올릴 수 있는데 못 올렸다고 말하지 않는다. */
    @Test
    fun aDeadTokenIsRecoveredOnceWithAFreshToken() = runTest {
        val stub = Stub()
        stub.submits += Stub.status("no_token")
        val gate = CompletableDeferred<Unit>()
        stub.submits += Reply.Gate(gate, Stub.ok)
        val (h, hub) = make(stub)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        hub.recordScore(MiniGameKind.flappy, 13)
        runCurrent()
        assertEquals(listOf("t1", "t2"), h.submitTokens(), "새 토큰으로 다시 보내지 않았다")
        assertEquals(listOf(13, 13), h.submitScores())
        assertEquals(GamesMiniGameText.submitRetrying, hub.submitNotice, "아직 올릴 수 있는데 못 올렸다고 말했다")
        assertTrue(hub.pendingSubmit?.recoveredFromDeadTokenOnce == true)
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(emptyList(), hub.pendingSubmits)
        assertNull(hub.submitNotice, "올라갔는데 문구가 남았다")
    }

    /** 〔12-18〕 `token_expired` 도 한 번 되살린다(오래 끊긴 뒤 30분을 넘긴 토큰 — 그 판은 그날 안이면 새 토큰으로 올라간다). */
    @Test
    fun anExpiredTokenIsRecoveredOnceWithAFreshToken() = runTest {
        val stub = Stub()
        stub.submits += Stub.status("token_expired")
        val (h, hub) = make(stub)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        hub.recordScore(MiniGameKind.flappy, 13)
        advanceUntilIdle()
        assertEquals(listOf("t1", "t2"), h.submitTokens(), "새 토큰으로 다시 보내지 않았다")
        assertEquals(listOf(13, 13), h.submitScores())
        assertEquals(emptyList(), hub.pendingSubmits)
        assertNull(hub.submitNotice, "올라갔는데 문구가 남았다")
    }

    /** 되살리기는 한 번뿐이고 재시작으로 새로 생기지 않는다 — 두 번째 `no_token` 은 인편을 놓아 주고 사실대로 말한다(안 놓으면 그 게임의 선발급이 영영 막힌다). */
    @Test
    fun aDeadTokenIsNotRecoveredTwiceEvenAcrossARestart() = runTest {
        val stub = Stub()
        val prefs = MemoryPrefs()
        stub.submits += Stub.status("no_token")
        stub.submits += Reply.Offline
        val (_, hub) = make(stub, prefs)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        hub.recordScore(MiniGameKind.flappy, 9)
        runCurrent()
        assertTrue(hub.pendingSubmit?.recoveredFromDeadTokenOnce == true, "전제: 한 번 되살렸다")
        hub.reset()
        val second = Stub()
        second.submits += Stub.status("no_token")
        val (h2, restarted) = make(second, prefs)
        assertTrue(restarted.hasPendingSubmit(MiniGameKind.flappy))
        assertTrue(restarted.pendingSubmit?.recoveredFromDeadTokenOnce == true, "재시작이 되살리기 기회를 새로 줬다")
        restarted.retryPendingSubmitIfAny()
        advanceUntilIdle()
        assertEquals(1, h2.server.count("minigame_submit_score"))
        assertEquals(emptyList(), restarted.pendingSubmits, "두 번째 no_token 에도 인편을 붙들었다")
        assertEquals(GamesMiniGameText.submitTokenDead, restarted.submitNotice)
    }

    /** 죽자마자 다시 시작해도 앞 판의 토큰이 죽지 않는다(실사용에서 13점을 잃은 순서) · 토큰 없이 시작한 다음 판도 뒤따라 올라간다. */
    @Test
    fun replayingTheInstantYouDieNeverKillsThePreviousRoundsToken() = runTest {
        val stub = Stub()
        val gate = CompletableDeferred<Unit>()
        stub.submits += Reply.Gate(gate, Stub.ok)
        val (h, hub) = make(stub)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        hub.recordScore(MiniGameKind.flappy, 13)
        runCurrent()
        hub.beginRound(MiniGameKind.flappy)
        runCurrent()
        assertEquals(1, h.server.count("minigame_start_round"), "제출이 왕복 중인데 start_round 가 나갔다")
        hub.recordScore(MiniGameKind.flappy, 20) // 다음 판도 즉사 — 토큰 없이 끝났다
        runCurrent()
        assertEquals(listOf(13, 20), hub.pendingSubmits.map { it.score })
        assertEquals(1, h.server.count("minigame_start_round"), "앞 인편이 살아 있는데 뒤 인편의 토큰을 청했다")
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf(13, 20), h.submitScores())
        assertEquals(listOf("t1", "t2"), h.submitTokens())
        assertEquals(emptyList(), hub.pendingSubmits)
    }

    /** 깨진 저장값·모르는 게임 줄은 앱을 죽이지 않고 없는 것으로 친다. */
    @Test
    fun aBrokenStoreIsTreatedAsEmpty() = runTest {
        val prefs = MemoryPrefs()
        prefs.putString(key, "not json")
        val (h, hub) = make(prefs = prefs)
        assertFalse(hub.hasPendingSubmit(MiniGameKind.flappy))
        hub.retryPendingSubmitIfAny()
        advanceUntilIdle()
        assertEquals(0, h.server.count("minigame_submit_score"))
    }

    /** 공개를 끈 사람은 인편이 생기지 않는다 · 저장소도 그대로 비어 있다. */
    @Test
    fun aPrivatePlayerLeavesNoPending() = runTest {
        val prefs = MemoryPrefs()
        val h = StoreHarness(this, prefs = prefs) { r ->
            if (r.path == "/rest/v1/profiles" && r.method == "GET") Reply.Json("""[{"minigame_public":false}]""") else Stub().route(r)
        }
        h.signIn()
        val hub = GamesMiniGameHub(h.context)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        hub.recordScore(MiniGameKind.flappy, 7)
        advanceUntilIdle()
        assertEquals(emptyList(), hub.pendingSubmits)
        assertNull(prefs.getString(key))
    }

    // ---------------------------------------------------------------- 〔12-18 맞춤 · 맥 · 아이폰 b9657ec20 과 같은 규칙〕

    /** ③ 인편 토큰은 29분(TTL − 1분)에 늙었다고 본다 — 29분 1초 뒤엔 새 토큰으로 · 기준선 28분 59초엔 같은 토큰(t1)으로. */
    @Test
    fun aTokenIsTreatedAsStaleAt29Minutes() = runTest {
        for ((wait, expectFresh) in listOf(29 * 60 + 1 to true, 28 * 60 + 59 to false)) {
            val prefs = MemoryPrefs()
            leaveOnePendingBehind(prefs)
            advanceTimeBy(wait * 1_000L)
            val (h, restarted) = make(Stub().apply { tokens = 10 }, prefs)
            restarted.retryPendingSubmitIfAny()
            advanceUntilIdle()
            val sent = h.submitTokens()
            assertEquals(1, sent.size, "${wait}초")
            assertEquals(expectFresh, sent.single() != "t1", "${wait}초 — 보낸 토큰 ${sent.single()}")
            assertEquals(emptyList(), restarted.pendingSubmits)
        }
    }

    /**
     * ⑥ 보내기 **바로 직전** 자정 확인: 밀기는 자정 전에 통과했는데 보내는 순간 날이 바뀌었다 → 서버에 안 보내고 버리며, 다음에 화면을 열면
     * '그사이 날짜가 바뀌었어요'. 밀기(버림)를 거치지 않고 보내 그 사이를 재현한다. 기준선: 같은 인편을 자정 전에 보내면 올라간다.
     */
    @Test
    fun theDayIsCheckedRightBeforeSending() = runTest {
        for (crossMidnight in listOf(true, false)) {
            val prefs = MemoryPrefs()
            leaveOnePendingBehind(prefs)
            val (h, restarted) = make(prefs = prefs)
            assertTrue(restarted.hasPendingSubmit(MiniGameKind.flappy), "전제: 인편을 읽었다")
            val entry = requireNotNull(restarted.pendingSubmit)
            // 14:05 판 → 다음 날 00:00:05 (기준선: 23:59:00).
            advanceTimeBy(if (crossMidnight) (9 * 3_600 + 55 * 60 + 5) * 1_000L else (9 * 3_600 + 54 * 60) * 1_000L)
            restarted.performSubmit(entry)
            runCurrent()
            if (crossMidnight) {
                assertEquals(0, h.server.count("minigame_submit_score"), "자정을 넘긴 판을 보냈다")
                assertEquals(emptyList(), restarted.pendingSubmits, "자정을 넘긴 인편이 남았다")
                restarted.openScreen(MiniGameKind.flappy)
                assertEquals(GamesMiniGameText.submitDayPassed, restarted.submitNotice)
            } else {
                assertEquals(listOf("t1"), h.submitTokens(), "기준선: 자정 전이면 같은 토큰으로 올라간다")
            }
            restarted.reset()
        }
    }

    /**
     * ⑦ 백오프가 그 KST 날의 끝을 넘기면 끝 30초 전에 한 번 더 본다 — 23:58 에 5분 백오프를 받은 판이 23:59:30 에 다시 나가 올라간다.
     * 옛 규칙이면 자정을 넘기는 재시도는 안 잡아 23:58 한 번에서 끝났다(자정에 버려짐).
     */
    @Test
    fun aBackoffPastMidnightGetsALastChanceAt235930() = runTest {
        val prefs = MemoryPrefs()
        // 23:57 에 끝낸 판(토큰 t1 · 망 실패로 남음).
        val first = Stub()
        first.submits += Reply.Offline
        val (_, hub) = make(first, prefs)
        advanceTimeBy((9 * 3_600 + 52 * 60) * 1_000L) // 14:05 → 23:57
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        hub.recordScore(MiniGameKind.flappy, 11)
        runCurrent()
        hub.reset()
        // 끊김이 길었다 — 실패 수 25(다음 망 실패 뒤 백오프 5분).
        prefs.putString(key, requireNotNull(prefs.getString(key)).replace("\"attempts\":1", "\"attempts\":25"))
        advanceTimeBy(60_000L) // 23:58
        val stub = Stub()
        stub.submits += Reply.Offline
        val (h, restarted) = make(stub, prefs)
        assertTrue(restarted.hasPendingSubmit(MiniGameKind.flappy), "전제: 인편을 읽었다")
        assertEquals(25, restarted.pendingSubmit?.attempts, "전제: 실패 수를 읽었다")
        restarted.retryPendingSubmitIfAny()
        runCurrent()
        assertEquals(1, h.server.count("minigame_submit_score"), "전제: 23:58 에 한 번 실패")
        advanceTimeBy(89_000L) // 23:59:29
        runCurrent()
        assertEquals(1, h.server.count("minigame_submit_score"), "마지막 기회보다 먼저 나갔다")
        advanceTimeBy(2_000L) // 23:59:31
        runCurrent()
        assertEquals(2, h.server.count("minigame_submit_score"), "자정 30초 전 마지막 기회에 안 나갔다")
        assertEquals(listOf("t1", "t1"), h.submitTokens())
        assertEquals(emptyList(), restarted.pendingSubmits)
    }
}
