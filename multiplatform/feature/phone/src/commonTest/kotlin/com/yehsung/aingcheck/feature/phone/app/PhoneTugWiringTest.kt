// 원본: 맥 Tests/checkTests/V03xxTugWiringTests.swift(조립 몫) @ feat/aing-tug — Android 폰 조립
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.net.realtime.RealtimeLinkConstants
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesBusyGame
import com.yehsung.aingcheck.core.stores.games.GamesBusyText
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
 * 폰 조립의 아잉 줄다리기 배선 + **떼어 내기 깃발**(`AppConfig.tugEnabled`). 깃발을 끄면 카드 · 받은 신청 배지 · 실시간 'tug' 가지 · 입구 막기 ·
 * 미션 꼬리가 모두 사라지고, 다른 게임이 내는 요청은 줄다리기가 없던 때와 같아야 한다(같은 장면을 켬 · 끔으로 두 번 돌려 요청 열을 견준다).
 */
@OptIn(ExperimentalCoroutinesApi::class)
class PhoneTugWiringTest {
    private companion object {
        const val PEER = "bbbbbbbb-0000-4000-8000-000000000002"
        const val NOW_MS = 1_789_621_500_000L
    }

    private var incoming = 0

    private fun lobbyText(): String =
        """{"status":"ok","server_now_ms":$NOW_MS,"stakes":[3,5,10],"beats":41,"line":15,"duration_ms":20000,""" +
            """"me":{"ruby_balance":10,"wins":0,"losses":0,"draws":0,"active_match_id":null,""" +
            """"incoming":[${(0 until incoming).joinToString(",") { """{"match_id":"7a7a0000-0000-4000-8000-00000000009$it","from":{"id":"$PEER","display_name":"비"},"stake":3,"expires_at_ms":${NOW_MS + 600_000}}""" }}],""" +
            """"outgoing":null},"users":[{"id":"$PEER","display_name":"비","capable":true,"is_working":true}]}"""

    private fun route(r: RecordedRequest): Reply? = when (r.rpcName) {
        "tug_lobby" -> Reply.Json(lobbyText())
        "tug_ranking" -> Reply.Json("""{"status":"ok","server_now_ms":$NOW_MS,"rows":[],"me":null}""")
        "tug_state" -> Reply.Offline
        "message_unread_summary" -> Reply.Json("""{"status":"ok","total":0,"peers":[]}""")
        "message_history_with_pokes", "message_history_with_reads", "message_history" -> Reply.missingFunction
        "app_user_directory", "message_blocks", "my_blocked_users", "blocked_users" -> Reply.Json("[]")
        "gomoku_lobby", "gomoku_inbox", "tetris_lobby", "chess_lobby", "rummy_lobby", "reversi_lobby", "crossy_duel_lobby", "alkkagi_lobby",
        "mahjong_lobby", "yut_lobby" -> Reply.missingFunction
        "work_phone_touch" -> Reply.Json("""{"status":"not_working"}""")
        else -> null
    }

    private fun TestScope.rig(tugEnabled: Boolean = true, duels: Boolean = true, transport: FakeTransport? = null): PhoneHarness {
        val h = PhoneHarness(this, transport = transport, appConfig = AppConfig(duelsEnabled = duels, tugEnabled = tugEnabled)) { route(it) }
        h.signIn()
        h.app.rummy.heartbeatEnabled = false
        return h
    }

    /** 배선 값: 실시간 칸 · 게임 탭 문맥 · 판 시작 문 · 미션 꼬리 · 나 탭 미션 줄. 빠지면 초인종이 null 에 말을 걸거나 판이 서도 화면이 안 열린다. */
    @Test
    fun assemblyWiresTheStoreEverywhere() = runTest {
        val h = PhoneHarness(this) { route(it) }
        val app = h.app
        assertTrue(AppConfig().tugEnabled, "떼어 내기 깃발의 기본은 켜짐이다")
        val tug = assertNotNull(app.tug)
        assertNotNull(app.realtime.tug)
        assertSame(tug, app.context.tug)
        assertSame(tug, app.gamesContext.tug)
        assertSame(tug, app.games.tug)
        assertNotNull(tug.onMatchFinished, "판 끝 일일 미션 고리")
        assertNotNull(tug.presentWindow, "판 시작 문(게임 탭이 단다)")
        assertTrue(app.me.context.meLinks.tugPlayable)
        assertEquals("", MeText.dailyMissionCaption("tug", "맥에서 할 수 있어요", tugPlayable = app.me.context.meLinks.tugPlayable))
        assertEquals("figure.strengthtraining.functional", MeText.dailyMissionIcon("tug"))
    }

