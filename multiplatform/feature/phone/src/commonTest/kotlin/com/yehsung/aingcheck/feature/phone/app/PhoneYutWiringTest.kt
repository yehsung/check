// 원본: 맥 Tests/checkTests/V03xxYutWiringTests.swift(조립 몫) @ feat/aing-yut — Android 폰 조립
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.net.realtime.RealtimeLinkConstants
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesBusyGame
import com.yehsung.aingcheck.core.stores.games.GamesBusyText
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.feature.phone.FakeTransport
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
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

/**
 * 폰 조립의 아잉 윷놀이 배선 + **떼어 내기 깃발**(`AppConfig.yutEnabled`). 깃발을 끄면 카드 · 받은 초대 배지 · 실시간 'yut' 가지 · 입구 막기 ·
 * 미션 꼬리가 모두 사라지고, 다른 게임이 내는 요청은 윷놀이가 없던 때와 같아야 한다(같은 장면을 켬 · 끔으로 두 번 돌려 요청 열을 견준다).
 * 윷놀이는 루비를 걸지 않는다 — 판돈 깃발(duelsEnabled)이 꺼진 빌드에서도 받은 초대를 배지에 센다(줄다리기와 다른 점).
 */
@OptIn(ExperimentalCoroutinesApi::class)
class PhoneYutWiringTest {
    private companion object {
        const val HOST = "bbbbbbbb-0000-4000-8000-000000000002"
        const val NOW_MS = 1_789_621_500_000L
    }

    private var invites = 0
    private var myRoom = false

    private fun lobbyText(): String {
        val inviteRows = (0 until invites).joinToString(",") {
            """{"id":"7a7a0000-0000-4000-8000-00000000009$it","status":"forming","is_public":false,"seats_max":2,"teams":false,""" +
                """"host":{"user_id":"$HOST","display_name":"비"},"joined_count":1,"expires_at_ms":${NOW_MS + 600_000}}"""
        }
        val room = if (myRoom) """{"id":"7a7a0000-0000-4000-8000-0000000000aa","status":"forming","seats_max":2}""" else "null"
        return """{"status":"ok","server_now_ms":$NOW_MS,"room_ttl_seconds":600,"max_invites":5,"decision_ms":15000,"pieces_per_side":4,""" +
            """"me":{"record":{"games":0,"wins":0},"room":$room,"active_match_id":null},"invites":[$inviteRows],"public_rooms":[],""" +
            """"users":[{"user_id":"$HOST","display_name":"비","capable":true,"is_working":true}]}"""
    }

    private fun route(r: RecordedRequest): Reply? = when (r.rpcName) {
        "yut_lobby" -> Reply.Json(lobbyText())
        "yut_ranking" -> Reply.Json("""{"status":"ok","rows":[],"me":null}""")
        "yut_state" -> Reply.Offline
        "message_unread_summary" -> Reply.Json("""{"status":"ok","total":0,"peers":[]}""")
        "message_history_with_pokes", "message_history_with_reads", "message_history" -> Reply.missingFunction
        "app_user_directory", "message_blocks", "my_blocked_users", "blocked_users" -> Reply.Json("[]")
        "gomoku_lobby", "gomoku_inbox", "tetris_lobby", "chess_lobby", "rummy_lobby", "reversi_lobby", "crossy_duel_lobby", "alkkagi_lobby",
        "mahjong_lobby", "tug_lobby" -> Reply.missingFunction
        "work_phone_touch" -> Reply.Json("""{"status":"not_working"}""")
        else -> null
    }

    private fun TestScope.rig(yutEnabled: Boolean = true, duels: Boolean = true, transport: FakeTransport? = null): PhoneHarness {
        val h = PhoneHarness(this, transport = transport, appConfig = AppConfig(duelsEnabled = duels, yutEnabled = yutEnabled)) { route(it) }
        h.signIn()
        h.app.rummy.heartbeatEnabled = false
        return h
    }

    /** 배선 값: 실시간 칸 · 게임 탭 문맥 · 화면 문 · 미션 꼬리 · 나 탭 미션 줄. 빠지면 초인종이 null 에 말을 걸거나 초대 말풍선이 화면을 못 연다. */
    @Test
    fun assemblyWiresTheStoreEverywhere() = runTest {
        val h = PhoneHarness(this) { route(it) }
        val app = h.app
        assertTrue(AppConfig().yutEnabled, "떼어 내기 깃발의 기본은 켜짐이다")
        val yut = assertNotNull(app.yut)
        assertNotNull(app.realtime.yut)
        assertSame(yut, app.context.yut)
        assertSame(yut, app.gamesContext.yut)
        assertSame(yut, app.games.yut)
        assertNotNull(yut.onMatchFinished, "판 끝 일일 미션 고리")
        assertNotNull(yut.presentWindow, "화면 문(게임 탭이 단다)")
        assertTrue(app.me.context.meLinks.yutPlayable)
        assertEquals("", MeText.dailyMissionCaption("yut", "맥에서 할 수 있어요", yutPlayable = app.me.context.meLinks.yutPlayable))
        assertEquals("circle.grid.cross", MeText.dailyMissionIcon("yut"))
        assertEquals(GamesDestination.Yut, GamesDestination.Yut)
    }

