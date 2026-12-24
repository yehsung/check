// 〔판 20 · 대표 12-22 "숫자 전부 표시하는게 나아"〕 AI 토큰 전체 숫자가 잘리거나 깨지지 않는가 — 순위 토큰 줄 · 내 화면 AI 카드.
package com.yehsung.aingcheck.ui.screens.rankings

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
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
import com.yehsung.aingcheck.core.wire.models.TokenBoardEntry
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.me.MeAITokenBlock
import com.yehsung.aingcheck.ui.screens.settingscommon.InsetGroup
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.components.kit.AingCard
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class TokenFullNumberLayoutDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }
    private val max = 999_999_999_999L
    private val maxText = "999,999,999,999"
    private val today = "2026-12-22"

    private fun entry(name: String, claude: Long, codex: Long, total: Long, grew: Long, center: String?) = TokenBoardEntry(
        userID = "u", name = name, avatarURL = null, total = total, claudeInput = claude, claudeOutput = 0, claudeCacheRead = 0,
        claudeCacheCreation = 0, codexInput = codex, codexOutput = 0, codexEffectiveFromServer = codex, todayTotal = grew, todayDate = today, center = center,
    )

    /** 가장 긴 값 · 딱지 셋(지역 · 비공개 · 나) · 긴 이름. */
    private val longest = entry("아주긴별명을쓰는사람", max, max, max, max, "seoul")

    @Composable
    private fun Rows(isMe: Boolean) {
        PhoneTokenRow(
            1, longest, isMe, RankingsMyFace("fox", CharacterMood.Working).takeIf { isMe },
            if (isMe) listOf(RankingsChip.PrivateUsage) else emptyList(), today, null,
        )
    }

    private data class Seen(val text: String, val box: Rect, val layout: TextLayoutResult)

    /** 그린 글 전부(읽어 주기가 한 문장으로 덮은 줄 안까지). */
    private fun collect(root: SemanticsNode): List<Seen> {
        val out = ArrayList<Seen>()
        fun walk(n: SemanticsNode) {
            n.config.getOrNull(SemanticsProperties.Text)?.firstOrNull()?.let { t ->
                val got = ArrayList<TextLayoutResult>()
                n.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action?.invoke(got)
                out += Seen(t.text, n.boundsInRoot, got.first())
            }
            n.children.forEach(::walk)
        }
        walk(root)
        return out
    }

    private fun probe(width: Int, scale: Float, dark: Boolean, content: @Composable () -> Unit): Pair<Rect, List<Seen>> {
        lateinit var result: Pair<Rect, List<Seen>>
        runDesktopComposeUiTest(width = width * 2, height = 1600) {
            setContent {
                CompositionLocalProvider(LocalDensity provides Density(2f, scale)) {
                    ScreenScene(dark, art, Modifier) {
                        // 화면 좌우 여백 16 을 뺀 카드 폭 — 순위 탭 · 내 화면과 같다.
                        Column(Modifier.width(width.dp).background(AingTheme.colors.background).padding(horizontal = 16.dp).testTag("box")) { content() }
                    }
                }
            }
            waitForIdle()
            val node = onNodeWithTag("box", useUnmergedTree = true).fetchSemanticsNode()
            val inner = Rect(node.positionInRoot.x + 32f, 0f, node.positionInRoot.x + node.size.width - 32f, node.size.height.toFloat())
            result = inner to collect(node)
        }
        return result
    }

    private fun checkNumbers(label: String, inner: Rect, seen: List<Seen>, expected: Int) {
        val numbers = seen.filter { maxText in it.text }
        assertEquals(expected, numbers.size, "$label: 전체 숫자가 $expected 곳에 있어야 한다 — ${seen.map { it.text }}")
        for (n in numbers) {
// hasVisualOverflow 는 문단 폭(= 받은 최대 폭)을 칸과 견줘 늘 참이라, 글자가 실제로 닿은 끝으로 잰다.
            val reach = (0 until n.layout.lineCount).maxOf { n.layout.getLineRight(it) }
            assertTrue(!n.layout.didOverflowHeight && reach <= n.layout.size.width + 1f && (0 until n.layout.lineCount).none { n.layout.isLineEllipsized(it) },
                "$label: '${n.text}' 이(가) 잘렸다(글자 끝 $reach · 칸 ${n.layout.size})")
            assertEquals(1, n.layout.lineCount, "$label: '${n.text}' 이(가) 한 줄이 아니다")
            assertTrue(n.box.left >= inner.left - 0.5f && n.box.right <= inner.right + 0.5f, "$label: '${n.text}' ${n.box} 이(가) 줄 $inner 밖으로 나갔다")
        }
        for (i in seen.indices) for (j in i + 1 until seen.size) {
            assertTrue(!seen[i].box.overlaps(seen[j].box), "$label: '${seen[i].text}' 와 '${seen[j].text}' 이(가) 겹친다")
        }
    }

    private val widths = listOf(320, 360, 411)
    private val scales = listOf(1f, 1.3f, 2f)

    // 없으면: 긴 숫자가 말줄임('999,999,…')되거나, 줄 밖으로 나가거나, 쉼표에서 두 줄로 깨지거나, 이름 · 딱지와 겹친다.
    @Test
    fun rankingRowShowsEveryDigitOnSmallPhonesAndLargeText() {
        for (w in widths) for (s in scales) for (me in listOf(false, true)) {
            val label = "순위 ${w}dp ×$s ${if (me) "내 줄" else "남의 줄"}"
            val (row, seen) = probe(w, s, true) { Rows(me) }
            // 줄 안 여백 16 은 도우미가 뺀 폭에 다시 들어 있다.
            checkNumbers(label, row, seen, expected = 4)
            assertTrue(seen.none { it.text.contains("억") || it.text.contains("만") }, "$label: 줄인 숫자가 남았다")
            val name = seen.first { it.text == longest.name }
            assertTrue(name.box.width >= 40f, "$label: 이름이 ${name.box.width}px 만 남았다")
        }
    }

    // 없으면: 숫자를 슬쩍 줄여 그리는 길이 보통 조합까지 번진다 — 줄여도 되는 것은 글씨 200% 에 1천억 이상뿐이다(순위는 320dp 만).
    @Test
    fun digitsKeepTheirSizeExceptAtTheVeryLastResort() {
        fun shrunk(content: @Composable () -> Unit) = widths.flatMap { w -> scales.map { s -> w to s } }.filter { (w, s) ->
            probe(w, s, true, content).second.any { maxText in it.text && it.box.width < it.layout.size.width - 1f }
        }
        assertEquals(listOf(320 to 2f), shrunk { Rows(true) }, "순위 줄")
        assertEquals(listOf(320 to 2f, 360 to 2f), shrunk { Column(Modifier.padding(16.dp)) { MeAITokenBlock(max, max) } }, "내 화면")
        // 그 조합에서도 줄어드는 폭은 한 자리 남짓이다(1/10 이하).
        val row = longest
        val total = probe(320, 2f, true) { PhoneTokenRow(1, row, false, null, emptyList(), today, null) }.second.first { it.text == maxText }
        assertTrue(total.box.width >= total.layout.size.width * 0.9f)
    }

    // 없으면: 어두운 · 밝은 모드에서 줄 자리가 달라진다(대표 규칙 — 색만 다르다).
    @Test
    fun bothThemesPlaceTheSameThings() {
        fun shape(dark: Boolean) = probe(360, 1f, dark) { Rows(true) }.second.map { it.text to it.box }
        assertEquals(shape(true), shape(false))
    }

    // 없으면: 숫자들이 들쭉날쭉 서거나(오른쪽 끝이 다르다), 보통 값에서도 총합이 이름 줄에서 떨어진다.
    @Test
    fun ordinaryNumbersLineUpOnTheRightEdge() {
        val usual = entry("라떼", 20_000_000_000, 2_500_000, 20_002_500_000, 180_000_000, "seoul")
        for (w in listOf(360, 411)) {
            val (_, seen) = probe(w, 1f, true) { PhoneTokenRow(1, usual, false, null, emptyList(), today, null) }
            fun box(t: String) = seen.first { it.text == t }.box
            assertTrue(kotlin.math.abs(box("라떼").center.y - box("20,002,500,000").center.y) <= 1f, "${w}dp: 총합은 이름 줄")
            for ((label, number) in listOf("Claude" to "20,000,000,000", "Codex" to "2,500,000", "오늘" to "+180,000,000")) {
                assertTrue(kotlin.math.abs(box(label).center.y - box(number).center.y) <= 1f, "${w}dp: $label 줄")
                assertEquals(box("20,002,500,000").right, box(number).right, "${w}dp: $label 숫자의 오른쪽 끝")
                assertEquals(box("라떼").left, box(label).left, "${w}dp: $label 의 왼쪽 끝")
            }
        }
    }

    // 없으면: 내 화면 AI 카드의 두 숫자가 서로 밀어 잘리거나 겹친다.
    @Test
    fun meCardShowsBothTotals() {
        for (w in widths) for (s in scales) {
            val (row, seen) = probe(w, s, true) { Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) { MeAITokenBlock(max, max) } }
            checkNumbers("내 화면 ${w}dp ×$s", row, seen, expected = 2)
        }
    }

    /** 눈으로 볼 그림(기준 그림): 가장 긴 값 — 360 보통 · 360 큰 글씨 1.3 · 320, 순위 줄 둘 + 내 화면 두 숫자. */
    @Composable
    private fun Gallery(name: String) {
        Column(Modifier.background(AingTheme.colors.background).padding(vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            for ((w, s) in listOf(360 to 1f, 320 to 1f, 360 to 1.3f)) {
                CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, s)) {
                    Column(Modifier.width(w.dp).padding(horizontal = 16.dp)) {
                        InsetGroup {
                            PhoneTokenRow(1, longest.copy(name = name), false, null, emptyList(), today, 96.dp)
                            PhoneTokenRow(2, longest.copy(name = "새벽"), true, RankingsMyFace("fox", CharacterMood.Working), listOf(RankingsChip.PrivateUsage), today, null)
                        }
                        AingCard(Modifier.fillMaxWidth().padding(top = 8.dp)) { MeAITokenBlock(max, max) }
                    }
                }
            }
        }
    }

    @Test fun galleryDark() = gallery(true)
    @Test fun galleryLight() = gallery(false)
    private fun gallery(dark: Boolean) = W4cDesktopSnapshots.check(
        "screens/rankings", "token-longest-${if (dark) "dark" else "light"}", 360, 1100,
        { ScreenScene(dark, art, Modifier) { Gallery(longest.name) } }, { ScreenScene(dark, art, Modifier) { Gallery("한밤라면을먹는사람") } },
    )
}
