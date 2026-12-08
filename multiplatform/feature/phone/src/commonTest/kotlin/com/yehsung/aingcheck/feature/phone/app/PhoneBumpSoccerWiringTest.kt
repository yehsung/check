@file:OptIn(com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPreviewOnly::class)

// 원본: 아이폰 Sources/CheckMobileKit/App/MobileAppModel.swift(박치기 축구 1:1 조립) @ ios-soccer-1206 · 안드로이드 1:1 언덕 PhoneHillDuelWiringTest(xplat/c-hilldrive) 꼴 — Android
//
// 폰 조립의 아잉 박치기 축구 1:1 배선 + **문(능력 협상 — `bump_soccer_android_min_build`)** 노출. 문이 닫혀 있으면 1:1 입구(로비 1:1 칸 · 카드 칩) ·
// 받은 신청 · 탭 배지 · 알림 표면이 모두 숨는다. 같은 서버 응답에서 문 값만 바꿔 두 번 돌려 견준다(기준선이 다른 두 입력).
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.net.realtime.RealtimeLinkConstants
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelMatch
import com.yehsung.aingcheck.core.stores.bumpsoccer.stagePreview
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.me.signOut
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
class PhoneBumpSoccerWiringTest {
    private companion object {
        const val PEER = "bbbbbbbb-0000-4000-8000-000000000002"
        const val MATCH = "dddddddd-0000-4000-8000-0000000000d7"
        const val NOW_MS = 1_789_621_500_000L
    }

    /** 서버 문 값(하네스 앱은 `android/7`). 7 이하면 열림 · 8 이상이면 닫힘. */
    private var minBuild = 7L

    private fun lobbyText(): String =
        """{"status":"ok","server_now_ms":$NOW_MS,"stakes":[0],""" +
            """"me":{"ruby_balance":10,"wins":0,"losses":0,"draws":0,"active_match_id":null,""" +
            """"incoming":[{"match_id":"eeeeeeee-0000-4000-8000-000000000071","from":{"id":"$PEER","display_name":"비"},"stake":0,""" +
            """"expires_at_ms":${NOW_MS + 600_000}}],"outgoing":null},""" +
            """"users":[{"id":"$PEER","display_name":"비","capable":true,"is_working":true}]}"""

    private fun route(r: RecordedRequest): Reply? = when (r.rpcName) {
        "bump_soccer_android_min_build" -> Reply.Json("$minBuild")
        "bump_soccer_lobby" -> Reply.Json(lobbyText())
        "bump_soccer_ranking" -> Reply.Json("""{"status":"ok","server_now_ms":$NOW_MS,"rows":[]}""")
        "bump_soccer_state" -> Reply.Offline
        "message_unread_summary" -> Reply.Json("""{"status":"ok","total":0,"peers":[]}""")
        "message_history_with_pokes", "message_history_with_reads", "message_history" -> Reply.missingFunction
        "app_user_directory", "message_blocks", "my_blocked_users", "blocked_users" -> Reply.Json("[]")
        "gomoku_lobby", "gomoku_inbox", "tetris_lobby", "chess_lobby", "rummy_lobby", "reversi_lobby" -> Reply.missingFunction
        "work_phone_touch" -> Reply.Json("""{"status":"not_working"}""")
        else -> null
    }

    private fun TestScope.rig(duel: Boolean = true, transport: FakeTransport? = null): PhoneHarness {
        val h = PhoneHarness(this, transport = transport, appConfig = AppConfig(duelsEnabled = true, bumpSoccerDuelEnabled = duel)) { route(it) }
        h.signIn()
        h.app.rummy.heartbeatEnabled = false
        return h
    }

