// 원본: 없음 — 12-12 새 게임 셋 내림(대표 #d_gyqkKyZxfxXW "새 게임 셋을 모두 숨기고 내기" — 두 폰에는 세 게임이 보이지 않는다 · 고친 뒤 다음 판에서 함께 연다).
// 안드로이드 조립(AndroidAppConfig — hillDuelEnabled · bumpSoccerDuelEnabled 가 GamesTakedown 을 따른다)과 같은 깃발로 폰 앱 한 벌을 세우고 잰다:
//  ① 1:1 언덕 · 박치기 축구 1:1 스토어가 없다 → 실시간 'hill_duel' · 'bump_soccer' 받는 자리가 비어 있고 초인종이 와도 아무 조회가 나가지 않는다.
//  ② 폰 허브가 여는 미니게임 목록에서 언덕 드라이브가 빠진다(PhoneAppModel 조립) → 게임 탭을 열어도 언덕 순위표 · 문 · 로비를 묻지 않는다.
//  ③ `games/hill` 링크는 화면을 쌓지 않고 게임 탭 첫 화면으로 접힌다.
// 기준선: 같은 하네스에서 깃발을 켜면(내리기 전 조립) 두 스토어가 서고 허브 목록에 언덕이 있다 — 위 단언이 늘 참인 게 아니다.
// 〔판 18 · #d_I46mw2DgbD4Q〕 언덕 묘기 코스를 다시 열었다 — 언덕은 코드 내림에서 빠지고 서버 스위치(hill_stunt · hill_duel)와 1:1 문이 막는다.
//   그래서 이 묶음은 '박치기 축구만 코드로 내린 채 · 언덕은 다시 선다'를 잰다(아이폰 V1025NewThreeTakedownTests 는 언덕을 내린 동안만 돌아 저절로 쉰다).
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.net.realtime.RealtimeLinkConstants
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys
import com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesRouteRequest
import com.yehsung.aingcheck.core.stores.minigame.MiniGameExposure
import com.yehsung.aingcheck.feature.phone.FakeTransport
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.feature.phone.routing.PhoneNavRequest
import com.yehsung.aingcheck.feature.phone.routing.PhoneRouteTarget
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
class PhoneNewThreeTakedownWiringTest {
    /** 안드로이드 조립과 같은 깃발(AndroidAppConfig.fromBuildConfig — 그 함수는 androidApp 에 있어 같은 식을 여기 적는다 · YutTugTakedownConfigTest 가 그쪽 값을 잰다). */
    private val androidLike = AppConfig(
        duelsEnabled = true,
        yutEnabled = !GamesTakedown.hides(GameBlockKeys.yut),
        tugEnabled = !GamesTakedown.hides(GameBlockKeys.tug),
        hillDuelEnabled = !GamesTakedown.hides(GameBlockKeys.hill),
        bumpSoccerDuelEnabled = !GamesTakedown.hides(GameBlockKeys.bumpSoccer),
    )

    private fun route(r: RecordedRequest): Reply? = when (r.rpcName) {
        "hill_duel_android_min_build", "bump_soccer_android_min_build" -> Reply.Json("1")
        "minigame_board", "minigame_yesterday_winner" -> Reply.Json("[]")
        "message_unread_summary" -> Reply.Json("""{"status":"ok","total":0,"peers":[]}""")
        "message_history_with_pokes", "message_history_with_reads", "message_history" -> Reply.missingFunction
        "app_user_directory", "message_blocks", "my_blocked_users", "blocked_users" -> Reply.Json("[]")
        "gomoku_lobby", "gomoku_inbox", "tetris_lobby", "chess_lobby", "rummy_lobby", "reversi_lobby", "crossy_duel_lobby", "alkkagi_lobby", "mahjong_lobby" ->
            Reply.missingFunction
        "work_phone_touch" -> Reply.Json("""{"status":"not_working"}""")
        else -> null
    }

    private fun TestScope.rig(config: AppConfig, transport: FakeTransport? = null): PhoneHarness {
        val h = PhoneHarness(this, transport = transport, appConfig = config) { route(it) }
        h.signIn()
        h.app.rummy.heartbeatEnabled = false
        return h
    }

    /** 게임 판정 요청에 실린 게임 이름(minigame_board 의 p_game 등). */
    private fun PhoneHarness.boardGames(): List<String> =
        appRequests.filter { it.rpcName == "minigame_board" }.mapNotNull { Regex("\"p_game\":\"([a-z_]+)\"").find(it.bodyText)?.groupValues?.get(1) }

