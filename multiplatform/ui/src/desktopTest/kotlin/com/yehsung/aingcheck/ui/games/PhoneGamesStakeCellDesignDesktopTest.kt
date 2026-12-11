package com.yehsung.aingcheck.ui.games

// 〔새 디자인 4단계 · §8 판돈 시트〕 공용 판돈 칸(GamesStakeCell) — 1:1 테트리스 · 알까기 · 1:1 길건너 판돈 시트와 마작 방 만들기가 쓴다.
// 판돈 시트는 아래에서 올라오는 창이라 스냅숏이 못 잡는다 — 칸 줄만 그린다. 기준 그림 = ui/snapshots/games/hub/desktop/phone-games-stake-cells-{dark,light}.png:
// 윗줄 1:1(판돈 없이 · 고른 칸 · 보통 · 모자람 — "이기면 +N" 줄) · 아랫줄 마작(가격만 · 높이 56). 기준선은 잔액만 바꿔 모자란 칸(10) 하나가 풀린다.

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.test.BeforeTest
import kotlin.test.Test

@OptIn(ExperimentalTestApi::class)
class PhoneGamesStakeCellDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun scene(dark: Boolean, balance: Int = 8, duelPick: Int = 5, mahjongPick: Int = 3): @Composable () -> Unit = {
        AingTheme(dark = dark) {
            Column(
                Modifier.fillMaxSize().background(AingTheme.colors.background).padding(horizontal = AingDimens.sideMargin, vertical = 16.dp),
                verticalArrangement = Arrangement.spacedBy(20.dp),
            ) {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    for (stake in listOf(0, 3, 5, 10)) {
                        val affordable = stake <= balance
                        GamesStakeCell(stake, isSelected = stake == duelPick, affordable = affordable, onClick = {}, modifier = Modifier.weight(1f),
                            gainLine = if (stake <= 0) "전적만 남아요" else "이기면 +${stake - 1}", shortfall = "루비가 모자라요")
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    for (stake in listOf(3, 5, 10)) {
                        GamesStakeCell(stake, isSelected = stake == mahjongPick, affordable = true, onClick = {}, modifier = Modifier.weight(1f))
                    }
                }
            }
        }
    }

    @Test fun stakeCellsDark() = W4cDesktopSnapshots.check("games/hub", "phone-games-stake-cells-dark", W, H, scene(true), scene(true, balance = 12))
    @Test fun stakeCellsLight() = W4cDesktopSnapshots.check("games/hub", "phone-games-stake-cells-light", W, H, scene(false), scene(false, balance = 12))

    /** 고른 칸은 '선택됨' · 모자란 칸은 누를 수 없고 까닭을 읽는다. */
    @Test
    fun selectedAndShortStatesRead() = runDesktopComposeUiTest(W, H) {
        setContent { scene(false)() }
        waitForIdle()
        onAllNodes(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, GamesStakeText.SELECTED)).assertCountEquals(2)
        onAllNodes(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "루비가 모자라요")).assertCountEquals(1)
        onAllNodesWithContentDescription("판돈 루비 10")[0].assertIsNotEnabled() // 윗줄(1:1 — 잔액 8) · 아랫줄 마작 10 은 막지 않는다
    }

    private companion object {
        const val W = 390
        const val H = 220
    }
}
