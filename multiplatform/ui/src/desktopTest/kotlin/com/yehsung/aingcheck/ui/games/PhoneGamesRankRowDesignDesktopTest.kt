package com.yehsung.aingcheck.ui.games

// 〔새 디자인 4단계 · §8 게임 안 순위〕 공용 순위 줄(GamesSimpleRankRow) — 알까기 · 1:1 길건너 · 마작이 쓴다.
// 기준 그림 = ui/snapshots/games/hub/desktop/phone-games-rank-rows-{dark,light}.png: 1 · 2위(메달 배지) · 내 행(칠 + '나') · 순위 모르는 줄("—" · 마작).
// 마작 순위는 로그인 세션이 있어야 받으므로 로비 그림 대신 이 그림이 마작 꼴(평균 등수 · "—")을 보인다. 기준선은 내 행 이름 하나.

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.components.kit.InsetGroup
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class)
class PhoneGamesRankRowDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun scene(dark: Boolean, meName: String = "구름빵"): @Composable () -> Unit = {
        AingTheme(dark = dark) {
            Column(Modifier.fillMaxSize().background(AingTheme.colors.background).padding(horizontal = AingDimens.sideMargin, vertical = 16.dp)) {
                InsetGroup {
                    GamesSimpleRankRow(1, "솜사탕", "a1", null, "fox", value = "+6", isMe = false, isLast = false, center = "서울")
                    GamesSimpleRankRow(2, meName, "a2", null, null, value = "+3", isMe = true, isLast = false)
                    GamesSimpleRankRow(7, "달토끼", "a3", null, "shiba", value = "평균 2.14등", isMe = false, isLast = false)
                    GamesSimpleRankRow(null, "호두과자", "a4", null, null, value = "—", isMe = false, isLast = true)
                }
            }
        }
    }

    @Test fun rankRowsDark() = W4cDesktopSnapshots.check("games/hub", "phone-games-rank-rows-dark", W, H, scene(true), scene(true, meName = "구름빵빵"))
    @Test fun rankRowsLight() = W4cDesktopSnapshots.check("games/hub", "phone-games-rank-rows-light", W, H, scene(false), scene(false, meName = "구름빵빵"))

    /** 한 줄 = 한 문장(순위 · 이름 · 나 · 값). 순위를 모르면 순위 칸을 뺀다. */
    @Test
    fun rowsReadAsOneSentence() = runDesktopComposeUiTest(W, H) {
        setContent { scene(false)() }
        waitForIdle()
        onAllNodesWithTag(GamesLobbyTags.RANK_ROW).assertCountEquals(4)
        onAllNodesWithContentDescription("2위, 구름빵, 나, +3").assertCountEquals(1)
        onAllNodesWithContentDescription("호두과자, —").assertCountEquals(1)
        assertEquals("3위, 가, 나, +1, 1승", GamesSimpleRankText.accessibility(3, "가", true, "+1", "1승"))
    }

    private companion object {
        const val W = 390
        const val H = 300
    }
}
