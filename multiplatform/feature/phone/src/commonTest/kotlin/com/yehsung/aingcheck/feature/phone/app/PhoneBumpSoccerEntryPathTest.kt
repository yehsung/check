@file:OptIn(com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPreviewOnly::class)

// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesStore.swift(onMatchStarted · pendingBumpSoccerPresentID · bumpSoccerDidBecomeActive ·
//   hasLiveBumpSoccerMatch · 여덟 입구의 `.bumpSoccer`) · App/MobileAppModel.swift(adoptRoomMatch `case .bumpSoccer`) @ ios-soccer-1206 c8f9640c — Android 12-08
//
// 판 화면 밖에서 박치기 축구 1:1 로 들어가는 길(푸시 · 딥링크는 세 기기 모두 없다 — 초인종 · 배지 · 대기방 · 돌아올 때 화면 열기):
//   ① 앱이 뒤에 있을 때 판이 시작되면 판 id 를 적어 두고 돌아올 때 화면을 쌓는다(안 쌓으면 준비 보고가 안 나가 30초 뒤 no_show).
//   ② 같은 계정 다른 기기 판은 폰 화면을 빼앗지 않는다 · 이 기기 판이 서면 연습을 접는다(RULES §2.12).
//   ③ 축구 1:1 판 중에는 다른 여덟 게임 입구가 '아잉 박치기 축구 대결 중이에요'로 막힌다(끝난 판의 낡은 로비 id 는 막지 않는다).
//   ④ 대기방에서 선 축구 판을 축구 스토어가 받는다(판 state + 로비) · 축구 초인종이 방 숨을 부른다.
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.net.realtime.RealtimeEffect
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelMatch
import com.yehsung.aingcheck.core.stores.bumpsoccer.stagePreview
import com.yehsung.aingcheck.core.stores.games.GamesBusyGame
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.feature.phone.realtime.PhoneRealtimeRunner
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneBumpSoccerEntryPathTest {
    private companion object {
        const val PEER = "bbbbbbbb-0000-4000-8000-000000000002"
        const val MATCH = "dddddddd-0000-4000-8000-0000000000d7"
        const val NOW_MS = 1_789_621_500_000L
    }

    private var activeMatch: String? = null
    private val seen = mutableListOf<Pair<String, String>>()

    private fun lobbyText(): String =
        """{"status":"ok","server_now_ms":$NOW_MS,"stakes":[0],""" +
            """"me":{"ruby_balance":10,"wins":0,"losses":0,"draws":0,"active_match_id":${activeMatch?.let { "\"$it\"" } ?: "null"},""" +
            """"incoming":[],"outgoing":null},"users":[]}"""

    private fun route(r: RecordedRequest): Reply? {
        r.rpcName?.let { seen += it to r.bodyText }
        return when (r.rpcName) {
            "bump_soccer_android_min_build" -> Reply.Json("7")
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
    }

    private fun TestScope.rig(): PhoneHarness {
        val h = PhoneHarness(this, appConfig = AppConfig(duelsEnabled = true, bumpSoccerDuelEnabled = true)) { route(it) }
        h.signIn()
        h.app.rummy.heartbeatEnabled = false
        return h
    }

    private fun live(id: String = MATCH) = BumpSoccerDuelMatch(id = id, opponentID = PEER, opponentName = "비", meReady = true)

    private fun PhoneHarness.openedSoccer(): Boolean = app.router.drainRequests().toString().contains(GamesDestination.BumpSoccer.toString())

    /** ① 앱이 뒤에 있을 때 판이 서면 적어 두고, 돌아오면 그때 화면을 쌓는다(한 번만). */
    @Test
    fun matchStartedInBackgroundOpensTheScreenOnReturn() = runTest {
        val h = rig()
        val games = h.app.games
        val duel = h.app.bumpSoccer!!
        var quits = 0
        games.quitBumpSoccerPractice = { quits += 1 }
        games.appDidBecomeActive()
        runCurrent()
        h.app.router.drainRequests()
        games.appDidEnterBackground()
        runCurrent()
        duel.stagePreview(match = live())
        duel.onMatchStarted!!.invoke(live())
        assertEquals(MATCH, games.pendingBumpSoccerPresentID, "뒤에서 선 판을 적어 두지 않았다 — 돌아와도 화면이 안 선다")
        assertEquals(1, quits, "이 기기 판이 섰는데 연습을 안 접었다")
        assertFalse(h.openedSoccer(), "앱이 뒤에 있는데 화면을 쌓았다")
        games.appDidBecomeActive()
        runCurrent()
        assertTrue(h.openedSoccer(), "돌아왔는데 뒤에서 선 판의 화면을 안 열었다 — 준비 보고가 안 나가 no_show 로 닫힌다")
        assertNull(games.pendingBumpSoccerPresentID)
        games.appDidEnterBackground()
        games.appDidBecomeActive()
        runCurrent()
        assertFalse(h.openedSoccer(), "한 번 연 판을 돌아올 때마다 또 쌓았다")
    }

    /** ② 앞에 있으면 바로 연다 · 다른 기기 판은 열지도 연습을 접지도 않는다 · 적어 둔 판이 아니면 돌아와도 안 연다. */
    @Test
    fun otherDeviceMatchNeverTakesThePhoneScreen() = runTest {
        val h = rig()
        val games = h.app.games
        val duel = h.app.bumpSoccer!!
        var quits = 0
        games.quitBumpSoccerPractice = { quits += 1 }
        games.appDidBecomeActive()
        runCurrent()
        h.app.router.drainRequests()
        duel.onMatchStarted!!.invoke(live().copy(otherDevice = true))
        assertFalse(h.openedSoccer(), "같은 계정 다른 기기 판에 폰 화면을 빼앗았다")
        assertEquals(0, quits)
        duel.onMatchStarted!!.invoke(live())
        assertTrue(h.openedSoccer(), "앱이 앞에 있는데 이 기기 판 화면을 안 열었다")
        assertEquals(1, quits)
        // 적어 두지 않은 진행 판(초인종으로 안 판)은 돌아와도 화면을 쌓지 않는다 — 판 state 만 다시 읽는다.
        games.appDidEnterBackground()
        duel.stagePreview(match = live())
        seen.clear()
        games.appDidBecomeActive()
        runCurrent()
        assertFalse(h.openedSoccer())
        assertTrue(seen.any { it.first == "bump_soccer_state" }, "돌아왔는데 흐르는 판의 state 를 안 물었다")
    }

    /** ③ 축구 1:1 판 중에는 다른 여덟 입구가 막힌다. 끝난 판을 쥐고 있으면 로비의 같은 id(낡음)는 막지 않는다. */
    @Test
    fun liveSoccerMatchBlocksEveryOtherDuelEntry() = runTest {
        val h = rig()
        val games = h.app.games
        val duel = h.app.bumpSoccer!!
        assertNull(games.chessEntryBlock, "기준선: 판이 없으면 막지 않는다")
        duel.stagePreview(match = live())
        val blocks = mapOf(
            "chess" to games.chessEntryBlock, "gomoku" to games.gomokuEntryBlock, "tetris" to games.tetrisEntryBlock,
            "rummy" to games.rummyEntryBlock, "reversi" to games.reversiEntryBlock, "crossyDuel" to games.crossyDuelEntryBlock,
            "alkkagi" to games.alkkagiEntryBlock, "mahjong" to games.mahjongEntryBlock,
        )
        for ((game, block) in blocks) assertEquals(GamesBusyGame.bumpSoccer, block, "$game 입구가 축구 판 중에 안 막혔다")
        assertNull(games.bumpSoccerEntryBlock, "축구 판이 자기 입구를 막았다")
        // 서버 로비가 이 판을 진행 판으로 말한다(20초 낡을 수 있다).
        activeMatch = MATCH
        val load = launch {
            duel.refreshDoor(force = true)
            duel.refreshLobby()
        }
        runCurrent()
        load.join()
        assertEquals(MATCH, duel.lobby?.me?.activeMatchId)
        duel.stagePreview(match = live().copy(isFinished = true))
        assertFalse(games.hasLiveBumpSoccerMatch, "끝난 판(결과 카드)을 낡은 로비 id 로 진행 판이라 했다")
        assertNull(games.chessEntryBlock)
        duel.stagePreview(match = live("eeeeeeee-0000-4000-8000-0000000000e1").copy(isFinished = true))
        assertTrue(games.hasLiveBumpSoccerMatch, "쥔 판과 다른 진행 판 id(같은 계정 다른 기기 판)를 놓쳤다")
        duel.stagePreview(match = null)
        assertTrue(games.hasLiveBumpSoccerMatch, "판을 아직 못 읽었으면 서버가 말한 id 를 믿는다")
    }

    /** ④ 대기방에서 선 축구 판 → 축구 스토어가 판 state 를 읽는다 · 축구 초인종은 방 숨을 부른다. */
    @Test
    fun duelRoomHandsSoccerMatchToTheSoccerStore() = runTest {
        val h = rig()
        val rooms = h.app.context.duelRooms!!
        seen.clear()
        rooms.onJoined!!.invoke(DuelRoomGame.bumpSoccer, MATCH)
        runCurrent()
        val state = seen.filter { it.first == "bump_soccer_state" }
        assertTrue(state.any { it.second.contains(MATCH) }, "방에서 선 축구 판을 축구 스토어가 안 받았다: $seen")
        assertTrue(PhoneRealtimeRunner.isDuelRoomGameSignal(RealtimeEffect.BumpSoccerSignal), "축구 초인종이 방 숨을 안 부른다")
    }
}