    @Test
    fun theThreeAreDownInTheSwitch() {
        assertTrue(GamesTakedown.hides(GameBlockKeys.bumpSoccer), "박치기 축구가 내린 목록에 없다")
        // 〔판 18〕 언덕은 코드 내림에서 빠졌다 — 막는 것은 서버 스위치 hill_stunt · hill_duel 과 1:1 문.
        assertFalse(GamesTakedown.hides(GameBlockKeys.hill), "언덕이 아직 코드로 내려 있다")
        // 〔12-18 · #d_n2D4WxXkAbNo〕 탱크는 혼자 판만 내린 채다(1:1 은 서버 게임 스위치 `tank_duel` 이 막는다 — 아이폰 hiddenSolo 와 같은 꼴).
        assertTrue(GamesTakedown.hidesSolo("tank"), "혼자 탱크가 내린 목록에 없다")
        assertFalse(GamesTakedown.hides("tank"), "탱크 1:1 까지 통째로 내렸다")
        assertTrue(androidLike.hillDuelEnabled, "언덕 1:1 스토어가 다시 서야 한다(문은 서버가 막는다)")
        assertFalse(androidLike.bumpSoccerDuelEnabled)
    }

    /** ① · ② 조립 값 + 게임 탭을 열고 초인종이 와도 셋의 요청이 하나도 나가지 않는다. */
    @Test
    fun androidAssemblyBuildsNoneOfTheThreeAndAsksNothing() = runTest {
        val transport = FakeTransport()
        val h = rig(androidLike, transport)
        val app = h.app
        // 〔판 18〕 언덕 1:1 스토어 · 초인종 자리는 다시 선다(문 · 스위치는 서버) — 박치기 축구만 비어 있다.
        assertNotNull(app.hillDuel)
        assertNull(app.bumpSoccer)
        assertNotNull(app.realtime.hillDuel, "'hill_duel' 초인종 받는 자리가 없다")
        assertNull(app.realtime.bumpSoccer, "'bump_soccer' 초인종 받는 자리가 이어졌다")
        assertNotNull(app.games.hillDuel)
        assertNull(app.games.bumpSoccer)
        assertFalse(app.games.bumpSoccerEntryVisible)
        assertEquals(MiniGameExposure.phoneVisible, app.games.miniGames.visibleKinds, "폰 허브 목록 = 증거 깃발 − 내린 게임")
        assertTrue(MiniGameKind.hill in app.games.miniGames.visibleKinds, "폰 허브 목록에 언덕 드라이브가 다시 서야 한다")

        app.games.appDidBecomeActive()
        app.games.hubDidAppear()
        app.realtime.appDidBecomeActive()
        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        advanceTimeBy(3_000)
        runCurrent()
        transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.hillDuelBroadcastEvent))
        transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.bumpSoccerBroadcastEvent))
        advanceTimeBy(3_000)
        runCurrent()
        val names = h.rpcNames()
        assertTrue(names.none { it.startsWith("bump_soccer") }, "내린 게임 요청이 나갔다: $names")
        val boards = h.boardGames()
        assertTrue(boards.isNotEmpty(), "시험 조립: 게임 탭이 다른 게임 순위표는 받아야 한다(기준선)")
        assertFalse("tank" in boards, "게임 탭이 내린 게임(혼자 탱크) 순위표를 받았다: $boards")
    }

    /** ③ 〔판 18〕 `games/hill` 링크는 다시 언덕 판으로 간다(판 화면 문이 서버 스위치 hill_stunt 를 본다) · 다른 미니게임 링크도 그대로. */
    @Test
    fun hillLinkFoldsToTheGamesTab() = runTest {
        val h = rig(androidLike)
        val app = h.app
        app.router.drainRequests()
        app.openRoute(PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(MiniGameKind.hill)))
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(MiniGameKind.hill)))), app.router.drainRequests())
        app.openRoute(PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(MiniGameKind.crossy)))
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(MiniGameKind.crossy)))), app.router.drainRequests())
    }

    /** 기준선: 깃발을 켠 조립(내리기 전)은 두 스토어 · 초인종 자리가 선다 — 위 단언이 조립과 상관없이 늘 참인 게 아니다. */
    @Test
    fun baselineFlagsOnBuildTheDuels() = runTest {
        val h = rig(AppConfig(duelsEnabled = true))
        assertNotNull(h.app.hillDuel)
        assertNotNull(h.app.bumpSoccer)
        assertNotNull(h.app.realtime.hillDuel)
        assertNotNull(h.app.realtime.bumpSoccer)
        // 허브 목록은 깃발과 다른 축(조립이 GamesTakedown 을 바로 본다) — 내린 동안은 깃발을 켜도 언덕이 없다.
        assertEquals(!GamesTakedown.hides(GameBlockKeys.hill), MiniGameKind.hill in h.app.games.miniGames.visibleKinds)
        assertTrue(MiniGameKind.hill in MiniGameExposure.visible, "증거 깃발(골든 초록)은 그대로 — 다시 열면 바로 돌아온다")
    }
}