    /** 깃발 끔: 스토어를 만들지 않는다 — 실시간 칸 · 게임 탭 문맥 · 입구 막기 · 미션 꼬리가 모두 '윷놀이 없음'이다. */
    @Test
    fun removalFlagOffBuildsNoYut() = runTest {
        val h = rig(yutEnabled = false)
        val app = h.app
        assertNull(app.yut)
        assertNull(app.realtime.yut)
        assertNull(app.context.yut)
        assertNull(app.games.yut)
        assertFalse(app.me.context.meLinks.yutPlayable)
        assertEquals("맥에서 할 수 있어요", MeText.dailyMissionCaption("yut", "맥에서 할 수 있어요", yutPlayable = app.me.context.meLinks.yutPlayable))
        assertFalse(app.games.hasLiveYutMatch)
        assertNull(app.games.yutEntryBlock)
    }

    /** 입구 막기 문구: 다른 판 때문에 막힌 윷놀이 입구와, 윷놀이 판 때문에 막힌 다른 입구가 서로의 이름을 말한다. */
    @Test
    fun busyTextNamesBothWays() {
        assertEquals("아잉 윷놀이를 하는 중이에요", GamesBusyText.busyTitle(GamesBusyGame.yut))
        assertEquals("아잉 윷놀이 판이 끝나면 오목을 신청할 수 있어요", GamesBusyText.busyHint(GamesBusyGame.yut, GamesBusyGame.gomoku))
        assertEquals("오목 판이 끝나면 아잉 윷놀이를 할 수 있어요", GamesBusyText.busyHint(GamesBusyGame.gomoku, GamesBusyGame.yut))
    }

    /** 방에 앉은 것도 바쁨이다(서버 game__busy_users 가 윷 방 joined 를 본다) — 다른 아홉 입구가 윷놀이를 까닭으로 막힌다. */
    @Test
    fun seatedRoomBlocksOtherEntries() = runTest {
        myRoom = true
        val h = rig()
        h.app.games.appDidBecomeActive()
        h.app.games.hubDidAppear()
        advanceTimeBy(3_000)
        runCurrent()
        assertTrue(h.app.games.hasLiveYutMatch, "서버가 말한 내 방이 있으면 바쁨")
        assertEquals(GamesBusyGame.yut, h.app.games.gomokuEntryBlock)
        assertEquals(GamesBusyGame.yut, h.app.games.tugEntryBlock)
        assertEquals(GamesBusyGame.yut, h.app.games.mahjongEntryBlock)
        assertNull(h.app.games.yutEntryBlock, "제 판이 제 입구를 막지 않는다")
    }

    /** 같은 장면(게임 탭 활성 · 허브 · 소켓 조인 · 'yut' 초인종)을 깃발 켬 · 끔으로 돌린다. 끔은 윷놀이 요청 0 이고 나머지 요청은 켬과 같다. */
    @Test
    fun removalFlagOffKeepsOtherGamesRequestsAsBefore() = runTest {
        fun scenario(enabled: Boolean): Pair<List<String>, Int> {
            val transport = FakeTransport()
            val h = rig(yutEnabled = enabled, transport = transport)
            h.app.games.appDidBecomeActive()
            h.app.games.hubDidAppear()
            h.app.realtime.appDidBecomeActive()
            transport.emit(RealtimeTransportEvent.Opened)
            transport.emit(RealtimeTransportEvent.Joined)
            advanceTimeBy(3_000)
            runCurrent()
            val flushes = h.app.realtime.activityFlushCount
            transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.yutBroadcastEvent))
            advanceTimeBy(3_000)
            runCurrent()
            assertEquals(flushes, h.app.realtime.activityFlushCount, "'yut' 초인종이 메시지 조회로 샜다 enabled=$enabled")
            return h.rpcNames() to h.app.badges.games
        }
        val (on, badgeOn) = scenario(enabled = true)
        val (off, badgeOff) = scenario(enabled = false)
        assertTrue(on.count { it == "yut_lobby" } >= 2, "켬: 허브 · 조인 따라잡기 · 초인종이 로비를 읽는다 — $on")
        assertTrue(off.none { it.startsWith("yut_") }, "끔인데 윷놀이 요청이 나갔다: $off")
        assertEquals(on.filterNot { it.startsWith("yut_") }.sorted(), off.sorted(), "깃발을 끈 조립의 다른 게임 요청이 켠 조립과 다르다")
        assertEquals(badgeOn, badgeOff, "받은 초대가 없으면 배지는 같다")
    }

    /** 받은 초대가 탭 배지에 선다 — 루비를 걸지 않으므로 판돈 깃발이 꺼진 빌드도 센다. 값은 조립마다 그 자리에서 잰다(스케줄러 공유). */
    @Test
    fun incomingInviteRaisesTheGamesBadgeEvenWithDuelsOff() = runTest {
        invites = 1
        fun measure(duels: Boolean, enabled: Boolean = true): Pair<Int?, Int> {
            val h = rig(duels = duels, yutEnabled = enabled)
            h.app.games.appDidBecomeActive()
            h.app.games.hubDidAppear()
            advanceTimeBy(3_000)
            runCurrent()
            return h.app.games.yut?.visibleInvites?.size to h.app.games.badgeCount
        }
        val (seenOn, badgeOn) = measure(duels = true)
        val (seenOff, badgeOff) = measure(duels = false)
        val (_, badgeNoYut) = measure(duels = false, enabled = false)
        assertEquals(1, seenOn)
        assertEquals(1, seenOff, "기준선: 로비는 같은 초대를 읽었다")
        assertEquals(badgeOn, badgeOff, "판돈 깃발과 상관없이 윷놀이 초대를 센다 on=$badgeOn off=$badgeOff")
        assertEquals(1, badgeOff - badgeNoYut, "윷놀이가 없는 조립과 견주면 초대 하나만큼 높다 off=$badgeOff none=$badgeNoYut")
    }
}