    /** 배선 값: 실시간 칸 · 게임 탭 문맥 · 같은 호스트 · 판 시작 문 · 화면 켜 두기 고리 · 입력 채널 만들기 · 문 build. 빠지면 초인종이 null 에 말을 건다. */
    @Test
    fun assemblyWiresTheStoreEverywhere() = runTest {
        val h = rig()
        val app = h.app
        assertTrue(AppConfig().bumpSoccerDuelEnabled, "떼어 내기 깃발의 기본은 켜짐이다")
        val duel = assertNotNull(app.bumpSoccer)
        assertNotNull(app.realtime.bumpSoccer)
        assertSame(duel, app.context.bumpSoccer)
        assertSame(duel, app.gamesContext.bumpSoccer)
        assertSame(duel, app.games.bumpSoccer)
        assertSame(app.gomokuHost, duel.host, "호스트는 오목과 같은 하나(같은 루비 칸 · 같은 세션)")
        assertNotNull(duel.presentWindow, "판 시작 문(게임 탭이 단다)")
        assertNotNull(duel.onHoldingActivityChange, "판 중 화면 켜 두기")
        assertNotNull(duel.onMatchStarted)
        assertEquals(7L, duel.appBuild(), "문은 이 앱 신원 build 로 잰다")
    }

    /** 깃발 끔: 스토어를 만들지 않는다 — 같은 장면에서 bump_soccer_* 요청 0 · 입구 없음(화면은 연습만). */
    @Test
    fun removalFlagOffBuildsNoDuel() = runTest {
        val h = rig(duel = false)
        assertNull(h.app.bumpSoccer)
        assertNull(h.app.realtime.bumpSoccer)
        assertNull(h.app.games.bumpSoccer)
        assertFalse(h.app.games.bumpSoccerEntryVisible)
        h.app.games.hubDidAppear()
        advanceTimeBy(3_000)
        runCurrent()
        assertTrue(h.rpcNames().none { it.startsWith("bump_soccer") }, "깃발 끔인데 박치기 축구 1:1 요청이 나갔다: ${h.rpcNames()}")
    }

    /**
     * 문(노출): 같은 로비(받은 신청 하나) · 문 값만 다르다. 닫힘 = 입구 숨김 · 배지 0 · 받은 신청 0 · 로비 조회 0 · 알림 0.
     * 열림 = 입구 · 배지 1 · 알림 1. 열렸다 다시 닫히면(서버가 문을 올림) 같은 로비 값에서도 다시 숨는다.
     */
    @Test
    fun doorDecidesEntryBadgeInvitesAndAlerts() = runTest {
        minBuild = 8
        val closed = rig()
        val closedDuel = closed.app.bumpSoccer!!
        var closedAlerts = 0
        closedDuel.onInviteArrived = { closedAlerts += 1 }
        closed.app.games.hubDidAppear()
        advanceTimeBy(3_000)
        runCurrent()
        assertTrue(closed.count("bump_soccer_android_min_build") >= 1, "허브가 문을 물었다")
        assertFalse(closedDuel.doorOpen)
        assertFalse(closed.app.games.bumpSoccerEntryVisible, "문이 닫혔는데 입구가 섰다")
        assertEquals(0, closed.count("bump_soccer_lobby"), "문이 닫히면 로비를 부르지 않는다")
        assertEquals(0, closed.app.badges.games)
        assertEquals(0, closedAlerts)

        minBuild = 7
        val open = rig()
        val openDuel = open.app.bumpSoccer!!
        var openAlerts = 0
        openDuel.onInviteArrived = { openAlerts += 1 }
        open.app.games.hubDidAppear()
        advanceTimeBy(3_000)
        runCurrent()
        assertTrue(openDuel.doorOpen)
        assertTrue(open.app.games.bumpSoccerEntryVisible)
        assertEquals(1, openDuel.visibleInvites.size)
        assertEquals(1, open.app.badges.games, "받은 신청이 탭 배지에 선다")
        assertEquals(1, openAlerts)

        minBuild = 8
        val job = launch { openDuel.refreshDoor(force = true) }
        runCurrent()
        job.join()
        assertEquals(1, openDuel.lobby?.me?.incoming?.size, "서버 사실은 든다")
        assertFalse(open.app.games.bumpSoccerEntryVisible)
        assertEquals(0, open.app.badges.games, "문이 닫혔는데 배지가 남았다")
        assertTrue(openDuel.visibleInvites.isEmpty())
    }

