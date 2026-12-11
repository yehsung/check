// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §6-1(아이폰 c8c3a744e · 마작) · 상시 #r_HxsSbcUerv2o(두 모드 구성 하나)
// 〔새 디자인 4단계 · 마작〕 끝난 판 = 판 위 가로 결과 덮개(머리 열 + 순위 줄 넷) · 손패 자리 아래 단추 줄을 두 모드로 그려 기준 그림과 대조한다.
// 마작은 Windows 창이 없어 폰 모양 하나다. 판은 실서버 픽스처 응답(mahjong-rpc/mahjong_state__finished)으로 세우고, 시험 계정 이름만 짧은 이름으로 바꾼다.
// 기준 그림 = ui/snapshots/games/mahjong/desktop/phone-mahjong-{result,won}-{dark,light}.png.
package com.yehsung.aingcheck.ui.games.mahjong

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.mahjong.MahjongActionResponse
import com.yehsung.aingcheck.core.stores.mahjong.MahjongStateApplyOutcome
import com.yehsung.aingcheck.core.stores.mahjong.MahjongStatePayload
import com.yehsung.aingcheck.core.stores.mahjong.MahjongStore
import com.yehsung.aingcheck.core.stores.mahjong.applyState
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import com.yehsung.aingcheck.ui.games.GamesFrameTags
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.test.TestScope
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class)
class PhoneMahjongResultDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }


    /** 끝난 4인 판(판돈 5). 기본 내 자리 2번 = 3위 · [won] 이면 0번(1위)으로 앉힌다. 시험 계정 이름은 짧은 이름으로. */
    private fun payload(won: Boolean): MahjongStatePayload {
        val base = SwiftJson.decode(MahjongActionResponse.Serializer, RepoFiles.readText("Tests/checkTests/Fixtures/mahjong-rpc/mahjong_state__finished.json")).state!!
        val mine = if (won) 0 else requireNotNull(base.mySeat)
        val others = ArrayDeque(listOf("비비", "씨씨", "디디"))
        val seats = base.seats!!.map { seat -> seat.copy(user = seat.user?.copy(displayName = if (seat.seatNo == mine) "나" else others.removeFirst())) }
        return base.copy(seats = seats, mySeat = mine)
    }

    private class Rig(val games: GamesStore, val mahjong: MahjongStore)

    private fun rig(won: Boolean): Rig {
        val h = UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }
        val mahjong = MahjongStore(null, h.storeScope, clock = { SwiftDate(1_800_000_000.0) })
        mahjong.timersEnabled = false
        h.mahjong = mahjong
        assertEquals(MahjongStateApplyOutcome.applied, mahjong.applyState(payload(won)))
        return Rig(GamesStore(h.context), mahjong)
    }

    private fun scene(dark: Boolean, won: Boolean, character: String = "fox"): @Composable () -> Unit {
        val pool = ArrayDeque(List(POOL) { rig(won) })
        return {
            val r = remember { pool.removeFirst() }
            BoardTestTheme(dark) {
                Box(Modifier.fillMaxSize().background(AingTheme.colors.background)) {
                    GamesMahjongTableView(r.games, r.mahjong, "나", character, onRules = {}, onLeaveTable = {})
                }
            }
        }
    }

    /** 기준선: 덮개 초상(내 캐릭터)만 바꾼다 — 한 군데만 다른 장면. */
    private fun shot(label: String, dark: Boolean, won: Boolean) = W4cDesktopSnapshots.check(
        "games/mahjong", "phone-mahjong-$label-${if (dark) "dark" else "light"}", W, H, scene(dark, won), scene(dark, won, character = "robot"),
    )

    @Test fun resultDark() = shot("result", true, won = false)
    @Test fun resultLight() = shot("result", false, won = false)
    @Test fun wonDark() = shot("won", true, won = true)
    @Test fun wonLight() = shot("won", false, won = true)

    /** 덮개(가로) → 접기 → 알약 → 펼치기 · 손패 자리에 [로비로][한 판 더] · 순위 줄 넷. */
    @Test
    fun coverFoldsAndActionsSitInTheHandSpot() = runDesktopComposeUiTest(W, H) {
        val r = rig(won = false)
        setContent { BoardTestTheme { GamesMahjongTableView(r.games, r.mahjong, "나", "fox", onRules = {}, onLeaveTable = {}) } }
        waitForIdle()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(1)
        onAllNodesWithTag(MahjongResultTags.MATCH).assertCountEquals(1)
        onAllNodesWithTag(MahjongResultTags.LOBBY, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(MahjongResultTags.REMATCH, useUnmergedTree = true).assertCountEquals(1)
        onNodeWithTag(GamesFrameTags.RESULT_FOLD).performClick()
        waitForIdle()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(0)
        // 접어도 단추 줄은 손패 자리에 남는다(판을 보며 고른다).
        onAllNodesWithTag(MahjongResultTags.LOBBY, useUnmergedTree = true).assertCountEquals(1)
        onNodeWithTag(GamesFrameTags.RESULT_PILL).performClick()
        waitForIdle()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(1)
    }

    private companion object {
        const val W = 852
        const val H = 393
        const val POOL = 6
    }
}
