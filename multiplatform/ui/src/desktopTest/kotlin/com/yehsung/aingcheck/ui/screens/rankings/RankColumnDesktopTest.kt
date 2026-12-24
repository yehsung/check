// 〔판 20〕 10위부터 순위가 모두 '1' 로 보이던 고장(그룹 화면 · 근무 · AI 토큰) — 숫자 칸이 폭 16 에 묶여 두 자리면 줄이 바뀌며 뒤 글자가 사라졌다.
// 같은 목록에 9 · 10 · 99 · 100위를 놓고 글자 1.0 · 1.3 · 2.0배에서 ① 숫자가 다 보이는지 ② 이름의 왼쪽 자리가 모두 같은지 잰다.
package com.yehsung.aingcheck.ui.screens.rankings

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.TeamLeaderboardEntry
import com.yehsung.aingcheck.core.wire.models.TokenBoardEntry
import com.yehsung.aingcheck.ui.components.kit.RankList
import com.yehsung.aingcheck.ui.components.kit.RankRow
import com.yehsung.aingcheck.ui.components.kit.RankRowDefaults
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class RankColumnDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }
    private val ranks = listOf(9, 10, 99, 100)

    private data class Seen(val text: String, val box: Rect, val layout: TextLayoutResult)

    private fun seen(scale: Float, content: @Composable () -> Unit): List<Seen> {
        val out = ArrayList<Seen>()
        runDesktopComposeUiTest(width = 360 * 2, height = 3000) {
            setContent {
                CompositionLocalProvider(LocalDensity provides Density(2f, scale)) {
                    ScreenScene(true, art, Modifier) { Column(Modifier.width(328.dp).testTag("box")) { content() } }
                }
            }
            waitForIdle()
            fun walk(n: SemanticsNode) {
                n.config.getOrNull(SemanticsProperties.Text)?.firstOrNull()?.let { t ->
                    val got = ArrayList<TextLayoutResult>()
                    n.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action?.invoke(got)
                    out += Seen(t.text, n.boundsInRoot, got.first())
                }
                n.children.forEach(::walk)
            }
            walk(onNodeWithTag("box", useUnmergedTree = true).fetchSemanticsNode())
        }
        return out
    }

    private fun check(list: String, content: @Composable () -> Unit) {
        for (scale in listOf(1f, 1.3f, 2f)) {
            val all = seen(scale, content)
            for (rank in ranks) {
                val n = all.single { it.text == "$rank" }
                // 한 줄 제한(maxLines 1)이라 줄 수는 늘 1 이다 — 첫 줄이 글 끝까지 담았는지로 잰다.
                assertEquals("$rank".length, n.layout.getLineEnd(0), "$list ×$scale: ${rank}위가 '${"$rank".take(n.layout.getLineEnd(0))}' 로 보인다")
                assertTrue(n.layout.getLineRight(0) - n.layout.getLineLeft(0) <= n.box.width + 1f, "$list ×$scale: ${rank}위 숫자가 칸 ${n.box.width} 을 넘는다")
            }
            val names = ranks.map { r -> all.single { it.text == "이름$r" }.box.left }
            assertEquals(1, names.toSet().size, "$list ×$scale: 이름 시작 자리가 줄마다 다르다 $names")
        }
    }

    @Test
    fun groupRankingShowsEveryDigitAndKeepsFacesAligned() = check("그룹 화면") {
        RankList(ranks.max()) {
            for (r in ranks) RankRow(r, "이름$r", "", face = { Box(Modifier.size(RankRowDefaults.faceSize)) })
        }
    }

    @Test
    fun tokenBoardShowsEveryDigitAndKeepsFacesAligned() = check("AI 토큰") {
        RankList(ranks.max()) {
            for (r in ranks) PhoneTokenRow(
                r,
                TokenBoardEntry(
                    userID = "u$r", name = "이름$r", avatarURL = null, total = 1_234, claudeInput = 1_234, claudeOutput = 0, claudeCacheRead = 0,
                    claudeCacheCreation = 0, codexInput = 0, codexOutput = 0, codexEffectiveFromServer = 0, todayTotal = 0, todayDate = "", center = null,
                ),
                false, null, emptyList(), null, null,
            )
        }
    }

    @Test
    fun leagueShowsEveryDigitAndKeepsFacesAligned() = check("근무") {
        RankList(ranks.max()) { for (r in ranks) LeagueRow(r) }
    }

    @Composable
    private fun LeagueRow(rank: Int) = PhoneLeagueRow(
        rank = rank, entry = league(rank), isMyTeam = false, privateOurs = false, showsDivider = false, now = SwiftDate(0.0),
        groupWording = true, groupPhoto = false, onReport = null,
    )

    private fun league(rank: Int) = TeamLeaderboardEntry(id = "g$rank", name = "이름$rank", weeklyGoalHours = 40, totalSeconds = 3_600, workingCount = 0, memberCount = 1, rank = rank.toLong())

    /** 감싸는 걸 잊은 목록에서도 '10' 이 '1' 로 보이지는 않는다. */
    @Test
    fun aRowOutsideAListStillShowsBothDigits() {
        val n = seen(1f) { RankRow(10, "이름", "", face = {}) }.single { it.text == "10" }
        assertEquals(2, n.layout.getLineEnd(0))
        assertTrue(n.box.width >= n.layout.getLineRight(0))
    }

    /** 폭은 아이폰과 같다(16 · 25 · 34). */
    @Test
    fun widthsMatchIPhone() = assertEquals(listOf(16.dp, 25.dp, 34.dp), (1..3).map { RankRowDefaults.rankWidth(it) })
}
