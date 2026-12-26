// 원본: 없음 — 숨겨 둔 두 게임(박치기 축구 · 혼자 하는 탱크)을 안 싣는 앱의 폰 조립(core:foundation ShippedGames).
//
// 같은 조립 깃발 · 같은 서버 응답 · 같은 장면(게임 탭 열기 → 초인종 → 방에서 선 판)을 두 번 돌린다. 내는 앱의 모양 = 축구 요청 0 · 메시지 조회로 안 샘.
// 기준선(개발판) = 같은 장면에서 축구 요청이 나간다 — 위 0 이 거저 초록이 아니다.
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.foundation.ship.likeTheShippedApp
import com.yehsung.aingcheck.core.net.realtime.RealtimeLinkConstants
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame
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
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneHiddenGamesLeftOutTest {
    private companion object {
        const val PEER = "bbbbbbbb-0000-4000-8000-000000000002"
        const val MATCH = "dddddddd-0000-4000-8000-0000000000d7"
        const val NOW_MS = 1_789_621_500_000L
    }

    /** 옛 축구 신청 하나가 와 있고 문도 열린 응답(하네스 앱은 `android/7`). */
    private fun route(r: RecordedRequest): Reply? = when (r.rpcName) {
        "bump_soccer_android_min_build" -> Reply.Json("7")
        "bump_soccer_lobby" -> Reply.Json(
            """{"status":"ok","server_now_ms":$NOW_MS,"stakes":[0],"me":{"ruby_balance":10,"wins":0,"losses":0,"draws":0,"active_match_id":null,""" +
                """"incoming":[{"match_id":"eeeeeeee-0000-4000-8000-000000000071","from":{"id":"$PEER","display_name":"비"},"stake":0,""" +
                """"expires_at_ms":${NOW_MS + 600_000}}],"outgoing":null},"users":[]}""",
        )
        "bump_soccer_ranking" -> Reply.Json("""{"status":"ok","server_now_ms":$NOW_MS,"rows":[]}""")
        "bump_soccer_state" -> Reply.Offline
        "message_unread_summary" -> Reply.Json("""{"status":"ok","total":0,"peers":[]}""")
        "message_history_with_pokes", "message_history_with_reads", "message_history" -> Reply.missingFunction
        "app_user_directory", "message_blocks", "my_blocked_users", "blocked_users" -> Reply.Json("[]")
        "gomoku_lobby", "gomoku_inbox", "tetris_lobby", "chess_lobby", "rummy_lobby", "reversi_lobby" -> Reply.missingFunction
        "work_phone_touch" -> Reply.Json("""{"status":"not_working"}""")
        else -> null
    }

    private fun TestScope.rig(transport: FakeTransport): PhoneHarness {
        val h = PhoneHarness(this, transport = transport, appConfig = AppConfig(duelsEnabled = true, bumpSoccerDuelEnabled = true)) { route(it) }
        h.signIn()
        h.app.rummy.heartbeatEnabled = false
        return h
    }

    /** 초인종 하나가 더 부른 요청(조용한 3초보다 많은 이름) · 메시지 조회 횟수 · 그때의 게임 배지. */
    private class Bell(val extra: List<String>, val messageFlushes: Int, val badge: Int)

    /** 게임 탭을 열고 → 축구 초인종이 오고 → 축구 방에서 판이 선다. */
    private fun TestScope.oldSoccerArrives(h: PhoneHarness, transport: FakeTransport): Bell {
        h.app.games.appDidBecomeActive()
        h.app.games.hubDidAppear()
        h.app.realtime.appDidBecomeActive()
        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        advanceTimeBy(3_000)
        runCurrent()
        val settled = h.rpcNames().size
        advanceTimeBy(3_000)
        runCurrent()
        val quiet = h.rpcNames().drop(settled).groupingBy { it }.eachCount()
        val before = h.rpcNames().size
        val flushes = h.app.realtime.activityFlushCount
        transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.bumpSoccerBroadcastEvent))
        advanceTimeBy(3_000)
        runCurrent()
        val rung = h.rpcNames().drop(before).groupingBy { it }.eachCount()
        val extra = rung.filter { (name, n) -> n > (quiet[name] ?: 0) }.keys.toList()
        val bell = Bell(extra, h.app.realtime.activityFlushCount - flushes, h.app.badges.games)
        val rooms = assertNotNull(h.app.context.duelRooms)
        assertNotNull(rooms.onJoined).invoke(DuelRoomGame.bumpSoccer, MATCH)
        assertNotNull(rooms.onRoomStarted).invoke(DuelRoomGame.bumpSoccer, MATCH)
        advanceTimeBy(3_000)
        runCurrent()
        return bell
    }

    /** 없으면: 축구를 안 싣는 앱에 옛 신청 · 초인종 · 방이 오면 없는 스토어를 찾다 꺼지거나, 초인종마다 메시지를 다시 읽는다. */
    @Test
    fun oldSoccerSignalsAskNothing() = runTest {
        likeTheShippedApp {
            val transport = FakeTransport()
            val h = rig(transport)
            assertNull(h.app.bumpSoccer)
            assertNull(h.app.context.bumpSoccer, "스토어가 만들어졌다")
            assertNull(h.app.gamesContext.bumpSoccer)
            assertNull(h.app.games.bumpSoccer)
            assertNull(h.app.realtime.bumpSoccer)
            val bell = oldSoccerArrives(h, transport)
            assertTrue(h.rpcNames().none { it.startsWith("bump_soccer") }, "안 싣는 게임의 요청이 나갔다: ${h.rpcNames()}")
            assertEquals(emptyList(), bell.extra, "축구 초인종이 헛조회를 불렀다")
            assertEquals(0, bell.messageFlushes, "축구 초인종이 메시지 조회로 샜다")
            assertEquals(0, bell.badge, "없는 게임의 신청을 배지에 셌다")
            assertFalse(h.app.games.bumpSoccerEntryVisible)
            assertFalse(h.app.games.hasLiveBumpSoccerMatch)
        }
    }

    /** 기준선: 개발판은 같은 장면에서 스토어가 서고 축구 요청이 나간다. */
    @Test
    fun theSameSceneAsksWhenSoccerIsIn() = runTest {
        val transport = FakeTransport()
        val h = rig(transport)
        assertNotNull(h.app.bumpSoccer)
        assertNotNull(h.app.realtime.bumpSoccer)
        val bell = oldSoccerArrives(h, transport)
        assertTrue(bell.extra.any { it.startsWith("bump_soccer") }, "초인종이 축구를 다시 읽지 않았다: ${bell.extra}")
        assertEquals(0, bell.messageFlushes)
        assertEquals(1, bell.badge, "받은 신청이 배지에 선다")
    }
}
