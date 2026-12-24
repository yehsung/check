// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §6-1(아이폰 b642d0c23 · 1:1 길건너) · 상시 #r_HxsSbcUerv2o(두 모드 구성 하나)
// 〔새 디자인 4단계 · 1:1 길건너〕 판 위 결과 덮개(판 접근성 요소 바깥) · 아래 막대(안내 + [기권] 44 · 끝나면 [로비로])를 두 모드로 그려 기준 그림과 대조한다.
// 1:1 길건너는 Windows 창이 없어 폰 모양 하나다. 판은 실서버 픽스처 응답(Tests/checkTests/Fixtures/crossy-duel-rpc)으로 세운다.
// 기준 그림 = ui/snapshots/games/crossy/desktop/phone-crossy-duel-{playing,won,lost}-{dark,light}.png.
package com.yehsung.aingcheck.ui.games.crossy

import com.yehsung.aingcheck.ui.games.duel.DuelLeaveTags
import androidx.compose.ui.test.click
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.assertIsDisplayed
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelPhoneText
import kotlin.test.assertEquals
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelStore
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.CrossyDuelActionResponse
import com.yehsung.aingcheck.core.wire.games.CrossyDuelStatePayload
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import com.yehsung.aingcheck.ui.games.GamesFrameTags
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.gomoku.FakeBoardHost
import com.yehsung.aingcheck.ui.games.gomoku.RpcStub
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.test.TestScope
import kotlin.test.BeforeTest
import kotlin.test.Test
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness

