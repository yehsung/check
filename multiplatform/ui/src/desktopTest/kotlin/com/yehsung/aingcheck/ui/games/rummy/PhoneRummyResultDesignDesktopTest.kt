// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §6-1(아이폰 27052a56f · 큐브) · 상시 #r_HxsSbcUerv2o(두 모드 구성 하나)
// 〔새 디자인 4단계 · 큐브〕 등수 화면 맨 위 덮개 모양 카드(접기 없음 · [최종 판] 카드 안) · 등수 줄(내 줄 mineHighlight + accentLine · 1등 accent + 왕관) ·
// 아래 고정 단추 줄 [나가기][한 판 더]를 두 모드로 그려 기준 그림과 대조한다. 큐브는 Windows 창이 없어 폰 모양 하나다.
// 기준 그림 = ui/snapshots/games/rummy/desktop/phone-rummy-result-{dark,light}.png.
package com.yehsung.aingcheck.ui.games.rummy

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.rules.rummy.RummySeatFace
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.rummy.RummyStore
import com.yehsung.aingcheck.core.stores.rummy.applyState
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.RummyMatchState
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.ui.games.GamesFrameTags
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.test.TestScope
import kotlin.test.BeforeTest
import kotlin.test.Test

private const val P_MATCH = "7e7e0000-0000-4000-8000-000000000073"
private const val P_USER = "7e7e0000-0000-4000-8000-0000000000a1"
private const val P_PEER = "7e7e0000-0000-4000-8000-0000000000b2"
private const val P_THIRD = "7e7e0000-0000-4000-8000-0000000000c3"

/** 3인 판돈 5 — 순수익 +5 · 0 · −5. 내 자리는 2등(이긴 사람 아님 · 기권 아님 = 비김 톤). [winner] 면 내가 1등. */
private fun finishedMatch(winner: Boolean): RummyMatchState = SwiftJson.decode(
    RummyMatchState.serializer(),
    """{"id":"$P_MATCH","status":"finished","host_id":"$P_PEER","stake":5,"is_public":true,"seq":9,"end_reason":"rack_empty","my_seat_no":0,"table":[["B7","C7","D7"]],"table_layout":[[80,40]],"seats":[""" +
        """{"seat_no":0,"user_id":"$P_USER","display_name":"나","state":"done","final_rank":${if (winner) 1 else 2},"final_score":${if (winner) 42 else -12},"payout":${if (winner) 10 else 5},"is_winner":$winner,"final_rack":["A1","J"]},""" +
        """{"seat_no":1,"user_id":"$P_PEER","display_name":"비","state":"done","final_rank":${if (winner) 2 else 1},"final_score":${if (winner) -12 else 42},"payout":${if (winner) 5 else 10},"is_winner":${!winner},"final_rack":[]},""" +
        """{"seat_no":2,"user_id":"$P_THIRD","display_name":"씨","state":"forfeit","final_rank":3,"final_score":-30,"payout":0,"final_rack":["D9"]}]}""",
)

@OptIn(ExperimentalTestApi::class)
class PhoneRummyResultDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val now: () -> SwiftDate = { SwiftDate(1_800_000_000.0) }

    private fun store(winner: Boolean): RummyStore {
        val h = UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }
        val rummy = RummyStore(h.storeScope).also {
            it.clock = now
            it.pollStepSeconds = Double.POSITIVE_INFINITY
            it.heartbeatEnabled = false
            it.deadlineWakeEnabled = false
        }
        h.rummy = rummy
        rummy.applyState(finishedMatch(winner))
        return rummy
    }

    private fun scene(dark: Boolean, winner: Boolean, character: String = "fox"): @Composable () -> Unit {
        val pool = ArrayDeque(List(POOL) { store(winner) })
        return {
            val r = remember { pool.removeFirst() }
            BoardTestTheme(dark) {
                // 화면 바탕은 큐브 화면(부모)이 칠한다 — 여기서도 같은 바탕을 깐다.
                GamesRummyResultView(
                    r, P_USER, RummySeatFace("나", null, character), reduceMotion = true, onRules = {}, onBack = {}, now = now,
                    modifier = Modifier.fillMaxSize().background(AingTheme.colors.background),
                )
            }
        }
    }

    /** 기준선: 덮개 초상(내 캐릭터)만 바꾼다 — 한 군데만 다른 장면. */
    private fun shot(label: String, dark: Boolean, winner: Boolean) = W4cDesktopSnapshots.check(
        "games/rummy", "phone-rummy-$label-${if (dark) "dark" else "light"}", W, H, scene(dark, winner), scene(dark, winner, character = "robot"),
    )

    @Test fun resultDark() = shot("result", true, winner = false)
    @Test fun resultLight() = shot("result", false, winner = false)
    @Test fun wonDark() = shot("won", true, winner = true)
    @Test fun wonLight() = shot("won", false, winner = true)

    /** 머리 카드 = 접기 없는 덮개 모양 카드 하나 · 아래 고정 막대 하나(그 안 [나가기][한 판 더]). */
    @Test
    fun headlineIsTheSharedCardWithoutFoldAndActionsSitInTheBottomBar() = runDesktopComposeUiTest(W, H) {
        val r = store(winner = false)
        setContent { BoardTestTheme { GamesRummyResultView(r, P_USER, RummySeatFace("나", null, "fox"), reduceMotion = true, onRules = {}, onBack = {}, now = now, modifier = Modifier.fillMaxSize()) } }
        waitForIdle()
        // 머리 카드 = 공용 카드(루비 증감 칸이 공용 부품) · 접기 단추 없음.
        onAllNodesWithTag(GamesRummyResultTags.HEADLINE).assertCountEquals(1)
        onAllNodesWithTag(GamesFrameTags.RESULT_RUBY, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GamesFrameTags.RESULT_FOLD).assertCountEquals(0)
        onAllNodesWithTag(GamesFrameTags.BOTTOM_BAR).assertCountEquals(1)
        onAllNodesWithTag(GamesRummyResultTags.PLAY_AGAIN, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GamesRummyResultTags.TO_LOBBY, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GamesRummyResultTags.BOARD_TOGGLE, useUnmergedTree = true).assertCountEquals(1)
    }

    private companion object {
        const val W = 393
        const val H = 852
        const val POOL = 6
    }
}
