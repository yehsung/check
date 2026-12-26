// 원본: Tests/CheckMobileKitTests/GamesTetrisWiringTests.swift:451-864(인편 · too_fast · token_used · 밀려난 인편) ·
//       GamesStoreScenarioTests.swift:134-220(토큰 선발급 · 늦은 응답) · Tests/checkTests/V0339MiniGamePendingSubmitTests.swift:250-260(되보낼·못 올릴 status 는 겹치지 않는다) @ 1b8260d · 기억 minigame-round-token-race
// G §2-3 W2-e ①: 라운드 토큰 경합 — **그 게임의 제출(인편)이 살아 있는 동안 그 게임의 `start_round` 는 나가지 않는다.**
package com.yehsung.aingcheck.core.stores.minigame

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.games.GamesPlayController
import com.yehsung.aingcheck.core.stores.games.Reply
import com.yehsung.aingcheck.core.stores.games.StoreHarness
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MiniGameRoundTokenRaceTest {
    /** 미니게임 스텁: start_round 는 차례로 t1·t2… 를 주고, submit 은 [submits] 큐(비면 ok), 공개 여부는 [public]. */
    private class Minigame {
        var tokens = 0
        val submits = ArrayDeque<Reply>()
        var startGate: CompletableDeferred<Unit>? = null
        var startReply: ((Int) -> Reply)? = null
        var public: Reply = Reply.Json("""[{"minigame_public":true}]""")

        fun route(r: RecordedRequest): Reply? = when {
            r.rpcName == "minigame_start_round" -> {
                tokens += 1
                val n = tokens
                val reply = startReply?.invoke(n) ?: Reply.Json("""{"status":"ok","token":"t$n"}""")
                val gate = startGate
                if (gate != null) {
                    startGate = null
                    Reply.Gate(gate, reply)
                } else reply
            }
            r.rpcName == "minigame_submit_score" -> submits.removeFirstOrNull() ?: ok()
            r.rpcName == "minigame_board" -> Reply.Json("[]")
            r.rpcName == "minigame_yesterday_winner" -> Reply.Json("[]")
            r.path == "/rest/v1/profiles" && r.method == "GET" -> public
            else -> null
        }

        companion object {
            fun ok(best: Int = 13) = Reply.Json("""{"status":"ok","best_score":$best,"plays":1,"improved":true}""")
            fun status(s: String) = Reply.Json("""{"status":"$s"}""")
        }
    }

    private suspend fun TestScope.open(stub: Minigame = Minigame(), phone: Boolean = false): Pair<StoreHarness, GamesMiniGameHub> {
        val h = StoreHarness(this, route = stub::route)
        h.signIn()
        val hub = GamesMiniGameHub(h.context)
        hub.phonePauseRules = phone
        return h to hub
    }

    private fun StoreHarness.minigameRpcs(): List<String> = gameRpcs().filter { it == "minigame_start_round" || it == "minigame_submit_score" }

    private fun StoreHarness.submitTokens(): List<String> =
        server.bodies("minigame_submit_score").map { Regex("\"p_token\":\"([^\"]+)\"").find(it)!!.groupValues[1] }

    /**
     * ★ 핵심 경합: 제출이 왕복 중인 동안 사람이 결과 카드를 눌러 새 판을 시작해도(onStarted → beginRound) · 강제 선발급이 와도
     * `start_round` 는 **0건**이다 — 서버가 미사용 행을 갈아 끼워 제출이 든 토큰이 그 자리에서 죽기 때문이다(0.3.38 신고 여섯 판 no_token).
     * 제출이 끝난 **뒤에야** 다음 토큰을 받는다.
     */
    @Test
    fun startRoundNeverGoesOutWhileTheSubmitIsOnTheWire() = runTest {
        val stub = Minigame()
        val gate = CompletableDeferred<Unit>()
        stub.submits += Reply.Gate(gate, Minigame.ok())
        val (h, hub) = open(stub)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        assertEquals("t1", hub.roundToken, "화면을 열면 토큰을 미리 받는다")

        hub.recordScore(MiniGameKind.flappy, 13)
        runCurrent()
        assertEquals(listOf("minigame_start_round", "minigame_submit_score"), h.minigameRpcs())
        assertNotNull(hub.pendingSubmit, "제출 전에 인편에 적는다")

        // 제출이 떠 있는 동안: 새 판 시작 · 강제 선발급 · (갈아 끼우는 게임이면) 판 도중 감시 — 셋 다 start_round 를 내지 않는다.
        hub.beginRound(MiniGameKind.flappy)
        hub.prefetchRoundToken(MiniGameKind.flappy)
        hub.keepRoundTokenFresh(MiniGameKind.flappy)
        advanceTimeBy(5_000)   // 요청 상한(15초)보다 짧게 — 그 사이 다른 일이 나가는지만 본다
        runCurrent()
        assertEquals(listOf("minigame_start_round", "minigame_submit_score"), h.minigameRpcs(), "인편이 살아 있는 동안 start_round 0건")
        assertNull(hub.roundToken)

        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf("minigame_start_round", "minigame_submit_score", "minigame_start_round"), h.minigameRpcs(),
            "제출이 끝난 뒤에야 다음 토큰")
        assertNull(hub.pendingSubmit)
        assertEquals("t2", hub.roundToken)
        assertEquals(listOf("t1"), h.submitTokens(), "한 토큰에 한 점수")
        h.assertClean()
    }

    /** 기준선(다른 입력 — 인편 없음 · 토큰 없음): 같은 `beginRound` 가 이번에는 start_round 를 낸다. 위 시험의 0건은 인편 가드 덕이다. */
    @Test
    fun withoutAPendingSubmitBeginRoundRequestsAToken() = runTest {
        val stub = Minigame()
        stub.startReply = { n -> if (n == 1) Minigame.status("invalid") else Reply.Json("""{"status":"ok","token":"t$n"}""") }
        val (h, hub) = open(stub)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        assertNull(hub.roundToken, "첫 토큰은 거절됐다")
        hub.beginRound(MiniGameKind.flappy)
        advanceUntilIdle()
        assertEquals(listOf("minigame_start_round", "minigame_start_round"), h.minigameRpcs())
        assertEquals("t2", hub.roundToken)
    }

    /** 네트워크로 실패한 제출은 **남는다** — 그 사이 선발급은 막히고, 백오프 뒤 **같은 토큰으로** 한 번 더 보낸다. 방아쇠도 백오프가 지나면 같은 길이다(앱 복귀 · 망 돌아옴만 백오프를 푼다 — MiniGamePendingSubmitTest). */
    @Test
    fun aNetworkFailureKeepsThePendingSubmitAndBlocksTheNextTokenUntilItIsRetried() = runTest {
        val stub = Minigame()
        stub.submits += Reply.Offline
        val (h, hub) = open(stub)
        hub.openScreen(MiniGameKind.tetris)
        advanceUntilIdle()
        hub.recordScore(MiniGameKind.tetris, 4200)
        runCurrent()
        assertEquals(GamesMiniGameText.submitRetrying, hub.submitNotice, "인편이 살아 있는 동안은 '못 올렸어요'가 아니다")
        assertEquals("t1", hub.pendingSubmit?.token, "인편이 남는다")
        assertEquals(listOf("minigame_start_round", "minigame_submit_score"), h.minigameRpcs(),
            "실패 꼬리의 선발급도 인편 가드에 막힌다(받으면 인편의 토큰이 죽는다)")

        hub.retryPendingSubmitIfAny()   // 화면 열기 같은 방아쇠 — 백오프 2초 안이라 아직 안 나간다
        runCurrent()
        assertEquals(listOf("t1"), h.submitTokens())
        advanceUntilIdle()
        assertEquals(listOf("t1", "t1"), h.submitTokens(), "같은 토큰으로 한 번 더")
        assertNull(hub.pendingSubmit)
        assertNull(hub.submitNotice)
        assertEquals(listOf("minigame_start_round", "minigame_submit_score", "minigame_submit_score", "minigame_start_round"), h.minigameRpcs())
        assertEquals(listOf("tetris"), h.achievementRefreshes, "판이 서버에 남은 직후 일일 미션 한 번")
        h.assertClean()
    }

    /** `too_fast` 는 거절이 아니다 — 인편을 남기고 눈먼 지연(2초) 뒤 **같은 토큰으로** 되보낸다. 그 사이 start_round 0건. */
    @Test
    fun tooFastIsRetriedWithTheSameTokenAfterBlindDelays() = runTest {
        val stub = Minigame()
        stub.submits += Minigame.status("too_fast")
        stub.submits += Minigame.ok(best = 7)
        val (h, hub) = open(stub)
        hub.openScreen(MiniGameKind.timingBar)
        advanceUntilIdle()
        hub.recordScore(MiniGameKind.timingBar, 7)
        runCurrent()
        assertEquals(GamesMiniGameText.submitRetrying, hub.submitNotice, "기다리는 동안은 '올리는 중'")
        advanceTimeBy(1_900)
        runCurrent()
        assertEquals(1, h.server.count("minigame_submit_score"), "2초 전에는 안 보낸다")
        advanceTimeBy(200)
        advanceUntilIdle()
        assertEquals(listOf("t1", "t1"), h.submitTokens())
        assertNull(hub.pendingSubmit)
        assertNull(hub.submitNotice)
        assertEquals(listOf("minigame_start_round", "minigame_submit_score", "minigame_submit_score", "minigame_start_round"), h.minigameRpcs())
    }

    /**
     * 되보내기 간격은 2 · 8 · 30 · 30… 이다(눈먼 고정 표 — 서버 숫자로 계산하지 않는다). 그 동안 start_round 0건.
     * 판 도중 토큰을 갈아 끼운 직후 끝난 길건너 판은 하한까지 몇 분이 걸리므로 맥처럼 TTL 까지 기다린다. **상한은 TTL 이다**: 30분이 지나면 놓아 주고 사실대로 말한다.
     */
    @Test
    fun tooFastBacksOffOnTheFixedTableUntilTheTtl() = runTest {
        val stub = Minigame()
        val at = mutableListOf<Long>()
        repeat(200) { stub.submits += Minigame.status("too_fast") }
        val (h, hub) = StoreHarness(this) { r ->
            if (r.rpcName == "minigame_submit_score") at += testScheduler.currentTime
            stub.route(r)
        }.let { it.signIn(); it to GamesMiniGameHub(it.context) }
        hub.openScreen(MiniGameKind.timingBar)
        advanceUntilIdle()
        val t0 = testScheduler.currentTime
        hub.recordScore(MiniGameKind.timingBar, 7)
        advanceTimeBy(29 * 60_000L)
        runCurrent()
        val gaps = at.zipWithNext { a, b -> (b - a) / 1000 }
        assertEquals(listOf(2L, 8L, 30L, 30L), gaps.take(4), "간격이 고정 표가 아니다: $gaps")
        assertTrue(gaps.all { it <= 30 }, "30초보다 벌어졌다(too_fast 는 끊김이 아니다): $gaps")
        assertTrue(at.last() - t0 < GamesMiniGameHub.pendingSubmitTtlSeconds.toLong() * 1000, "TTL 을 넘겨 보냈다")
        assertEquals(1, h.server.count("minigame_start_round"), "되보내는 동안 start_round 0건")
        // 〔12-18〕 토큰이 30분을 넘기면 버리지 않고 새 토큰을 받아 같은 점수를 다시 보낸다(그날 안).
        advanceTimeBy(2 * 60_000L)
        runCurrent()
        assertEquals(2, h.server.count("minigame_start_round"), "30분을 넘긴 토큰 대신 새 토큰을 받지 않았다")
        assertEquals(7, hub.pendingSubmit?.score, "그날 안의 판을 버렸다")
        assertTrue(Regex("\"p_token\":\"t2\"").containsMatchIn(h.server.bodies("minigame_submit_score").last()), "새 토큰으로 보내지 않았다")
    }

    /** `token_used` 는 **성공이다**(응답만 유실된 첫 제출의 재시도) — "못 올렸어요" 로 그리지 않는다. */
    @Test
    fun tokenUsedIsASuccess() = runTest {
        val stub = Minigame()
        stub.submits += Reply.Json("""{"status":"token_used","best_score":20}""")
        val (h, hub) = open(stub)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        hub.recordScore(MiniGameKind.flappy, 13)
        advanceUntilIdle()
        assertNull(hub.submitNotice)
        assertNull(hub.pendingSubmit)
        assertEquals(20L, hub.best(MiniGameKind.flappy), "서버가 확정한 최고를 로컬에도 올린다")
        assertEquals(listOf("flappy"), h.achievementRefreshes)
    }

    /** 늦게 온 옛 토큰 응답은 새 토큰을 덮지 않는다(세대 가드) — 내 뒤에 나간 요청이 있었다면 내 토큰은 이미 죽었다. */
    @Test
    fun aLateTokenResponseNeverOverwritesTheNewerOne() = runTest {
        val stub = Minigame()
        val slow = CompletableDeferred<Unit>()
        stub.startGate = slow
        val (h, hub) = open(stub)
        // advanceUntilIdle 이 아니다 — 그것은 요청 상한(30초)까지 시간을 당겨 막힌 첫 왕복을 시간 초과로 끝낸다(늦은 응답이 안 온다).
        hub.openScreen(MiniGameKind.flappy)
        runCurrent()
        assertNull(hub.roundToken, "첫 왕복이 아직 안 끝났다")
        assertEquals(MiniGameKind.flappy, hub.roundTokenInFlightKind)
        // 다른 게임 화면으로 넘어가며 새 토큰을 청했다 — 앞 요청의 세대가 밀린다.
        hub.prefetchRoundToken(MiniGameKind.tetris)
        runCurrent()
        assertEquals("t2", hub.roundToken)
        slow.complete(Unit)
        runCurrent()
        assertEquals(2, h.server.count("minigame_start_round"))
        assertEquals("t2", hub.roundToken, "늦게 온 t1 은 버린다")
        assertEquals(MiniGameKind.tetris, hub.roundTokenKind)
    }

    /** 왕복 중에 끝난 판(즉사)은 **또 청하지 않고** 그 응답을 기다렸다 올라간다 — 또 청하면 앞 요청이 벌어 둔 여유를 버린다. 토큰은 살아 있는 판 칸이 아니라 인편이 받는다. */
    @Test
    fun aRoundThatEndsWhileTheTokenIsInFlightTakesThatToken() = runTest {
        val stub = Minigame()
        val slow = CompletableDeferred<Unit>()
        stub.startGate = slow
        val (h, hub) = open(stub)
        hub.openScreen(MiniGameKind.flappy)
        runCurrent()
        hub.recordScore(MiniGameKind.flappy, 3)
        runCurrent()
        assertEquals(GamesMiniGameText.submitRetrying, hub.submitNotice)
        assertEquals(1, h.server.count("minigame_start_round"), "왕복 중인데 또 청했다")
        assertEquals(0, h.server.count("minigame_submit_score"))
        assertNull(hub.pendingSubmit?.token, "토큰을 기다리는 인편이다")
        slow.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf("t1"), h.submitTokens(), "도착한 토큰이 인편으로 가지 않았다")
        assertNull(hub.pendingSubmit)
        assertEquals("t2", hub.roundToken, "인편이 비워진 뒤에야 다음 판 토큰")
    }

    /** 되보낼 status 와 영영 못 올릴 status 는 **겹칠 수 없다** — 겹치면 앞선 갈래가 뒤를 조용히 삼킨다(Swift 짝 시험 그대로). */
    @Test
    fun retryableAndTerminalStatusesNeverOverlap() {
        assertEquals(emptySet(), GamesMiniGameHub.retryableSubmitStatuses intersect GamesMiniGameHub.terminalSubmitStatuses)
        assertEquals(emptySet(), GamesMiniGameHub.retryableSubmitStatuses intersect GamesMiniGameHub.deadTokenStatuses)
        assertTrue(GamesMiniGameHub.terminalSubmitStatuses.containsAll(GamesMiniGameHub.deadTokenStatuses), "죽은 토큰 거절은 인편도 지운다")
        assertTrue("token_used" !in GamesMiniGameHub.terminalSubmitStatuses, "token_used 는 성공이다")
        assertEquals(listOf(2.0, 8.0, 30.0), GamesMiniGameHub.pendingRetryDelaysSeconds, "눈먼 고정 표")
    }

    /** 호출자 쪽 거절(`unauthorized`·`no_profile`)도 인편을 지운다(안 지우면 앱을 켤 때마다 영원히 다시 보낸다) · 토큰이 죽은 거절은 문장을 가른다. `no_token` 은 한 번 되살린다 — MiniGamePendingSubmitTest. */
    @Test
    fun terminalRefusalsReleaseThePendingAndDeadTokensSayWhatHappened() = runTest {
        for ((status, notice) in listOf(
            "unauthorized" to GamesMiniGameText.submitRefused,
            "no_profile" to GamesMiniGameText.submitRefused,
            // 〔12-18〕 `token_expired` 는 `no_token` 처럼 한 번 되살린다 — MiniGamePendingSubmitTest.anExpiredTokenIsRecoveredOnceWithAFreshToken.
        )) {
            val stub = Minigame()
            stub.submits += Minigame.status(status)
            val (h, hub) = open(stub)
            hub.openScreen(MiniGameKind.flappy)
            advanceUntilIdle()
            hub.recordScore(MiniGameKind.flappy, 5)
            advanceUntilIdle()
            assertEquals(notice, hub.submitNotice, status)
            assertNull(hub.pendingSubmit, "$status — 인편을 지운다")
            assertEquals(2, h.server.count("minigame_start_round"), "$status — 다음 토큰을 받는다")
            hub.retryPendingSubmitIfAny()
            advanceUntilIdle()
            assertEquals(1, h.server.count("minigame_submit_score"), "$status — 복귀해도 다시 보내지 않는다")
        }
    }

    /**
     * 인편은 대기열이다 — 다른 게임의 판이 끝나도 앞 판이 **밀려나지 않는다**(예전 칸 하나는 앞 판을 한 번 더 보내고 버렸다). 다른 게임의 인편은 이 게임 토큰을 막지 않고,
     * 앞 판은 제 백오프로 올라간다. 응답만 유실된 첫 제출이면 `token_used` 로 성공이다.
     */
    @Test
    fun anotherGamesRoundDoesNotPushThePendingOut() = runTest {
        val stub = Minigame()
        stub.submits += Reply.Offline                                             // 플래피 첫 제출 — 망 실패
        stub.submits += Minigame.ok(best = 900)                                   // 테트리스
        stub.submits += Reply.Json("""{"status":"token_used","best_score":35}""") // 플래피 재시도 — 이미 올라가 있었다
        val (h, hub) = open(stub)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        hub.recordScore(MiniGameKind.flappy, 30)
        runCurrent()
        assertEquals("flappy", hub.pendingSubmit?.kind?.rawValue)
        hub.prefetchRoundToken(MiniGameKind.tetris)
        runCurrent()
        assertEquals("t2", hub.roundToken, "다른 게임의 인편은 이 게임 토큰을 막지 않는다")
        hub.recordScore(MiniGameKind.tetris, 900)
        runCurrent()
        assertEquals(listOf("flappy"), hub.pendingSubmits.map { it.kind.rawValue }, "테트리스는 끝났고 플래피는 그대로 기다린다")
        advanceUntilIdle()
        assertEquals(listOf("t1", "t2", "t1"), h.submitTokens())
        assertEquals(emptyList(), hub.pendingSubmits)
        assertEquals(35L, hub.best(MiniGameKind.flappy), "앞 판의 확정 최고도 반영한다")
    }

    // MARK: 토큰 칸은 하나다(iOS 537a8b50 — 폰 규칙)

    /** 길건너가 too_fast 로 되보내는 동안 플래피를 열어 판을 시작한다. 뒤에 길건너 제출이 ok 를 받는 자리까지 민다. */
    private suspend fun TestScope.crossyLandsDuringFlappy(phone: Boolean): Triple<StoreHarness, GamesMiniGameHub, GamesPlayController> {
        val stub = Minigame()
        stub.submits += Minigame.status("too_fast")
        val (h, hub) = open(stub, phone)
        hub.openScreen(MiniGameKind.crossy)
        advanceUntilIdle()
        assertEquals("t1", hub.roundToken)
        hub.recordScore(MiniGameKind.crossy, 5)
        runCurrent()
        assertEquals(listOf("crossy"), hub.pendingSubmits.map { it.kind.rawValue }, "전제: 되보내기를 기다린다")
        hub.closeScreen(MiniGameKind.crossy)
        hub.openScreen(MiniGameKind.flappy)
        runCurrent()
        assertEquals(MiniGameKind.flappy, hub.roundTokenKind, "전제: 다른 게임의 인편은 이 게임 토큰을 막지 않는다")
        assertEquals("t2", hub.roundToken)
        val controller = assertNotNull(hub.controller)
        controller.tap()
        assertTrue(controller.isPlaying, "전제: 플래피 판이 돈다")
        advanceTimeBy(2_100)
        runCurrent()
        assertEquals(emptyList(), hub.pendingSubmits, "전제: 길건너가 올라갔다")
        return Triple(h, hub, controller)
    }

    /** 경로 A: 앞 게임 제출의 꼬리는 지금 화면의 게임 토큰을 받는다. 없으면: 도는 플래피의 토큰이 지워져 판이 끝난 뒤 새 토큰으로 too_fast 를 받고 빨간 글씨가 이어진다. */
    @Test
    fun anotherGamesSubmitTailKeepsTheRunningRoundsToken() = runTest {
        val (h, hub, _) = crossyLandsDuringFlappy(phone = true)
        assertEquals(MiniGameKind.flappy, hub.roundTokenKind, "길건너 꼬리가 칸을 가져갔다")
        assertEquals("t2", hub.roundToken, "도는 판의 토큰이 지워졌다")
        assertEquals(2, h.server.count("minigame_start_round"), "꼬리가 토큰을 또 청했다")
        hub.recordScore(MiniGameKind.flappy, 3)
        advanceUntilIdle()
        assertEquals(listOf("t1", "t1", "t2"), h.submitTokens(), "플래피 점수가 제 토큰으로 곧장 올라간다")
    }

    /** Windows(맥 규칙): 이 수정은 폰 규칙 안이다 — 꼬리는 전처럼 제출한 게임의 토큰을 받는다. */
    @Test
    fun windowsKeepsTheOldTail() = runTest {
        val (h, hub, _) = crossyLandsDuringFlappy(phone = false)
        assertEquals(MiniGameKind.crossy, hub.roundTokenKind, "Windows 경로 동작이 바뀌었다")
        assertEquals(3, h.server.count("minigame_start_round"))
    }

    /** 경로 B: 다른 게임의 토큰 대기 인편이 왕복 중이면 선발급이 비킨다. 없으면: 그 응답이 세대 가드로 버려져 인편에 왕복도 타이머도 안 남고 다음 방아쇠까지 굳는다. */
    @Test
    fun prefetchSkipsAnotherGamesTokenWait() = runTest {
        val stub = Minigame()
        val gate = CompletableDeferred<Unit>()
        stub.startGate = gate
        val (h, hub) = open(stub, phone = true)
        hub.openScreen(MiniGameKind.tetris)
        runCurrent()
        assertEquals(MiniGameKind.tetris, hub.roundTokenInFlightKind, "전제: 토큰이 왕복 중이다")
        hub.recordScore(MiniGameKind.tetris, 100)
        runCurrent()
        assertEquals(listOf(null), hub.pendingSubmits.map { it.token }, "전제: 토큰을 기다리는 인편이다")
        hub.closeScreen(MiniGameKind.tetris)
        hub.openScreen(MiniGameKind.flappy)
        runCurrent()
        assertEquals(MiniGameKind.tetris, hub.roundTokenInFlightKind, "플래피 선발급이 테트리스 왕복을 밀어냈다")
        assertEquals(1, h.server.count("minigame_start_round"))
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf("t1"), h.submitTokens(), "테트리스 인편이 제 토큰을 못 받았다")
        assertEquals(emptyList(), hub.pendingSubmits)
        assertEquals(MiniGameKind.flappy, hub.roundTokenKind, "인편 꼬리가 지금 화면의 토큰을 받아 준다")
        assertEquals("t2", hub.roundToken)
    }

    /** 경로 C: 다른 게임 판이 도는 동안 미는 쪽(백오프 타이머 · 앱 복귀)은 토큰을 청하지 않는다. 그 판이 끝나면 민다. */
    @Test
    fun pushingATokenWaitDoesNotTakeTheRunningRoundsToken() = runTest {
        val stub = Minigame()
        // 화면을 열 때와 인편이 받을 때 둘 다 망 실패 — 인편은 토큰을 기다리며 백오프에 들어간다.
        stub.startReply = { n -> if (n <= 2) Reply.Offline else Reply.Json("""{"status":"ok","token":"t$n"}""") }
        val (h, hub) = open(stub, phone = true)
        hub.openScreen(MiniGameKind.tetris)
        runCurrent()
        assertNull(hub.roundToken, "전제: 토큰을 못 받았다")
        hub.recordScore(MiniGameKind.tetris, 100)
        runCurrent()
        assertEquals(listOf(null), hub.pendingSubmits.map { it.token }, "전제: 토큰을 기다리는 인편이다")
        hub.closeScreen(MiniGameKind.tetris)
        hub.openScreen(MiniGameKind.flappy)
        advanceTimeBy(100)
        runCurrent()
        assertEquals(MiniGameKind.flappy, hub.roundTokenKind, "전제: 플래피 토큰을 쥐었다")
        val flappyToken = hub.roundToken
        val controller = assertNotNull(hub.controller)
        controller.tap()
        val requests = h.server.count("minigame_start_round")
        advanceTimeBy(120_000)
        runCurrent()
        hub.retryPendingSubmitIfAny()
        runCurrent()
        assertEquals(flappyToken, hub.roundToken, "테트리스 인편을 미느라 도는 판의 토큰을 지웠다")
        assertEquals(requests, h.server.count("minigame_start_round"))
        assertEquals(listOf("tetris"), hub.pendingSubmits.map { it.kind.rawValue }, "인편은 버리지 않는다")
        controller.abandon()
        hub.recordScore(MiniGameKind.flappy, 3)
        advanceUntilIdle()
        assertEquals(emptyList(), hub.pendingSubmits, "판이 끝난 뒤에는 밀어야 한다")
        assertEquals(2, h.submitTokens().size)
    }

    /** 순위 공개를 끈 사람: 토큰도 제출도 없다(설정 문구 "올라가지도 않아요") — 로컬 최고만 오른다. 공개 여부 조회 실패는 아는 값을 지킨다. */
    @Test
    fun aPrivatePlayerNeverAsksForTokensAndAFailedLookupKeepsTheKnownValue() = runTest {
        val stub = Minigame()
        stub.public = Reply.Json("""[{"minigame_public":false}]""")
        val (h, hub) = open(stub)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        assertEquals(false, hub.isPublic)
        hub.beginRound(MiniGameKind.flappy)
        hub.recordScore(MiniGameKind.flappy, 11)
        advanceUntilIdle()
        assertEquals(emptyList(), h.minigameRpcs(), "토큰 0 · 제출 0")
        assertEquals(11L, hub.best(MiniGameKind.flappy))
        stub.public = Reply.serverDown
        hub.refreshPublic()
        advanceUntilIdle()
        assertEquals(false, hub.isPublic, "조회 실패는 '모름 = 공개' 로 덮지 않는다")
        stub.public = Reply.pgrst202
        hub.refreshPublic()
        advanceUntilIdle()
        assertEquals(true, hub.isPublic, "표가 없는 서버는 공개로 접는다")
    }

    /**
     * 판 도중 토큰 갈아 끼우기(길건너 — 맥 `keepMiniGameRoundTokenFresh`): 20분이 지나야 새로 받고, 그 게임의 인편이 살아 있으면
     * 받지 않고 인편부터 민다. 갈아 끼우지 않는 게임은 아무 일도 안 한다.
     */
    @Test
    fun midRunRefreshHonoursTheAgeAndThePendingGuard() = runTest {
        val stub = Minigame()
        stub.submits += Reply.Offline
        val (h, hub) = open(stub)
        hub.prefetchRoundToken(MiniGameKind.crossy)
        advanceUntilIdle()
        assertEquals("t1", hub.roundToken)
        advanceTimeBy(10 * 60_000L)
        hub.keepRoundTokenFresh(MiniGameKind.crossy)
        advanceUntilIdle()
        assertEquals(1, h.server.count("minigame_start_round"), "20분 전에는 그대로 쓴다")
        advanceTimeBy(11 * 60_000L)
        hub.keepRoundTokenFresh(MiniGameKind.crossy)
        advanceUntilIdle()
        assertEquals("t2", hub.roundToken, "20분이 지나면 갈아 끼운다")
        hub.recordScore(MiniGameKind.crossy, 40)
        runCurrent()
        assertEquals("t2", hub.pendingSubmit?.token, "망 실패로 인편이 남았다")
        hub.keepRoundTokenFresh(MiniGameKind.crossy) // 인편이 살아 있으면 갈아 끼우지 않는다(백오프 안이라 지금은 아무것도 안 나간다)
        runCurrent()
        assertEquals(listOf("minigame_start_round", "minigame_start_round", "minigame_submit_score"), h.minigameRpcs())
        advanceUntilIdle()
        assertEquals(
            listOf("minigame_start_round", "minigame_start_round", "minigame_submit_score", "minigame_submit_score", "minigame_start_round"),
            h.minigameRpcs(), "인편부터 민다 — 새 토큰은 인편이 비워진 뒤 꼬리에서만",
        )
        assertEquals(listOf("t2", "t2"), h.submitTokens())
        hub.keepRoundTokenFresh(MiniGameKind.timingBar)
        advanceUntilIdle()
        assertEquals(3, h.server.count("minigame_start_round"), "갈아 끼우지 않는 게임(타이밍 바)의 감시는 아무 일도 안 한다")
    }

    /**
     * 28분을 넘긴 길건너 판(부르는 자리 — 감시 [GamesMiniGameHub.runRoundTokenKeeper]): 감시가 30초마다 깨어 20분 지난 토큰을 갈아 끼우므로, 판이 끝날 때 든 토큰은 서버 TTL 30분 안이다.
     * 기준선: 감시가 없으면 같은 판의 토큰은 그대로 t1 이다(나이 28분). 〔12-18 맞춤 ③〕 29분부터는 인편 밀기가 늙은 토큰으로 보고 새 토큰을 받으므로
     * 기준선을 28분에 둔다(29분이면 감시가 없어도 t2 로 나가 감시의 몫을 못 가른다).
     */
    @Test
    fun aLongCrossyRoundFinishesWithAFreshTokenThanksToTheKeeper() = runTest {
        val minutes = 28
        suspend fun play(keeper: Boolean): Pair<StoreHarness, GamesMiniGameHub> {
            val (h, hub) = open()
            hub.openScreen(MiniGameKind.crossy)
            advanceUntilIdle()
            val c = hub.controller!!
            c.tap()
            advanceUntilIdle()
            val job = if (keeper) h.storeScope.launch { hub.runRoundTokenKeeper(c) } else null
            advanceTimeBy(minutes * 60_000L)
            runCurrent()
            c.endRound()
            job?.cancel()
            advanceUntilIdle()
            return h to hub
        }
        val (kept, _) = play(keeper = true)
        val tokens = kept.submitTokens()
        assertEquals(1, tokens.size)
        assertEquals("t2", tokens.single(), "28분 판의 제출 토큰이 갈아 끼운 것이 아니다")
        val (bare, _) = play(keeper = false)
        assertEquals(listOf("t1"), bare.submitTokens(), "기준선: 감시가 없으면 28분 묵은 토큰으로 나간다")
    }

    /** 감시는 자기 구동기가 끝나거나 화면에서 내려가면 돌아온다 · 갈아 끼우지 않는 게임이면 곧장 돌아온다(잠도 안 잔다). */
    @Test
    fun theKeeperStopsWithItsRoundAndSkipsOtherGames() = runTest {
        val (h, hub) = open()
        val sleeps = mutableListOf<Double>()
        hub.sleep = { sleeps += it }
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        hub.runRoundTokenKeeper(hub.controller!!)
        assertEquals(emptyList(), sleeps, "플래피에 감시가 돈다")
        hub.openScreen(MiniGameKind.crossy)
        advanceUntilIdle()
        val c = hub.controller!!
        c.tap()
        c.endRound()
        advanceUntilIdle()
        val before = h.server.count("minigame_start_round")
        hub.runRoundTokenKeeper(c) // 끝난 판 — 한 번 자고 돌아온다(새 토큰 0)
        assertEquals(listOf(GamesMiniGameHub.tokenKeeperIntervalSeconds), sleeps)
        assertEquals(before, h.server.count("minigame_start_round"))
    }

    /** 허브 기본 경로(Windows 창의 상한 출구): 길건너는 그 점수로 확정 제출 · 안내는 '기록했어요'(거짓말 금지). 안드로이드 ON_STOP 은 MiniGamePhonePauseTest. */
    @Test
    fun crossyInTheBackgroundSubmitsAndSaysSo() = runTest {
        val (h, hub) = open()
        hub.openScreen(MiniGameKind.crossy)
        advanceUntilIdle()
        hub.controller!!.tap()
        advanceUntilIdle()
        hub.appDidEnterBackground()
        advanceUntilIdle()
        assertEquals(1, h.server.count("minigame_submit_score"))
        assertEquals(GamesMiniGameText.endedInBackground(MiniGameKind.crossy), hub.submitNotice)
        assertEquals(listOf("crossy"), h.achievementRefreshes, "일일 미션 길건너 줄이 제출을 못 본다")
        assertTrue("기록했어요" in hub.submitNotice!!)
        assertNull(hub.controller?.roundLimitSeconds, "길건너에 벽시계 상한을 줬다(idleLimit 9초가 이미 죽인다)")
    }

    /** Android(G §2-3 W2-e ④): 이 빌드에 보이지 않는 게임은 화면을 열지 않는다 — 구동기 0 · 요청 0. 지금은 넷 다 보여 표시 목록을 좁혀 잰다(깃발의 뜻은 그대로다). */
    @Test
    fun anInvisibleGameNeverOpens() = runTest {
        val (h, hub) = open()
        hub.visibleKinds = MiniGameExposure.visible - MiniGameKind.crossy
        hub.openScreen(MiniGameKind.crossy)
        advanceUntilIdle()
        assertNull(hub.controller)
        assertNull(hub.activeKind)
        assertEquals(emptyList(), h.gameRpcs())
        hub.refreshSummariesIfStale()
        advanceUntilIdle()
        assertEquals(hub.visibleKinds.size, h.server.count("minigame_board"), "첫 화면 카드도 보이는 게임만 읽는다")
        assertTrue(MiniGameKind.crossy in MiniGameExposure.visible, "기준선: 넓은 목록에는 있다")
    }
}
