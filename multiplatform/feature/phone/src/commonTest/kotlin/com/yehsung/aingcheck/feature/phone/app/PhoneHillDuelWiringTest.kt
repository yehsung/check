// 원본: Sources/CheckMobileKit/App/MobileAppModel.swift(언덕 드라이브 1:1 조립) @ ios-hill-1206 · 맥 WorkTimerStore 의 hillDuel 배선 @ bb540cd4 — Android
//
// 폰 조립의 아잉 언덕 드라이브 1:1 배선 + **문(능력 협상 — `hill_duel_android_min_build`)** 노출. 문이 닫혀 있으면 입구(허브 카드) · 받은 신청 ·
// 탭 배지 · 알림 표면이 모두 숨는다(맥 1:1 검토 규칙 5). 같은 서버 응답에서 문 값만 바꿔 두 번 돌려 견준다(기준선이 다른 두 입력).
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.net.realtime.RealtimeLinkConstants
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.me.signOut
import com.yehsung.aingcheck.core.wire.games.HillDuelStatePayload
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.feature.phone.FakeTransport
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneHillDuelWiringTest {
    private companion object {
        const val PEER = "bbbbbbbb-0000-4000-8000-000000000002"
        const val MATCH = "dddddddd-0000-4000-8000-0000000000d7"
        const val NOW_MS = 1_789_621_500_000L
    }

    /** 서버 문 값(하네스 앱은 `android/7`). 7 이하면 열림 · 8 이상이면 닫힘. */
    private var minBuild = 7L

    private fun lobbyText(): String =
        """{"status":"ok","server_now_ms":$NOW_MS,"stakes":[3,5,10],"goal_m":1000,"limit_s":180,"terrain_version":2,"physics_version":2,""" +
            """"me":{"ruby_balance":10,"wins":0,"losses":0,"draws":0,"active_match_id":null,""" +
            """"incoming":[{"match_id":"eeeeeeee-0000-4000-8000-000000000071","from":{"id":"$PEER","display_name":"비"},"stake":3,""" +
            """"expires_at_ms":${NOW_MS + 600_000},"terrain_version":2,"physics_version":2}],"outgoing":null},""" +
            """"users":[{"id":"$PEER","display_name":"비","capable":true,"is_working":true}]}"""

    private fun route(r: RecordedRequest): Reply? = when (r.rpcName) {
        "hill_duel_android_min_build" -> Reply.Json("$minBuild")
        "hill_duel_lobby" -> Reply.Json(lobbyText())
        "hill_duel_ranking" -> Reply.Json("""{"status":"ok","server_now_ms":$NOW_MS,"rows":[]}""")
        "hill_duel_state" -> Reply.Offline
        "message_unread_summary" -> Reply.Json("""{"status":"ok","total":0,"peers":[]}""")
        "message_history_with_pokes", "message_history_with_reads", "message_history" -> Reply.missingFunction
        "app_user_directory", "message_blocks", "my_blocked_users", "blocked_users" -> Reply.Json("[]")
        "gomoku_lobby", "gomoku_inbox", "tetris_lobby", "chess_lobby", "rummy_lobby", "reversi_lobby" -> Reply.missingFunction
        "work_phone_touch" -> Reply.Json("""{"status":"not_working"}""")
        else -> null
    }

    private fun TestScope.rig(hill: Boolean = true, transport: FakeTransport? = null): PhoneHarness {
        val h = PhoneHarness(this, transport = transport, appConfig = AppConfig(duelsEnabled = true, hillDuelEnabled = hill)) { route(it) }
        h.signIn()
        h.app.rummy.heartbeatEnabled = false
        return h
    }

    /** 배선 값: 실시간 칸 · 게임 탭 문맥 · 같은 호스트(루비 칸 하나) · 판 시작 문 · 화면 켜 두기 고리. 빠지면 초인종이 null 에 말을 건다. */
    @Test
    fun assemblyWiresTheStoreEverywhere() = runTest {
        val h = rig()
        val app = h.app
        assertTrue(AppConfig().hillDuelEnabled, "떼어 내기 깃발의 기본은 켜짐이다")
        val hill = assertNotNull(app.hillDuel)
        assertNotNull(app.realtime.hillDuel)
        assertSame(hill, app.context.hillDuel)
        assertSame(hill, app.gamesContext.hillDuel)
        assertSame(hill, app.games.hillDuel)
        assertSame(app.gomokuHost, hill.host, "호스트는 오목과 같은 하나(같은 루비 칸)")
        assertNotNull(hill.presentWindow, "판 시작 문(게임 탭이 단다)")
        assertNotNull(hill.onHoldingActivityChange, "판 중 화면 켜 두기")
        assertNotNull(hill.onMatchStarted)
        assertEquals(7L, hill.appBuild(), "문은 이 앱의 판 머리글(android/7) build 로 잰다")
    }

    /**
     * 문 build 는 앱 신원에서 — 판 머리글(`x-aing-client`)을 안 다는 조립(기기 스텁 앱 꼴)에서도 7 이다. 없으면: 머리글 읽기가 null → 문이 늘 닫혀
     * 입구가 영영 안 선다(12-07 에뮬레이터 증거 실행이 잡은 것). 기준선: 같은 하네스의 머리글 있는 조립도 7(둘이 같아야 한다).
     */
    @Test
    fun doorBuildComesFromTheAppIdentityEvenWithoutTheClientHeader() = runTest {
        val h = rig()
        val e = h.env
        val bare = PhoneAppModel(
            PhoneEnvironment(
                service = h.server.service(h.clock, clientHeader = null),
                vault = e.vault, prefs = e.prefs, appInfo = e.appInfo, installationIdentity = e.installationIdentity, clock = e.clock,
                instanceGuard = e.instanceGuard, appConfig = e.appConfig, scope = e.scope, realtimeTransport = null, runsTimers = false,
                widgetFile = e.widgetFile, reloadWidgetTimelines = {}, todoStorage = e.todoStorage, collation = e.collation,
                drawableCharacters = e.drawableCharacters, knownCharacterIDs = e.knownCharacterIDs,
            ),
        )
        assertNull(bare.environment.service.clientHeader, "전제: 머리글 없는 조립")
        assertEquals(7L, assertNotNull(h.app.hillDuel).appBuild())
        assertEquals(7L, assertNotNull(bare.hillDuel).appBuild(), "머리글이 없으면 문이 늘 닫힌다")
    }

    /** 깃발 끔: 스토어를 만들지 않는다 — 같은 장면에서 hill_duel_* 요청 0 · 입구 없음. */
    @Test
    fun removalFlagOffBuildsNoHillDuel() = runTest {
        val h = rig(hill = false)
        assertNull(h.app.hillDuel)
        assertNull(h.app.realtime.hillDuel)
        assertNull(h.app.games.hillDuel)
        assertFalse(h.app.games.hillDuelEntryVisible)
        h.app.games.hubDidAppear()
        advanceTimeBy(3_000)
        runCurrent()
        assertTrue(h.rpcNames().none { it.startsWith("hill_duel") }, "깃발 끔인데 언덕 1:1 요청이 나갔다: ${h.rpcNames()}")
    }

    /**
     * 규칙 5(노출): 같은 로비(받은 신청 하나) · 문 값만 다르다. 닫힘 = 입구 숨김 · 배지 0 · 받은 신청 0 · 로비 조회 0 · 알림 0.
     * 열림 = 입구 · 배지 1 · 알림 1. 열렸다 다시 닫히면(서버가 문을 올림) 같은 로비 값에서도 다시 숨는다.
     */
    @Test
    fun doorDecidesEntryBadgeInvitesAndAlerts() = runTest {
        minBuild = 8
        val closed = rig()
        val closedHill = closed.app.hillDuel!!
        var closedAlerts = 0
        closedHill.onInviteArrived = { closedAlerts += 1 }
        closed.app.games.hubDidAppear()
        advanceTimeBy(3_000)
        runCurrent()
        assertTrue(closed.count("hill_duel_android_min_build") >= 1, "허브가 문을 물었다")
        assertFalse(closedHill.doorOpen)
        assertFalse(closed.app.games.hillDuelEntryVisible, "문이 닫혔는데 입구가 섰다")
        assertEquals(0, closed.count("hill_duel_lobby"), "문이 닫히면 로비를 부르지 않는다")
        assertEquals(0, closed.app.badges.games)
        assertEquals(0, closedAlerts)

        minBuild = 7
        val open = rig()
        val openHill = open.app.hillDuel!!
        var openAlerts = 0
        openHill.onInviteArrived = { openAlerts += 1 }
        open.app.games.hubDidAppear()
        advanceTimeBy(3_000)
        runCurrent()
        assertTrue(openHill.doorOpen)
        assertTrue(open.app.games.hillDuelEntryVisible)
        assertEquals(1, openHill.visibleInvites.size)
        assertEquals(1, open.app.badges.games, "받은 신청이 탭 배지에 선다")
        assertEquals(1, openAlerts)

        // 문이 다시 닫힌다 — 들고 있던 로비(받은 신청 하나)는 그대로인데 입구 · 배지가 사라진다.
        minBuild = 8
        val job = launch { openHill.refreshDoor(force = true) }
        runCurrent()
        job.join()
        assertEquals(1, openHill.lobby?.me?.incoming?.size, "서버 사실은 든다")
        assertFalse(open.app.games.hillDuelEntryVisible)
        assertEquals(0, open.app.badges.games, "문이 닫혔는데 배지가 남았다")
        assertTrue(openHill.visibleInvites.isEmpty())
    }

    /** 실시간 'hill_duel' 초인종이 스토어에 닿는다(문이 열렸으면 로비를 다시 읽는다) — 메시지 조회로 새지 않는다. */
    @Test
    fun hillDuelDoorbellReachesTheStore() = runTest {
        minBuild = 7
        val transport = FakeTransport()
        val h = rig(transport = transport)
        h.app.games.appDidBecomeActive()
        h.app.games.hubDidAppear()
        h.app.realtime.appDidBecomeActive()
        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        advanceTimeBy(3_000)
        runCurrent()
        val lobbies = h.count("hill_duel_lobby")
        val flushes = h.app.realtime.activityFlushCount
        transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.hillDuelBroadcastEvent))
        advanceTimeBy(3_000)
        runCurrent()
        assertTrue(h.count("hill_duel_lobby") > lobbies, "초인종이 로비를 다시 읽지 않았다")
        assertEquals(flushes, h.app.realtime.activityFlushCount, "'hill_duel' 초인종이 메시지 조회로 샜다")
    }

    /** 로그아웃: 언덕 1:1 스토어를 비운다 — 안 비우면 다음 사람이 앞 계정의 판 · 신청 · 문을 본다. */
    @Test
    fun signOutResetsHillDuel() = runTest {
        val h = rig()
        val hill = h.app.hillDuel!!
        hill.applyState(
            SwiftJson.decode(
                HillDuelStatePayload.serializer(),
                """{"match_id":"$MATCH","status":"active","stake":3,"seed":7,"terrain_version":2,"physics_version":2,"goal_m":1000,"limit_s":180,""" +
                    """"server_now_ms":$NOW_MS,"start_at_ms":${NOW_MS + 3_000},"me":{"id":"${PhoneHarness.ME}","ready":true,"seq":1},""" +
                    """"opponent":{"id":"$PEER","display_name":"비","ready":true,"seq":1},"my_device":"this","frames":null}""",
            ),
        )
        val door = launch { hill.refreshDoor(force = true) }
        runCurrent()
        door.join()
        assertTrue(hill.doorOpen, "기준선: 로그아웃 전 문이 열려 있다")
        assertNotNull(hill.match)
        assertTrue(h.app.games.hasLiveHillDuelMatch, "진행 중 판은 다른 대결 입구를 막는다")
        val job = launch { h.app.me.signOut() }
        advanceTimeBy(3_000)
        runCurrent()
        job.join()
        assertFalse(h.app.session.isSignedIn)
        assertNull(hill.match, "다음 사람이 앞 계정의 판을 본다")
        assertFalse(hill.doorOpen)
        assertTrue(hill.resetGeneration >= 1, "로그아웃 사슬이 언덕 1:1 을 안 비웠다")
        assertFalse(h.app.games.hasLiveHillDuelMatch)
    }
}