    /** 깃발 끔: 스토어를 만들지 않는다 — 실시간 칸 · 게임 탭 문맥 · 입구 막기 · 미션 꼬리가 모두 '줄다리기 없음'이다. */
    @Test
    fun removalFlagOffBuildsNoTug() = runTest {
        val h = rig(tugEnabled = false)
        val app = h.app
        assertNull(app.tug)
        assertNull(app.realtime.tug)
        assertNull(app.context.tug)
        assertNull(app.games.tug)
        assertFalse(app.me.context.meLinks.tugPlayable)
        assertEquals("맥에서 할 수 있어요", MeText.dailyMissionCaption("tug", "맥에서 할 수 있어요", tugPlayable = app.me.context.meLinks.tugPlayable))
        assertFalse(app.games.hasLiveTugMatch)
        assertNull(app.games.tugEntryBlock)
    }

    /** 입구 막기 문구: 다른 판 때문에 막힌 줄다리기 입구와, 줄다리기 판 때문에 막힌 다른 입구가 서로의 이름을 말한다. */
    @Test
    fun busyTextNamesBothWays() {
        assertEquals("아잉 줄다리기 대결 중이에요", GamesBusyText.busyTitle(GamesBusyGame.tug))
        assertEquals("아잉 줄다리기 대결이 끝나면 오목을 신청할 수 있어요", GamesBusyText.busyHint(GamesBusyGame.tug, GamesBusyGame.gomoku))
        assertEquals("오목 판이 끝나면 아잉 줄다리기를 신청할 수 있어요", GamesBusyText.busyHint(GamesBusyGame.gomoku, GamesBusyGame.tug))
    }

    /** 같은 장면(게임 탭 활성 · 허브 · 소켓 조인 · 'tug' 초인종)을 깃발 켬 · 끔으로 돌린다. 끔은 줄다리기 요청 0 이고 나머지 요청은 켬과 같다. */
    @Test
    fun removalFlagOffKeepsOtherGamesRequestsAsBefore() = runTest {
        fun scenario(enabled: Boolean): Pair<List<String>, Int> {
            val transport = FakeTransport()
            val h = rig(tugEnabled = enabled, transport = transport)
            h.app.games.appDidBecomeActive()
            h.app.games.hubDidAppear()
            h.app.realtime.appDidBecomeActive()
            transport.emit(RealtimeTransportEvent.Opened)
            transport.emit(RealtimeTransportEvent.Joined)
            advanceTimeBy(3_000)
            runCurrent()
            val flushes = h.app.realtime.activityFlushCount
            transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.tugBroadcastEvent))
            advanceTimeBy(3_000)
            runCurrent()
            assertEquals(flushes, h.app.realtime.activityFlushCount, "'tug' 초인종이 메시지 조회로 샜다 enabled=$enabled")
            return h.rpcNames() to h.app.badges.games
        }
        val (on, badgeOn) = scenario(enabled = true)
        val (off, badgeOff) = scenario(enabled = false)
        assertTrue(on.count { it == "tug_lobby" } >= 2, "켬: 허브 · 조인 따라잡기 · 초인종이 로비를 읽는다 — $on")
        assertTrue(off.none { it.startsWith("tug_") }, "끔인데 줄다리기 요청이 나갔다: $off")
        assertEquals(on.filterNot { it.startsWith("tug_") }.sorted(), off.sorted(), "깃발을 끈 조립의 다른 게임 요청이 켠 조립과 다르다")
        assertEquals(badgeOn, badgeOff, "받은 신청이 없으면 배지는 같다")
    }

    /**
     * 받은 신청이 탭 배지에 선다(판돈 깃발 켬) · 판돈 깃발이 꺼진 빌드는 수락할 수 없어 세지 않는다. 두 조립은 같은 시험 스케줄러를 쓴다 — 둘째 조립의
     * 로그인(advanceUntilIdle)이 첫째의 만료 타이머까지 시간을 밀어 신청을 걷으므로, 값은 조립마다 그 자리에서 잰다.
     */
    @Test
    fun incomingInviteRaisesTheGamesBadgeOnlyWhenDuelsAreOn() = runTest {
        incoming = 1
        fun measure(duels: Boolean): Pair<Int?, Int> {
            val h = rig(duels = duels)
            h.app.games.appDidBecomeActive()
            h.app.games.hubDidAppear()
            advanceTimeBy(3_000)
            runCurrent()
            return h.app.games.tug?.visibleInvites?.size to h.app.games.badgeCount
        }
        val (seenOn, badgeOn) = measure(duels = true)
        val (seenOff, badgeOff) = measure(duels = false)
        assertEquals(1, seenOn)
        assertEquals(1, seenOff, "기준선: 로비는 같은 신청을 읽었다")
        assertEquals(1, badgeOn - badgeOff, "판돈 깃발이 꺼진 빌드는 줄다리기 신청을 배지에 세지 않는다 on=$badgeOn off=$badgeOff")
    }
}
