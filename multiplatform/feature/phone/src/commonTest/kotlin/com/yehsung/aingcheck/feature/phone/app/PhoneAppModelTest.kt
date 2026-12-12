// 원본: Tests/CheckMobileKitTests/BaseAppModelTests.swift · GamesGomokuSpectateWiringTests.swift · GamesChessWiringTests.swift ·
//       GamesTetrisDuelWiringTests.swift · MeDailyMissionStoreTests.swift(판 끝 배선) · BaseRouterTests.swift:99-107(배지 합성) ·
//       MeCakeGiftTests.swift(탭 이동의 케이크 시트) @ 3bd04bd
// 6차 int-h 미결 [착수 W2-f] ①: links 의 테트리스 자리 · badges = messages+games+missions · appBadgeTotal = messages+games.
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.session.SessionPhase
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.stores.games.GamesPlayController
import com.yehsung.aingcheck.core.stores.games.GamesRouteRequest
import com.yehsung.aingcheck.core.stores.minigame.GamesMiniGameHub
import com.yehsung.aingcheck.core.stores.minigame.MiniGamePauseState
import com.yehsung.aingcheck.core.session.app.SessionClock
import com.yehsung.aingcheck.core.stores.tank.TankRoundRecorder
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.awaitCancellation
import com.yehsung.aingcheck.core.stores.me.MeDestination
import com.yehsung.aingcheck.core.stores.messages.blockPeer
import com.yehsung.aingcheck.core.stores.me.MeRoute
import com.yehsung.aingcheck.core.stores.me.dismissCakeGiftSheet
import com.yehsung.aingcheck.core.stores.rankings.RankingsBoard
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStake
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStore
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.ChessLobbyResponse
import com.yehsung.aingcheck.core.wire.games.GomokuLobbyResponse
import com.yehsung.aingcheck.core.wire.games.TetrisLobbyResponse
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.feature.phone.MemoryWidgetFile
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.feature.phone.routing.PhoneBadges
import com.yehsung.aingcheck.feature.phone.routing.PhoneNavRequest
import com.yehsung.aingcheck.feature.phone.routing.PhoneRouteTarget
import com.yehsung.aingcheck.feature.phone.routing.PhoneTab
import com.yehsung.aingcheck.feature.phone.widget.WidgetSnapshot
import com.yehsung.aingcheck.feature.phone.widget.WidgetSnapshotCodec
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import com.yehsung.aingcheck.testkit.golden.Golden
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneAppModelTest {
    @Test
    fun assemblyTurnsOnSpectatorSwitchesAndWiresEveryLink() = runTest {
        val h = PhoneHarness(this)
        val app = h.app
        // 주 스위치 넷 — 기본이 꺼짐이라 빠지면 순위·관전 요청이 한 번도 안 나간다(화면이 죽는데 빨간 시험이 없다 — Swift 머리말).
        assertTrue(app.gomoku.spectatorFeaturesEnabled)
        assertTrue(app.chess.spectatorFeaturesEnabled)
        assertTrue(app.tetris.rankingEnabled)
        assertTrue(app.tetris.spectatorFeaturesEnabled)
        assertNotNull(app.realtime.gomoku)
        assertNotNull(app.realtime.tetris, "테트리스 초인종 자리 — 빠지면 방해 줄이 1초 늦고 조인 따라잡기도 안 돈다")
        assertSame(app.work, app.now.phoneWork)
        assertSame(app.widgetSink, app.now.widgetSink)
        assertSame(app.router, app.messages.router)
        assertSame(app.now, app.messages.nowStore)
        assertSame(app.tetris, app.gamesContext.tetris, "게임 탭의 테트리스 자리는 조립의 그 스토어(int-h ① links.tetris)")
        assertSame(app.context.tetris, app.tetris)
        listOf(app.links.now, app.links.messages, app.links.rankings, app.links.games, app.links.me, app.links.push, app.links.work, app.links.widgetSink)
            .forEach { assertNotNull(it, "스토어 고리가 비었다") }
        // 루비 칸은 하나다(타입도 Long 하나 — G §8-18 #4) — 테트리스 호스트 · 게임 탭 · 확성기 · 나 탭이 같은 칸을 본다.
        app.ruby.rubyBalance = 42
        assertEquals(42L, app.gamesContext.sharedRubyBalance)
        assertEquals(42L, app.context.ruby.rubyBalance)
        app.ruby.rubyBalance = 5_000_000_000
        assertEquals(5_000_000_000L, app.gamesContext.sharedRubyBalance, "Int 범위를 넘어도 자르지 않는다(8차 fold — 칸은 Long 하나)")
    }

    /**
     * 집중 모드 보내기 게이트의 부르는 자리(판 7 · 대표 요청 5·6). 없으면: 스토어 시험(MessagesFocusGateTest — 게이트를 직접 켠다)은 초록인데
     * 폰 조립이 게이트를 안 켜거나 지금 탭 틱을 안 이어 '집중' 표시 · 보내기 잠금 · 맥에서 끈 집중 따라잡기가 폰에서 영영 안 돈다.
     * 기준선: 대화를 닫으면 같은 틱이 묻지 않는다(틱 하나가 늘 GET 을 내는 배선이 아니다).
     */
    @Test
    fun assemblyTurnsOnTheFocusGateAndWiresTheNowTick() = runTest {
        fun isFocusGet(r: RecordedRequest) = r.method == "GET" && r.path == "/rest/v1/profiles" && r.query.any { it.first == "select" && it.second == "focus_mode" }
        val h = PhoneHarness(this) { r ->
            when {
                isFocusGet(r) -> Reply.Json("""[{"focus_mode":true}]""")
                r.rpcName == "message_unread_summary" || r.rpcName?.startsWith("message_history") == true -> Reply.missingFunction
                else -> null
            }
        }
        assertTrue(h.app.messages.focusSendGate, "폰 조립이 집중 게이트를 안 켰다")
        assertTrue(h.app.messages.chatMarkdown, "폰 조립이 채팅 서식을 안 켰다(판 7 — 말풍선이 기호째 보인다)")
        assertTrue(h.app.messages.mutes.enabled, "폰 조립이 1:1 알림 끄기를 안 켰다(판 13 · A05 — 대화 머리에 종이 서지 않는다)")
        h.signIn()
        h.app.messages.appDidBecomeActive()
        h.app.messages.conversationDidAppear("p-1", "t1")
        advanceUntilIdle()
        assertEquals(true, h.app.messages.myFocusMode)
        val asked = h.appRequests.count(::isFocusGet)
        h.app.now.onPeriodicTick()
        advanceUntilIdle()
        assertEquals(asked + 1, h.appRequests.count(::isFocusGet), "지금 탭 틱이 내 집중 다시 묻기에 이어지지 않았다")
        h.app.messages.conversationDidDisappear("t1")
        h.app.now.onPeriodicTick()
        advanceUntilIdle()
        assertEquals(asked + 1, h.appRequests.count(::isFocusGet), "대화가 없는데 틱이 물었다")
        assertEquals(emptyList(), com.yehsung.aingcheck.testkit.mock.PhoneForbiddenCalls.violations(h.server.requests), "폰 금지 호출")
    }

    /**
     * 지금 탭 명부 → 상대 집중 거절 문구 걷기의 부르는 자리(판 7 · 검토 F2 — 아이폰 NowStore 의 `links.messages?.settleFocusNotices()`).
     * 없으면: 스토어 시험(MessagesFocusGateTest — 시험 조립이 직접 잇는다)은 초록인데 폰에서는 지금 탭 명부가 켜짐을 알아도 "지금 집중 중이에요"가
     * 결과 문구 자리에 남아, 상대가 끈 뒤에도 켜진 [보내기] 위에 남는다. 기준선: 두 명부가 다 모를 때는 같은 문구가 남는다.
     */
    @Test
    fun assemblyWiresTheNowDirectoryToSettleTheTargetFocusedSentence() = runTest {
        val focused = "3e240c02-8972-478e-a674-014f498a641b"
        val directory7 = RepoFiles.readText("Tests/checkTests/Fixtures/directory-rpc/app_user_directory__current_7col.json")
        val directory8 = RepoFiles.readText("Tests/checkTests/Fixtures/directory-rpc/app_user_directory__draft_8col.json")
        var directory = directory7
        val h = PhoneHarness(this) { r ->
            when {
                r.rpcName == "app_user_directory" -> Reply.Json(directory)
                r.rpcName == "send_message" -> Reply.Json("""{"status":"target_focused"}""")
                r.rpcName == "message_unread_summary" || r.rpcName?.startsWith("message_history") == true -> Reply.missingFunction
                else -> null
            }
        }
        h.signIn()
        val messages = h.app.messages
        messages.appDidBecomeActive()
        messages.conversationDidAppear(focused, "t1")
        messages.loadDirectory(force = true)
        advanceUntilIdle()
        messages.setDraft("안녕", focused)
        assertTrue(messages.sendDraft(focused, isComposing = false))
        advanceUntilIdle()
        // 기준선: 두 명부가 다 모른다(7칸) — 거절 문구가 유일한 사유로 남는다.
        assertFalse(messages.isPeerFocused(focused))
        assertEquals(MessageNoticeText.targetFocused, messages.sendNotices[focused])
        // 지금 탭 명부만 다시 받는다(60초 틱의 그 조회) — 이제 켜짐을 안다.
        directory = directory8
        h.app.now.refresh()
        advanceUntilIdle()
        assertTrue(messages.isPeerFocused(focused), "전제: 지금 탭 명부가 켜짐을 알아야 한다")
        assertNull(messages.sendNotices[focused], "폰 조립이 지금 탭 명부를 거절 문구 걷기에 잇지 않았다")
        assertEquals(emptyList(), com.yehsung.aingcheck.testkit.mock.PhoneForbiddenCalls.violations(h.server.requests), "폰 금지 호출")
    }

    /**
     * 지금 탭 근무 중 줄 '집중' 칩의 부르는 자리(판 7 · 대표 답 #d_6A32rmcoJZZd "말 걸 수 있는 줄 전부" — 아이폰 `NowStore.focusedPeerIDs` 의
     * `links.messages?.focusedPeerIDs`). 없으면: 스토어 시험(MessagesFocusRowsTest — 시험 조립이 직접 잇는다)은 초록인데 폰 지금 탭은 빈 집합을
     * 읽어 칩이 영영 안 선다. 기준선: 명부가 모를 때(7칸)는 두 탭 모두 비어 있다 · 차단해 숨기면 지금 탭에서도 빠진다(출처 한 곳의 거르기).
     */
    @Test
    fun assemblyHandsTheNowTabTheMessagesFocusSet() = runTest {
        val focused = "3e240c02-8972-478e-a674-014f498a641b"
        val directory7 = RepoFiles.readText("Tests/checkTests/Fixtures/directory-rpc/app_user_directory__current_7col.json")
        val directory8 = RepoFiles.readText("Tests/checkTests/Fixtures/directory-rpc/app_user_directory__draft_8col.json")
        var directory = directory7
        val h = PhoneHarness(this) { r ->
            when {
                r.rpcName == "app_user_directory" -> Reply.Json(directory)
                r.rpcName == "block_user" -> Reply.Json("{}")
                r.rpcName == "message_unread_summary" || r.rpcName?.startsWith("message_history") == true -> Reply.missingFunction
                else -> null
            }
        }
        h.signIn()
        h.app.now.refresh()
        advanceUntilIdle()
        assertTrue(h.app.now.hasLoadedDirectory, "전제: 지금 탭 명부를 받았다")
        assertEquals(emptySet(), h.app.now.focusedPeerIDs, "기준선: 7칸 명부는 아무도 집중이라 말하지 않는다")
        directory = directory8
        h.app.now.refresh()
        advanceUntilIdle()
        assertEquals(setOf(focused), h.app.messages.focusedPeerIDs, "전제: 메시지 스토어가 지금 탭 명부로 켜짐을 안다")
        assertEquals(h.app.messages.focusedPeerIDs, h.app.now.focusedPeerIDs, "폰 조립이 지금 탭에 메시지 스토어의 집중 집합을 잇지 않았다")
        h.app.messages.blockPeer(focused)
        assertEquals(emptySet(), h.app.now.focusedPeerIDs, "차단해 숨긴 사람의 칩이 지금 탭 근무 중 줄에 남는다")
        advanceUntilIdle()
        assertEquals(emptySet(), h.app.now.focusedPeerIDs, "차단이 끝난 뒤 칩이 되돌아왔다")
        assertEquals(emptyList(), com.yehsung.aingcheck.testkit.mock.PhoneForbiddenCalls.violations(h.server.requests), "폰 금지 호출")
    }

    /**
     * 한 판 한 기기(0.3.69 — Swift V0360TetrisDuelRealtimeTests `theMacOwnerKeepsTetrisOwnershipInItsOwnDefaults` 의 폰 몫 · MobileAppModel 75c31cd2).
     * 없으면: '이 기기가 연 판' 기록이 프로세스 안에만 살아, 판 중에 앱을 다시 켠 폰이 옛 서버(my_device 없음)에서 자기 판을 못 알아보고
     * 보고를 멈춘다 — 15초 침묵 패. 스토어 시험은 defaults 를 직접 넣어 초록이다.
     */
    @Test
    fun assemblyKeepsTetrisOwnershipInTheAppPrefs() = runTest {
        val h = PhoneHarness(this)
        assertSame(h.prefs, h.app.tetris.defaults, "폰이 테트리스 기록을 앱 저장소에 안 둔다")
        // ★ 기준선: 배선 없이 만든 스토어는 기록 자리가 비어 있다(위 같음이 우연이 아니다).
        assertNull(TetrisDuelStore(host = null, scope = backgroundScope, clock = { SwiftDate(0.0) }).defaults)
    }

    @Test
    fun badgesAddMissionsToTheTabButNeverToTheAppIcon() {
        val badges = PhoneBadges(messages = 3, games = 2, missions = 4)
        assertEquals(5, badges.appBadgeTotal, "앱 아이콘 = 메시지 + 게임(미션은 더하지 않는다 — v0.3.58)")
        assertEquals(3, badges.badge(PhoneTab.messages))
        assertEquals(2, badges.badge(PhoneTab.games))
        assertEquals(4, badges.badge(PhoneTab.me), "나 탭 배지 = 받을 보상 수")
        assertNull(badges.badge(PhoneTab.now))
        assertNull(badges.badge(PhoneTab.rankings))
        val clamped = PhoneBadges(messages = -1, games = 0, missions = -7)
        assertEquals(0, clamped.appBadgeTotal)
        assertNull(clamped.badge(PhoneTab.messages), "0 이면 배지 없음")
        assertNull(clamped.badge(PhoneTab.me))
        assertEquals(PhoneBadges(1, 2, 3), PhoneBadges(1, 2, 3))
        assertTrue(PhoneBadges(1, 2, 3) != PhoneBadges(1, 2, 4))
    }

    @Test
    fun linksComposeBadgesFromTheRealStores() = runTest {
        val h = PhoneHarness(this) { r ->
            when (r.rpcName) {
                "message_unread_summary" -> Reply.Json("""{"status":"ok","total":3,"peers":[{"peer_user_id":"p-1","count":3}]}""")
                "message_history_with_pokes", "message_history_with_reads", "message_history" -> Reply.missingFunction
                else -> null
            }
        }
        h.signIn()
        h.app.messages.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(3, h.app.messages.badgeCount)
        assertEquals(PhoneBadges(3, 0, 0), h.app.badges)
        assertEquals(3, h.app.badges.appBadgeTotal)
    }

    /**
     * 지금 탭 연속 근무 칩의 부르는 자리(Swift V1017StreakChipTests.wiring @ 1ca907fa). 없으면: 스토어 시험은 초록인데 조립 줄이 빠져 칩이 영영 안 선다.
     * 나 탭을 열지 않아도 앞에 올 때 값이 지금 탭까지 오고 · 칩 때문에 조회가 늘지 않고 · 로그아웃하면 내려간다.
     */
    @Test
    fun streakChipReadsTheMeStoreFetchThroughTheAssembly() = runTest {
        val fixture = achievementsFixture { JsonObject(it + ("streak_days" to JsonPrimitive(4))) }
        val h = PhoneHarness(this) { r -> if (r.rpcName == "achievements_status") Reply.Json(fixture) else null }
        h.signIn()
        assertNull(h.app.now.myStreakDays, "받기 전에 값을 그렸다")
        h.app.me.appDidBecomeActive()
        advanceUntilIdle()
        assertFalse(h.app.me.isTabVisible)
        assertEquals(4L, h.app.now.myStreakDays, "나 탭을 안 열면 칩이 안 선다")
        assertEquals(1, h.count("achievements_status"), "칩 때문에 조회가 늘었다")
        h.app.me.reset()
        assertNull(h.app.now.myStreakDays, "앞 계정의 연속 일수가 남았다")
    }

    @Test
    fun streakChipStaysHiddenOnAServerWithoutTheKey() = runTest {
        // 데모 픽스처는 1.0.16 이후 streak_days 를 싣는다(맥 · 폰 main) — '옛 서버'는 그 키를 뺀 본문이다(폰 V1016StreakChipTests 와 같은 뜻).
        val fixture = achievementsFixture { JsonObject(it.filterKeys { k -> k != "streak_days" }) }
        assertTrue("streak_days" !in Json.parseToJsonElement(fixture).jsonObject, "대조: 옛 서버 응답이어야 한다")
        val h = PhoneHarness(this) { r -> if (r.rpcName == "achievements_status") Reply.Json(fixture) else null }
        h.signIn()
        h.app.me.appDidBecomeActive()
        advanceUntilIdle()
        assertTrue(h.app.me.achievements != null, "대조: 미션은 읽었다")
        assertNull(h.app.now.myStreakDays, "키가 없는데 값을 지어냈다")
    }

    /** 데모 계정의 achievements_status(Swift 픽스처 — 골든 missions/achievements 가 그대로 실어 온다). 오늘: 오목 ✓ · 체스 · 1:1 테트리스 ✗. */
    private fun achievementsFixture(mutate: (JsonObject) -> JsonObject = { it }): String {
        val text = Golden.load("missions/achievements").case("fixture-_me/rpc.achievements_status.json")["json"]!!.jsonPrimitive.content
        return mutate(Json.parseToJsonElement(text).jsonObject).toString()
    }

    private fun withDaily(root: JsonObject, game: String, achieved: Boolean): JsonObject {
        val daily = root["daily"]!!.jsonObject
        val missions = JsonArray(
            daily["missions"]!!.jsonArray.map { m ->
                val row = m.jsonObject
                if (row["game"]!!.jsonPrimitive.content == game) JsonObject(row + ("achieved" to JsonPrimitive(achieved))) else row
            },
        )
        return JsonObject(root + ("daily" to JsonObject(daily + ("missions" to missions))))
    }

    @Test
    fun matchFinishedAsksDailyMissionsWithServerGameNames() = runTest {
        // 1:1 테트리스는 오늘 채웠고 솔로 테트리스는 아직 — 배선이 이름을 `tetris` 로 잘못 넘기면 요청이 나간다(솔로 줄은 미달성).
        val fixture = achievementsFixture { withDaily(withDaily(it, "tetris_duel", true), "tetris", false) }
        val h = PhoneHarness(this) { r -> if (r.rpcName == "achievements_status") Reply.Json(fixture) else null }
        h.signIn()
        h.app.me.appDidBecomeActive()
        advanceUntilIdle()
        val loaded = h.count("achievements_status")
        assertTrue(loaded >= 1, "나 탭이 미션을 읽었다")
        h.app.gomoku.onMatchFinished!!.invoke()
        advanceUntilIdle()
        assertEquals(loaded, h.count("achievements_status"), "오늘 오목 줄을 이미 채웠다 — 이름이 'gomoku' 면 요청 0건")
        h.app.tetris.onMatchFinished!!.invoke()
        advanceUntilIdle()
        assertEquals(loaded, h.count("achievements_status"), "1:1 테트리스는 'tetris_duel'(솔로 'tetris' 가 아니다)")
        h.app.chess.onMatchFinished!!.invoke()
        advanceUntilIdle()
        assertEquals(loaded + 1, h.count("achievements_status"), "체스 줄은 아직 — 한 번 묻는다")
    }

    /** 폰 일시정지(iOS de5c153b) 스텁: 토큰 t1 · 제출 ok · 순위 빈 표 · 공개. */
    private fun miniGameRoute(r: RecordedRequest): Reply? = when {
        r.rpcName == "minigame_start_round" -> Reply.Json("""{"status":"ok","token":"t1"}""")
        r.rpcName == "minigame_submit_score" -> Reply.Json("""{"status":"ok","best_score":3,"plays":1,"improved":true}""")
        r.rpcName == "minigame_board" || r.rpcName == "minigame_yesterday_winner" -> Reply.Json("[]")
        r.path == "/rest/v1/profiles" && r.method == "GET" -> Reply.Json("""[{"minigame_public":true}]""")
        else -> null
    }

    /** active 동안은 할 일 주기 동기화가 돌아 가상 시간이 끝나지 않는다(advanceUntilIdle 금지) — 조금만 민다. */
    private fun TestScope.settleActive() {
        advanceTimeBy(1_000)
        runCurrent()
    }

    /**
     * 〔12-08〕 지난 실행이 기기에 남긴 아잉 탱크 점수 — 앞으로 올 때(조립 [PhoneAppModel.activeListeners])가 같은 토큰으로 올린다(탱크 화면을 안 열어도).
     * 저장소 · 계정 키 · 공개 여부는 허브 문맥 그대로다(TankRoundRecorder.of).
     */
    @Test
    fun tankScoreLeftOnTheDeviceGoesUpWhenTheAppComesForward() = runTest {
        val key = TankRoundRecorder.pendingKey(PhoneHarness.ME)
        val at = SessionClock.demoInstant.timeIntervalSince1970 - 60
        val saved = mapOf<String, Any>(key to """{"score":700000,"token":"saved-t","tokenIssuedAt":$at,"recordedAt":$at}""")
        val h = PhoneHarness(this, initialPrefs = saved) { r -> miniGameRoute(r) }
        val recorder = TankRoundRecorder.of(h.app.games.miniGames)
        h.app.activeListeners += { recorder.flush() }
        h.signIn()
        assertEquals(0, h.server.requests.count { it.rpcName == "minigame_submit_score" }, "앞으로 오기 전에는 밀지 않는다(장면이 없다)")
        h.app.sceneDidBecomeActive()
        settleActive()
        val sent = h.server.requests.filter { it.rpcName == "minigame_submit_score" }
        assertEquals(1, sent.size, "앞으로 올 때 남은 탱크 점수를 민다")
        assertTrue(sent[0].bodyText.contains("saved-t") && sent[0].bodyText.contains("tank") && sent[0].bodyText.contains("700000"), sent[0].bodyText)
        assertEquals(0, h.count("minigame_start_round"), "새 토큰을 받지 않는다")
        assertNull(h.prefs.getString(key), "올라가면 기기에서도 지운다")
        assertEquals(1L, recorder.recordedRevision)
    }

    private fun TestScope.runningTetris(h: PhoneHarness): GamesPlayController {
        h.signIn()
        h.app.sceneDidBecomeActive()
        h.app.games.miniGames.pauseSleep = { awaitCancellation() }
        h.app.games.miniGames.openScreen(MiniGameKind.tetris)
        settleActive()
        val c = assertNotNull(h.app.games.miniGames.controller)
        c.tap()
        repeat(3) { c.softDropOneCell() }
        assertEquals("t1", h.app.games.miniGames.roundToken)
        return c
    }

    /** 조립이 폰 일시정지 스위치를 켠다. 앱을 내리면 판이 **언다**(제출 0 · 임시 항목) · 돌아와도 안 풀린다 · 5분을 넘겼으면 돌아오는 그 순간 그 점수로 끝난다. */
    @Test
    fun theAssemblyFreezesMiniGamesInTheBackground() = runTest {
        val h = PhoneHarness(this) { r -> miniGameRoute(r) }
        assertTrue(h.app.games.miniGames.phonePauseRules, "이 줄이 없으면 앱을 내리는 순간 판이 끝난다")
        val c = runningTetris(h)
        val draftKey = GamesMiniGameHub.pauseDraftKey(PhoneHarness.ME.lowercase())

        h.app.sceneDidEnterBackground()
        assertEquals(MiniGamePauseState.Paused, c.pauseState)
        assertTrue(c.isPlaying, "앱을 내렸는데 판이 끝났다")
        assertNotNull(h.prefs.getString(draftKey), "OS 가 앱을 죽이면 점수가 사라진다")
        settleActive()
        assertEquals(0, h.count("minigame_submit_score"), "언 판의 토큰이 나갔다")

        h.app.sceneDidBecomeActive()
        assertEquals(MiniGamePauseState.Paused, c.pauseState, "복귀가 판을 저절로 풀었다")
        h.app.sceneDidEnterBackground()
        h.clockShift += MiniGamePauseState.PAUSE_LIMIT_SECONDS.toDouble()
        h.app.sceneDidBecomeActive()
        assertFalse(c.isPlaying, "5분을 넘겼는데 안 끝났다")
        assertNull(h.prefs.getString(draftKey), "진짜 인편이 섰는데 임시 항목이 남았다 — 다음 실행에 또 올라간다")
        settleActive()
        assertEquals(1, h.count("minigame_submit_score"))
    }

    /** ON_PAUSE 에서 돌아온 복귀(프로세스는 안 내려갔다 — `isSceneActive` 가드에 걸린다)도 상한을 잰다. */
    @Test
    fun comingBackWithoutLeavingTheForegroundStillChecksTheCap() = runTest {
        val h = PhoneHarness(this) { r -> miniGameRoute(r) }
        val c = runningTetris(h)
        h.app.games.sceneWillResignActive()
        assertEquals(MiniGamePauseState.Paused, c.pauseState)
        h.clockShift += MiniGamePauseState.PAUSE_LIMIT_SECONDS.toDouble()
        assertTrue(h.app.isSceneActive, "전제: 프로세스는 앞에 있다")
        h.app.sceneDidBecomeActive()
        assertFalse(c.isPlaying, "가드 뒤에 있으면 이 복귀가 상한을 못 잰다")
    }

    /** 로그아웃은 `abandon` 그대로 — 얼린 판의 임시 항목을 지우고 제출하지 않는다. */
    @Test
    fun signOutDropsTheFrozenRound() = runTest {
        val h = PhoneHarness(this) { r -> miniGameRoute(r) }
        val c = runningTetris(h)
        val draftKey = GamesMiniGameHub.pauseDraftKey(PhoneHarness.ME.lowercase())
        h.app.sceneDidEnterBackground()
        assertNotNull(h.prefs.getString(draftKey))
        h.app.session.signOut()
        settleActive()
        assertFalse(c.isPlaying)
        assertNull(h.prefs.getString(draftKey), "같은 계정이 돌아오면 버린 판이 올라간다")
        assertEquals(0, h.count("minigame_submit_score"), "남의 계정으로 넘어가는 자리에서 제출했다")
    }

    @Test
    fun signOutResetsRouterRubyWidgetAndStores() = runTest {
        val seeded = WidgetSnapshot(generatedAt = SwiftDate(1_789_621_000.0), characterID = "fox")
        val h = PhoneHarness(this, widgetFile = MemoryWidgetFile(WidgetSnapshotCodec.encode(seeded)))
        h.signIn()
        h.app.ruby.rubyBalance = 30
        h.app.router.open(PhoneRouteTarget.Message("p-1"))
        h.app.router.visibleConversationPeerID = "p-1"
        h.app.session.signOut()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, h.app.session.phase)
        assertNull(h.app.ruby.rubyBalance, "루비 미러를 비운다(다음 계정에 앞 사람 잔액이 남지 않게)")
        assertEquals(PhoneTab.now, h.app.router.selectedTab)
        assertEquals(emptyList(), h.app.router.pendingRequests)
        assertNull(h.app.router.visibleConversationPeerID)
        assertNull(h.widgetFile.bytes, "위젯 스냅숏을 지운다")
        assertTrue(h.widgetReloads >= 1, "위젯을 바로 새로 그린다(로그인해 주세요)")
    }

    @Test
    fun launchRouteIsHeldUntilSignInAndDroppedWhenLaunchEndsSignedOut() = runTest {
        // 복원이 로그인으로 끝난다 → 붙잡은 링크를 연다.
        val h = PhoneHarness(this)
        h.vault.write(h.jwt(PhoneHarness.ME), com.yehsung.aingcheck.core.session.SessionVaultKeys.accessToken)
        h.vault.write("r0", com.yehsung.aingcheck.core.session.SessionVaultKeys.refreshToken)
        h.prefs.putString(com.yehsung.aingcheck.core.session.SessionPrefsKeys.userID, PhoneHarness.ME)
        assertEquals(SessionPhase.Launching, h.app.session.phase)
        assertTrue(h.app.handleOpenRoute(PhoneRouteTarget.Message("p-9")), "실행 복원 중에는 붙잡는다")
        assertEquals(PhoneRouteTarget.Message("p-9"), h.app.pendingLaunchRoute)
        h.app.start()
        advanceUntilIdle()
        assertNull(h.app.pendingLaunchRoute)
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.Message("p-9"))), h.app.router.drainRequests())
        assertEquals(PhoneTab.messages, h.app.router.selectedTab)
        // 복원이 로그아웃으로 끝난다 → 붙잡은 링크를 버리고, 로그인 화면 뒤에 남의 대화를 열지 않는다.
        val out = PhoneHarness(this)
        assertTrue(out.app.handleOpenRoute(PhoneRouteTarget.Message("p-9")))
        out.app.start()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, out.app.session.phase)
        assertNull(out.app.pendingLaunchRoute, "로그아웃으로 끝난 복원은 링크를 버린다")
        assertEquals(false, out.app.handleOpenRoute(PhoneRouteTarget.Message("p-9")))
        assertEquals(emptyList(), out.app.router.drainRequests())
    }

    @Test
    fun deepLinkTargetsAreResolvedByTheTabStoresRules() = runTest {
        val h = PhoneHarness(this) { r -> if (r.rpcName == "gomoku_state" || r.rpcName == "gomoku_inbox") Reply.Offline else null }
        h.signIn()
        val app = h.app
        // INV-MobileAppModel-14155396(딥링크 몫): `games/tetris` 한 토막은 **솔로** 테트리스 링크다 — 대결로 가로채면 이미 나간 솔로 딥링크가
        //   조용히 사라진다. 대상 해석은 미니게임 요청을 그대로 게임 탭 규칙(routeStep)에 넘긴다.
        app.openRoute(PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(MiniGameKind.tetris)))
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(MiniGameKind.tetris)))), app.router.drainRequests())
        // 길건너 링크도 다른 게임으로 접히지 않고 그 화면을 쌓는다(오배달 금지 — iOS theDeepLinkIsWidenedTogether).
        app.openRoute(PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(MiniGameKind.crossy)))
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(MiniGameKind.crossy)))), app.router.drainRequests())
        // 언덕 드라이브 링크(2026-12-06)도 같다 — 폰 목록에 든 다섯째 게임.
        // 〔12-12 새 게임 셋 내림 · 대표 #d_gyqkKyZxfxXW〕 내린 동안은 폰 허브 목록에 없어 게임 탭 첫 화면으로 접힌다(PhoneNewThreeTakedownWiringTest).
        app.openRoute(PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(MiniGameKind.hill)))
        val hillLink = if (com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown.hides("hill")) GamesRouteRequest.Games else GamesRouteRequest.MiniGame(MiniGameKind.hill)
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.Games(hillLink))), app.router.drainRequests())
        // 제보 링크: 나 탭을 뿌리로 열고 제보 화면을 쌓으며 그 제보에 초점.
        app.openRoute(PhoneRouteTarget.Me(MeRoute.Feedback("r-1")))
        assertEquals(
            listOf(PhoneNavRequest.Open(PhoneRouteTarget.Me(MeRoute.Me)), PhoneNavRequest.PushMe(MeDestination.Feedback)),
            app.router.drainRequests(),
        )
        assertEquals("r-1", app.me.focusedReportID)
        assertEquals(PhoneTab.me, app.router.selectedTab)
        // 순위: 판을 고른다.
        app.openRoute(PhoneRouteTarget.Rankings(RankingsBoard.tokens))
        assertEquals(RankingsBoard.tokens, app.rankings.board)
        assertEquals(PhoneTab.rankings, app.router.selectedTab)
        app.router.drainRequests()
        // 오목 판이 흐르는 동안 온 체스 링크(Android 체스 신청 푸시)는 열지 않는다 — 한 사람 한 판(세 방향).
        app.openRoute(PhoneRouteTarget.ChessInvite("c-1"))
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.ChessInvite("c-1"))), app.router.drainRequests())
        app.gomoku.applyLobby(SwiftJson.decode(GomokuLobbyResponse.serializer(), """{"status":"ok","me":{"active_match_id":"G-1"}}"""))
        assertTrue(app.games.hasLiveGomokuMatch)
        app.openRoute(PhoneRouteTarget.ChessInvite("c-1"))
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.Games(GamesRouteRequest.Games))), app.router.drainRequests())
    }

    /** 체스·테트리스 판과 로비가 로그아웃 사슬에서 비워진다(W2-f 검증 7차 V4·V4b — 같은 사슬의 오목은 따로 잰다). */
    @Test
    fun signOutChainResetsChessAndTetrisToo() = runTest {
        val h = PhoneHarness(this, appConfig = AppConfig(duelsEnabled = true)) { r ->
            val name = r.rpcName ?: return@PhoneHarness null
            if (name.startsWith("chess_") || name.startsWith("tetris_") || name.startsWith("rummy_")) Reply.Offline else null
        }
        h.signIn()
        val app = h.app
        val chessUser = """{"user_id":"u-1","display_name":"솜사탕","capable":true}"""
        val tetrisUser = """{"id":"u-1","display_name":"솜사탕","capable":true,"is_working":true}"""
        app.chess.applyLobby(SwiftJson.decode(ChessLobbyResponse.serializer(), """{"status":"ok","users":[$chessUser],"me":{"active_match_id":"C-1"}}"""))
        app.tetris.applyLobby(SwiftJson.decode(TetrisLobbyResponse.serializer(), """{"status":"ok","users":[$tetrisUser],"me":{"active_match_id":"T-1"}}"""))
        advanceUntilIdle()
        assertEquals("c-1", app.chess.activeMatchID?.lowercase(), "전제: 체스 판 id 를 든다")
        assertEquals("t-1", app.tetris.activeMatchID?.lowercase(), "전제: 테트리스 판 id 를 든다")
        assertTrue(app.chess.users.isNotEmpty(), "전제: 체스 로비에 사람이 있다")
        assertTrue(app.tetris.users.isNotEmpty(), "전제: 테트리스 로비에 사람이 있다")
        app.session.signOut()
        advanceUntilIdle()
        assertNull(app.chess.activeMatchID, "다음 사람의 로비에 앞 사람의 체스 판이 남는다")
        assertEquals(emptyList(), app.chess.users)
        assertNull(app.tetris.activeMatchID, "로그아웃한 사람의 테트리스 판이 남는다(새 계정 토큰으로 보고가 나간다)")
        assertEquals(emptyList(), app.tetris.users)
        assertFalse(app.games.hasLiveChessMatch || app.games.hasLiveTetrisMatch, "다음 계정의 입구가 앞 사람 판에 막힌다")
    }

    /** §8-17 #1: 테트리스 대결의 판돈 깃발이 폰 조립(PhoneTetrisHost)을 거쳐 스토어에 닿는다 — 꺼진 빌드는 신청 RPC 0, 켠 빌드(기준선)는 1. */
    @Test
    fun tetrisDuelFlagReachesTheStoreThroughTheAssembly() = runTest {
        fun TestScope.challengeCount(appConfig: AppConfig): Pair<Boolean, Int> {
            val h = PhoneHarness(this, appConfig = appConfig) { r ->
                when (r.rpcName) {
                    "tetris_challenge" -> Reply.Json("""{"status":"busy"}""")
                    "tetris_lobby", "tetris_state", "rummy_lobby" -> Reply.Offline
                    else -> null
                }
            }
            h.signIn()
            launch { h.app.tetris.challenge("u-9", TetrisDuelStake.three) }
            advanceUntilIdle()
            return h.app.tetris.duelsEnabled to h.count("tetris_challenge")
        }
        assertEquals(false to 0, challengeCount(AppConfig()), "깃발이 꺼진 빌드가 테트리스 판돈 신청을 냈다")
        assertEquals(true to 1, challengeCount(AppConfig(duelsEnabled = true)), "기준선: 켠 빌드는 신청 한 건")
    }

    /**
     * 탭을 옮길 때 생일 선물 시트를 띄운다 — 단, **게임 탭으로 들어갈 때는 띄우지 않는다**(그 탭의 대국 화면이 곧 선다 · 30초 수·15초 침묵이 걸린
     * 판을 시트가 덮으면 진다). 기준선(다른 입력): 나 탭으로 옮기면 띄운다.
     */
    @Test
    fun cakeGiftSheetRisesOnTabChangeExceptIntoTheGamesTab() = runTest {
        val pending = RepoFiles.readText("Sources/CheckMobileKit/Demo/Fixtures/me/rpc.character_gift_pending@demo-gift.json")
        val portraits = listOf(
            "aing", "aing_gold", "aing_rainbow", "aing_cake_strawberry", "aing_cake_choco",
            "fox", "ghost", "jellyfish", "robot", "shiba", "squirrel",
        )
        val h = PhoneHarness(this, drawableCharacters = portraits) { r -> if (r.rpcName == "character_gift_pending") Reply.Json(pending) else null }
        h.signIn()
        val app = h.app
        app.me.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(1, h.count("character_gift_pending"), "전제: 앞으로 올 때 선물을 묻는다(케이크를 그리는 빌드)")
        assertNotNull(app.me.cakeGiftSheet, "전제: 열린 선물이 스스로 선다")
        // 화면에 서기 전에 닫혔다(띄운 것으로 세지 않는다) — 다음 기회에 다시 선다.
        app.me.dismissCakeGiftSheet()
        assertNull(app.me.cakeGiftSheet)
        app.tabDidChange(PhoneTab.games)
        advanceUntilIdle()
        assertNull(app.me.cakeGiftSheet, "게임 탭으로 들어갈 때 케이크 시트를 띄웠다")
        app.tabDidChange(PhoneTab.me)
        advanceUntilIdle()
        assertNotNull(app.me.cakeGiftSheet, "다른 탭으로 옮기면 띄운다")
    }

    @Test
    fun tabChangeRefreshesCharactersOnlyWhenSignedIn() = runTest {
        val h = PhoneHarness(this)
        h.app.tabDidChange(PhoneTab.me)
        assertEquals(PhoneTab.me, h.app.router.selectedTab)
        assertEquals(0, h.server.requests.size, "로그인 전에는 아무것도 묻지 않는다")
        h.signIn()
        h.clockShift += 3600.0
        h.app.tabDidChange(PhoneTab.games)
        advanceUntilIdle()
        assertTrue(h.count("app_user_characters") >= 1, "탭을 바꾸면 캐릭터 표를 스로틀로 다시 묻는다")
    }
}