@OptIn(ExperimentalTestApi::class)
class PhoneCrossyDuelDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun payload(name: String): CrossyDuelStatePayload =
        requireNotNull(SwiftJson.decode(CrossyDuelActionResponse.serializer(), RepoFiles.readText("$FIX/crossy_duel_state__$name.json")).state)

    /** 픽스처 한 장으로 판을 세운 스토어. 판 루프 · 폴링은 멀리 미루고 단조 시계를 멈춘다(그림이 굳게). [opponent] 는 기준선용 이름 바꿈. */
    private fun store(name: String, opponent: String? = null, scope: TestScope = TestScope(), server: RpcStub = RpcStub(scope)): CrossyDuelStore {
        val raw = payload(name)
        val state = if (opponent == null) raw else raw.copy(opponent = raw.opponent?.copy(displayName = opponent))
        val me = requireNotNull(raw.me?.id)
        val clock = { SwiftDate((raw.serverNowMs ?: 0.0) / 1000) }
        val host = FakeBoardHost(server.service(clock), me, AppConfig(duelsEnabled = true), clock)
        val s = CrossyDuelStore(host, scope, clock)
        s.gameLoopStepSeconds = 3_600.0
        s.pollStepSeconds = 3_600.0
        s.uptime = { 1_000.0 }
        s.applyState(state)
        check(s.match != null) { "픽스처로 판이 서지 않았다: $name" }
        return s
    }

    private fun scene(dark: Boolean, name: String, opponent: String? = null, character: String = "fox"): @Composable () -> Unit {
        // 〔새 디자인 4단계 · §8 대국 머리〕 화면 통째(머리줄 — 이름 + 판돈 부제 · 책 — 까지)를 그린다.
        val pool = ArrayDeque(List(POOL) { store(name, opponent) to GamesStore(UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }.context) })
        return {
            val (s, games) = remember { pool.removeFirst() }
            BoardTestTheme(dark) {
                Box(Modifier.size(W.dp, H.dp).background(AingTheme.colors.background)) {
                    GamesCrossyDuelScreen(games, s, myUserID = null, refreshHz = 60, modifier = Modifier.size(W.dp, H.dp), onBack = {}, reduceMotion = true, myCharacterID = character)
                }
            }
        }
    }

    /** 기준선: 두는 판은 상대 이름 · 끝난 판은 덮개 초상(내 캐릭터)만 바꾼다 — 한 군데만 다른 장면. */
    private fun shot(label: String, dark: Boolean, name: String) = W4cDesktopSnapshots.check(
        "games/crossy", "phone-crossy-duel-$label-${if (dark) "dark" else "light"}", W, H, scene(dark, name),
        if (label == "playing") scene(dark, name, opponent = "다른이름") else scene(dark, name, character = "robot"),
    )

    @Test fun playingDark() = shot("playing", true, "playing")
    @Test fun playingLight() = shot("playing", false, "playing")
    @Test fun wonDark() = shot("won", true, "finished_time_cap_win")
    @Test fun wonLight() = shot("won", false, "finished_time_cap_win")
    @Test fun lostDark() = shot("lost", true, "finished_goal_loss")
    @Test fun lostLight() = shot("lost", false, "finished_goal_loss")

    /** 끝난 판: 판 위 덮개(판 요소 바깥) → 접기 → 알약 → 펼치기 · 아래 막대 [로비로] 하나 · 기권 없음. 판 고리가 돌 수 있어 시계를 손으로 넘긴다. */
    @Test
    fun finishedMatchFoldsAndShowsOnlyLobby() = runDesktopComposeUiTest(W, H) {
        mainClock.autoAdvance = false
        val s = store("finished_time_cap_win")
        setContent { BoardTestTheme { GamesCrossyDuelMatchView(s, refreshHz = 60, reduceMotion = true) } }
        mainClock.advanceTimeByFrame()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(1)
        onAllNodesWithTag(CrossyDuelTags.RESULT).assertCountEquals(1)
        onAllNodesWithTag(CrossyDuelTags.BACK_TO_LOBBY, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(CrossyDuelTags.RESIGN, useUnmergedTree = true).assertCountEquals(0)
        onAllNodesWithTag(GamesFrameTags.BOTTOM_BAR).assertCountEquals(1)
        onNodeWithTag(GamesFrameTags.RESULT_FOLD).performClick()
        mainClock.advanceTimeByFrame()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(0)
        onNodeWithTag(GamesFrameTags.RESULT_PILL).performClick()
        mainClock.advanceTimeByFrame()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(1)
    }

    /** 두는 판: 아래 막대에 [기권] · 결과 덮개 없음. */
    @Test
    fun liveMatchHasResignInTheBottomBar() = runDesktopComposeUiTest(W, H) {
        mainClock.autoAdvance = false
        val s = store("playing")
        setContent { BoardTestTheme { GamesCrossyDuelMatchView(s, refreshHz = 60, reduceMotion = true) } }
        mainClock.advanceTimeByFrame()
        onAllNodesWithTag(CrossyDuelTags.RESIGN, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GamesFrameTags.BOTTOM_BAR).assertCountEquals(1)
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(0)
    }

    /** 〔판 22〕 [기권]을 확인했는데 서버에 못 닿으면 까닭 한 줄이 떴다가 4초 뒤 걷힌다(전에는 창만 닫히고 말이 없었다). */
    @Test
    fun resignThatCannotReachTheServerSaysWhy() = runDesktopComposeUiTest(W, H) {
        mainClock.autoAdvance = false
        val scope = TestScope()
        val server = RpcStub(scope)
        val s = store("playing", scope = scope, server = server)
        setContent { BoardTestTheme { GamesCrossyDuelMatchView(s, refreshHz = 60, reduceMotion = true) } }
        mainClock.advanceTimeByFrame()
        onNodeWithTag(DuelLeaveTags.RESIGN_FAILED, useUnmergedTree = true).assertDoesNotExist()
        onNodeWithTag(CrossyDuelTags.RESIGN, useUnmergedTree = true).performTouchInput { click(center) }
        repeat(40) { mainClock.advanceTimeByFrame() }
        onNodeWithText(CrossyDuelPhoneText.confirmResign, useUnmergedTree = true).performTouchInput { click(center) }
        mainClock.advanceTimeByFrame()
        runOnUiThread { scope.testScheduler.runCurrent() }
        repeat(4) { mainClock.advanceTimeByFrame() }
        assertEquals(1, server.count("crossy_duel_resign"), "기권이 서버로 안 갔다")
        onNodeWithTag(DuelLeaveTags.RESIGN_FAILED, useUnmergedTree = true).assertIsDisplayed()
        mainClock.advanceTimeBy(4_200)
        onNodeWithTag(DuelLeaveTags.RESIGN_FAILED, useUnmergedTree = true).assertDoesNotExist()
    }

    private companion object {
        const val W = 390
        const val H = 844
        const val POOL = 6
        const val FIX = "Tests/checkTests/Fixtures/crossy-duel-rpc"
    }
}
