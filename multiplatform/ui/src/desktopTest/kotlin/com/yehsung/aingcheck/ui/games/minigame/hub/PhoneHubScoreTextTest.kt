// 원본: 아이폰 d38565182 `V1025DesignGamesHubTests.soloScoreText` · `V1024TankScreenWiringTests`(탱크 칸 딱지) — 인계 ios-to-android-hub-score-1211.md.
//
// 게임 고르기 '혼자' 칸 딱지의 점수 글자. 공용 목록 글(GamesHubText.todayShort)은 'N점' 게임만 맞다 —
//  ① 언덕 드라이브는 미터: "2위 · 1,985 m" · 순위 밖 "1,985 m" · 읽는 말 "아잉 언덕 드라이브, 오늘 최고 1,985 m, 2위".
//  ② 탱크는 깬 판 + 묶음 시간: "1위 · 13번째 판 · 1:23.4" · 순위 밖 "13번째 판 · 1:23.4" · 오늘 줄이 없으면 딱지 없음.
//  ③ 'N점' 게임(플래피)은 목록 글 그대로("1위 · 692" / "692점") — 기준선.
//  ④ 칸이 그려질 때 읽는 말이 ①의 글이고, 게임 고르기를 열면 탱크 오늘 순위를 받는다(GamesHubTank.refresh).
// 옛 동작(고치기 전)이면 ①은 "2위 · 1985"/"1985점", ②는 딱지 자체가 없어 빨강이 된다.
package com.yehsung.aingcheck.ui.games.minigame.hub

import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.test.TestScope
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

class PhoneHubScoreTextTest {
    /** 13번째 판 · 묶음 1:23.4(834 × 0.1초) — 설계서 §8.1 `c × 100000 + (99999 − 묶음 0.1초)`. */
    private val s13 = 13 * 100_000 + (99_999 - 834)
    private val facts = GamesHubBoardFactsSnapshot()
    private fun store(): GamesStore = GamesStore(UiGamesHarness(TestScope(), AppConfig()) { null }.context)

    private fun mini(id: String, kind: MiniGameKind, rank: Int?, score: Int): PhoneHubTile =
        PhoneHubTile(assertNotNull(GamesHubCatalog.entry(id)), GamesDestination.MiniGame(kind), GamesHubTileFacts(todayRank = rank, todayScore = score))

    private fun tank(rank: Int?, best: Int?): PhoneHubTile =
        assertNotNull(
            // 〔12-12 내림〕 탱크 칸은 내린 동안 화면에 없다 — 칸 글 규칙은 거르개를 비운 목록으로 계속 잰다(다시 열 때 그대로).
            phoneHubTiles(store(), facts, tank = GamesHubTank(todayRank = { rank }, todayBest = { best }), hidden = emptySet(), hiddenSolo = emptySet())
                .firstOrNull { it.entry.id == "tank" },
        )

    @Test
    fun hillTileSpeaksInMetres() {
        assertEquals("2위 · 1,985 m", mini("hill", MiniGameKind.hill, 2, 1985).badgeShort)
        assertEquals("1,985 m", mini("hill", MiniGameKind.hill, null, 1985).badgeShort)
        assertEquals("아잉 언덕 드라이브, 오늘 최고 1,985 m, 2위", mini("hill", MiniGameKind.hill, 2, 1985).spoken)
        assertEquals("아잉 언덕 드라이브, 오늘 최고 1,985 m", mini("hill", MiniGameKind.hill, null, 1985).spoken)
    }

    @Test
    fun pointGamesKeepTheCatalogText() {
        assertEquals("1위 · 692", mini("flappy", MiniGameKind.flappy, 1, 692).badgeShort)
        assertEquals("692점", mini("flappy", MiniGameKind.flappy, null, 692).badgeShort)
        assertEquals("0점", mini("flappy", MiniGameKind.flappy, null, 0).badgeShort)
        assertEquals("플래피 아잉, 오늘 최고 692점, 3위", mini("flappy", MiniGameKind.flappy, 3, 692).spoken)
        val t = mini("flappy", MiniGameKind.flappy, 3, 692)
        assertEquals(GamesHubText.tileSpoken(t.entry, t.state.badge), t.spoken, "'N점' 게임 읽는 말이 목록 글과 다르다")
    }

    @Test
    fun tankTileShowsStageAndTime() {
        assertEquals("1위 · 13번째 판 · 1:23.4", tank(1, s13).badgeShort)
        assertEquals("13번째 판 · 1:23.4", tank(null, s13).badgeShort)
        assertEquals("아잉 탱크, 오늘 최고 13번째 판 · 1:23.4, 1위", tank(1, s13).spoken)
        // 오늘 순위표에 내 줄이 없으면 딱지 없음 · 읽는 말은 이름만.
        assertNull(tank(null, null).badgeShort)
        assertEquals("아잉 탱크", tank(null, null).spoken)
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun renderedTileSpeaksTheUnitText() = runDesktopComposeUiTest {
        val hill = mini("hill", MiniGameKind.hill, 2, 1985)
        setContent { AingTheme(dark = true) { GamesHubTile(hill, 120.dp, large = false, onOpen = {}, onRefused = {}) } }
        onNodeWithTag(PhoneGamesHubTags.tile("hill")).assertContentDescriptionEquals("아잉 언덕 드라이브, 오늘 최고 1,985 m, 2위")
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun openingTheHubFetchesTankToday() = runDesktopComposeUiTest {
        var calls = 0
        val store = store()
        setContent {
            AingTheme(dark = true) {
                PhoneGamesHub(store, facts, { SwiftDate(1_789_621_500.0) }, {}, {}, {}, Modifier.size(390.dp, 900.dp), tank = GamesHubTank(refresh = { calls += 1 }))
            }
        }
        waitForIdle()
        // 〔12-12 내림〕 탱크를 내린 동안은 받지 않는다(PhoneHubSoccerTankTilesTest.hubSkipsTheTankBoardWhileTankIsDown) — 다시 열면 1.
        val expected = if (com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown.hidesSolo("tank")) 0 else 1
        assertEquals(expected, calls, "게임 고르기를 열 때 탱크 오늘 순위 받기 횟수")
    }
}
