// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §6-1(아이폰 b77486bd3 · 알까기) · 상시 #r_HxsSbcUerv2o(두 모드 구성 하나)
// 〔새 디자인 4단계 · 알까기〕 선수 띠(얼굴 32 · 차례 accentLine) · 시계 글자 · 판 위 결과 덮개 · 아래 막대(안내 한 줄 + [기권] 44 · 끝나면 [로비로])를
// 두 모드로 그려 기준 그림과 대조한다. 알까기는 Windows 창이 없어 폰 모양 하나다. 판은 실서버 픽스처 응답으로 세운다(스텁 서비스).
// 기준 그림 = ui/snapshots/games/alkkagi/desktop/phone-alkkagi-{aiming,won,lost}-{dark,light}.png.
package com.yehsung.aingcheck.ui.games.alkkagi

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
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiOnlineStore
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiServing
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.AlkkagiResponse
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import com.yehsung.aingcheck.ui.games.GamesFrameTags
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlin.test.BeforeTest
import kotlin.test.Test
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.core.session.app.AppConfig

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class PhoneAlkkagiDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun fixture(name: String): AlkkagiResponse = SwiftJson.decode(AlkkagiResponse.serializer(), RepoFiles.readText("$FIX/$name.json"))

    /** 픽스처 한 장으로 판을 세운 스토어(폴링은 멀리 미룬다 — 그림 사이에 응답이 다시 오지 않게). */
    private fun store(name: String): AlkkagiOnlineStore {
        val scope = TestScope()
        val state = fixture(name)
        val lobby = fixture("alkkagi_lobby__ok")
        val stub = AlkkagiServing { call ->
            when (call.rpcName) {
                "alkkagi_state" -> state
                "alkkagi_lobby" -> lobby
                else -> throw kotlinx.coroutines.CancellationException("각본 없음 ${call.rpcName}")
            }
        }
        val s = AlkkagiOnlineStore(scope, stub, clock = { SwiftDate(state.serverNowMs / 1000) })
        s.outsidePollStepSeconds = 3_600.0
        s.openWindow(requireNotNull(state.state).id)
        scope.runCurrent()
        scope.advanceTimeBy(100)
        scope.runCurrent()
        check(s.state != null) { "픽스처로 판이 서지 않았다: $name" }
        return s
    }

    private fun scene(dark: Boolean, name: String, myName: String = "나"): @Composable () -> Unit {
        // 〔새 디자인 4단계 · §8 대국 머리〕 화면 통째(머리줄 — 책 · ⋯ — 까지)를 그린다.
        val pool = ArrayDeque(List(POOL) { store(name) to GamesStore(UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }.context) })
        return {
            val (s, games) = remember { pool.removeFirst() }
            BoardTestTheme(dark) {
                Box(Modifier.size(W.dp, H.dp).background(AingTheme.colors.background)) {
                    GamesAlkkagiScreen(games, s, myUserID = null, myName = myName, refreshHz = 60, modifier = Modifier.size(W.dp, H.dp), onBack = {}, reduceMotion = true, myCharacterID = "fox")
                }
            }
        }
    }

    private fun shot(label: String, dark: Boolean, name: String) = W4cDesktopSnapshots.check(
        "games/alkkagi", "phone-alkkagi-$label-${if (dark) "dark" else "light"}", W, H, scene(dark, name), scene(dark, name, myName = "나둘"),
    )

    @Test fun aimingDark() = shot("aiming", true, "alkkagi_state__aiming")
    @Test fun aimingLight() = shot("aiming", false, "alkkagi_state__aiming")
    @Test fun wonDark() = shot("won", true, "alkkagi_state__finished_resign_win")
    @Test fun wonLight() = shot("won", false, "alkkagi_state__finished_resign_win")
    @Test fun lostDark() = shot("lost", true, "alkkagi_state__finished_resign_loss")
    @Test fun lostLight() = shot("lost", false, "alkkagi_state__finished_resign_loss")

    /** 끝난 판: 판 위 덮개 → 접기 → 알약 → 펼치기 · 아래 막대 [로비로](판 22 부터 [다시 신청]이 옆에) · 기권 단추 없음.
     *  판 그림은 프레임 고리가 늘 돈다 — 시계를 손으로 넘긴다(자동이면 waitForIdle 이 끝나지 않는다). */
    @Test
    fun finishedMatchFoldsAndShowsOnlyLobby() = runDesktopComposeUiTest(W, H) {
        mainClock.autoAdvance = false
        val s = store("alkkagi_state__finished_resign_win")
        setContent { BoardTestTheme { GamesAlkkagiMatchView(s, requireNotNull(s.state), "나", refreshHz = 60, reduceMotion = true) } }
        mainClock.advanceTimeByFrame()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(1)
        onAllNodesWithTag(AlkkagiTags.BACK_TO_LOBBY, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(AlkkagiTags.RESIGN, useUnmergedTree = true).assertCountEquals(0)
        onAllNodesWithTag(GamesFrameTags.BOTTOM_BAR).assertCountEquals(1)
        onNodeWithTag(GamesFrameTags.RESULT_FOLD).performClick()
        mainClock.advanceTimeByFrame()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(0)
        onNodeWithTag(GamesFrameTags.RESULT_PILL).performClick()
        mainClock.advanceTimeByFrame()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(1)
    }

    /** 두는 판: 선수 띠 둘 · 아래 막대에 [기권] · 결과 덮개 없음. */
    @Test
    fun liveMatchHasBandsAndResignInTheBottomBar() = runDesktopComposeUiTest(W, H) {
        mainClock.autoAdvance = false
        val s = store("alkkagi_state__aiming")
        setContent { BoardTestTheme { GamesAlkkagiMatchView(s, requireNotNull(s.state), "나", refreshHz = 60, reduceMotion = true) } }
        mainClock.advanceTimeByFrame()
        onAllNodesWithTag(GamesFrameTags.PLAYER_BAND, useUnmergedTree = true).assertCountEquals(2)
        onAllNodesWithTag(AlkkagiTags.RESIGN, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(0)
    }

    private companion object {
        const val W = 390
        const val H = 900
        const val POOL = 6
        const val FIX = "Tests/checkTests/Fixtures/alkkagi-rpc"
    }
}