    /** 실시간 'bump_soccer' 초인종이 스토어에 닿는다(문이 열렸으면 로비를 다시 읽는다) — 메시지 조회로 새지 않는다. */
    @Test
    fun bumpSoccerDoorbellReachesTheStore() = runTest {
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
        val lobbies = h.count("bump_soccer_lobby")
        val flushes = h.app.realtime.activityFlushCount
        transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.bumpSoccerBroadcastEvent))
        advanceTimeBy(3_000)
        runCurrent()
        assertTrue(h.count("bump_soccer_lobby") > lobbies, "초인종이 로비를 다시 읽지 않았다")
        assertEquals(flushes, h.app.realtime.activityFlushCount, "'bump_soccer' 초인종이 메시지 조회로 샜다")
    }

    /**
     * 판 시작 문: 코어가 presentWindow 를 부르면 게임 탭이 박치기 축구 화면을 연다(앱이 앞 · 화면이 안 떠 있을 때만). 화면이 떠 있으면 또 쌓지 않는다.
     * 화면이 뜨면 준비 보고의 문(isWindowVisible)이 열리고, 사라지면 닫힌다(닫기는 기권이 아니다 — 판은 그대로).
     */
    @Test
    fun matchStartOpensTheScreenOnceAndScreenLifeDrivesTheWindow() = runTest {
        val h = rig()
        val games = h.app.games
        val duel = h.app.bumpSoccer!!
        games.appDidBecomeActive()
        h.app.router.drainRequests()
        duel.presentWindow?.invoke()
        val opened = h.app.router.drainRequests()
        assertTrue(opened.toString().contains(GamesDestination.BumpSoccer.toString()), "판 시작이 화면을 안 열었다: $opened")
        games.bumpSoccerScreenDidAppear()
        assertTrue(games.isBumpSoccerScreenVisible)
        assertTrue(duel.isWindowVisible, "화면이 떴는데 준비 보고의 문이 닫혀 있다")
        h.app.router.drainRequests()
        duel.presentWindow?.invoke()
        assertTrue(h.app.router.drainRequests().isEmpty(), "화면이 떠 있는데 또 쌓았다")
        duel.stagePreview(match = BumpSoccerDuelMatch(id = MATCH, opponentID = PEER))
        games.bumpSoccerScreenDidDisappear()
        assertFalse(duel.isWindowVisible)
        assertNotNull(duel.match, "화면 닫기는 기권이 아니다 — 안 끝난 판은 남는다")
    }

    /** 로그아웃: 1:1 스토어를 비운다 — 안 비우면 다음 사람이 앞 계정의 판 · 신청 · 문을 본다. */
    @Test
    fun signOutResetsBumpSoccer() = runTest {
        val h = rig()
        val duel = h.app.bumpSoccer!!
        val door = launch { duel.refreshDoor(force = true) }
        runCurrent()
        door.join()
        assertTrue(duel.doorOpen, "기준선: 로그아웃 전 문이 열려 있다")
        duel.stagePreview(match = BumpSoccerDuelMatch(id = MATCH, opponentID = PEER))
        assertTrue(h.app.games.hasLiveBumpSoccerMatch, "진행 중 판은 진행 판으로 센다")
        val job = launch { h.app.me.signOut() }
        advanceTimeBy(3_000)
        runCurrent()
        job.join()
        assertFalse(h.app.session.isSignedIn)
        assertNull(duel.match, "다음 사람이 앞 계정의 판을 본다")
        assertFalse(duel.doorOpen)
        assertTrue(duel.resetGeneration >= 1, "로그아웃 사슬이 박치기 축구 1:1 을 안 비웠다")
        assertFalse(h.app.games.hasLiveBumpSoccerMatch)
    }
}
