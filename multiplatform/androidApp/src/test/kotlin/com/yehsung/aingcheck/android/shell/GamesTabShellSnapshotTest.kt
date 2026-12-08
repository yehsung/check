// 원본: 없음(새 디자인 C13 · GAMES-HUB — 셸 조립 그대로의 게임 탭 한 장).
//
// 게임 탭을 셸이 까는 그대로(게임 고르기 + 아래 페이드 + 떠 있는 탭 막대, 막대 뒤로 지나가는 목록 여백 LocalShellContentBottom) 그려 잰다.
//  ① 막대: 높이 64 · 아래 끝이 화면 아래에서 max(26, 내비 인셋 + 8)(이 시험 인셋 0 → 26) · 좌우 16
//  ② 목록 끝까지 내리면 마지막 줄 아래 끝 = 막대 위 끝 - 24(목록 끝 여백 = 막대 자리 + 24 — C13). 막대가 마지막 줄을 가리지 않는다.
//  ③ 골든(어두움 · 밝음 — 기록 호스트 맥 arm64 에서만 대조, 기록은 AINGCHECK_SNAPSHOT_RECORD=1).
package com.yehsung.aingcheck.android.shell

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.android.nav.LocalShellContentBottom
import com.yehsung.aingcheck.android.routing.AingTab
import com.yehsung.aingcheck.android.screens.games.hub.GamesAndroidRig
import com.yehsung.aingcheck.android.screens.games.hub.GamesHubRoute
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.chess.ChessRecord
import com.yehsung.aingcheck.core.stores.gomoku.GomokuRecord
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubBoardFactsSnapshot
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubGroup
import com.yehsung.aingcheck.ui.games.minigame.hub.PhoneGamesHubTags
import com.yehsung.aingcheck.ui.theme.AingTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import kotlin.math.abs

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w390dp-h700dp-xhdpi")
class GamesTabShellSnapshotTest {
    @get:Rule
    val compose = createComposeRule()

    private val now = SwiftDate(1_789_621_500.0)

    @Test fun darkTop() = scene(dark = true, scrollToEnd = false)

    @Test fun lightTop() = scene(dark = false, scrollToEnd = false)

    /** 짧은 화면(480) — 이 시험 조립(혼자 · 1:1 두 무리)이 막대 자리를 넘어 내려가야 끝 여백을 잴 수 있다. */
    @Test
    @Config(qualifiers = "w390dp-h480dp-xhdpi")
    fun lastRowClearsTheFloatingBar() = scene(dark = true, scrollToEnd = true)

    private fun scene(dark: Boolean, scrollToEnd: Boolean) {
        GamesAndroidRig(AppConfig(duelsEnabled = true)).use { rig ->
            val facts = GamesHubBoardFactsSnapshot(gomokuRecord = GomokuRecord(12, 9, 1), chessRecord = ChessRecord(3, 2, 0))
            compose.setContent {
                AingTheme(dark = dark) {
                    Box(Modifier.fillMaxSize().background(AingTheme.colors.background)) {
                        // 셸(AingShell)과 같은 값: 막대가 보이고 내비 인셋 0 → 목록 끝 여백 = 64 + 26 + 24.
                        CompositionLocalProvider(LocalShellContentBottom provides ShellTabMetrics.contentBottom(0.dp)) {
                            GamesHubRoute(rig.store, facts, { now }, open = {}, onOpenShop = {})
                        }
                        ShellTabBarFade(Modifier.align(Alignment.BottomCenter))
                        AingTabBar(
                            selected = { it == AingTab.GAMES },
                            badge = { if (it == AingTab.MESSAGES) 2 else 0 },
                            meFace = null,
                            onSelect = {},
                            modifier = Modifier.align(Alignment.BottomCenter),
                        )
                    }
                }
            }
            rig.settle()
            compose.waitForIdle()

            val root = compose.onRoot().getBoundsInRoot()
            val bar = compose.onNodeWithTag(ShellTabTags.BAR).getBoundsInRoot()
            println("AINGCHECK-GAMESTAB root=$root bar=$bar")
            assertEquals("막대 높이", 64f, (bar.bottom - bar.top).value, 0.5f)
            assertEquals("막대 아래 끝 = 화면 아래에서 26(인셋 0)", 26f, (root.bottom - bar.bottom).value, 0.5f)
            assertEquals("막대 왼쪽 16", 16f, (bar.left - root.left).value, 0.5f)
            assertEquals("막대 오른쪽 16", 16f, (root.right - bar.right).value, 0.5f)

            if (scrollToEnd) {
                val last = GamesHubGroup.entries.reversed().map { PhoneGamesHubTags.shelf(it) }
                    .first { compose.onAllNodesWithTag(it).fetchSemanticsNodes().isNotEmpty() }
                val before = compose.onNodeWithTag(last).getBoundsInRoot()
                repeat(6) {
                    compose.onRoot().performTouchInput { swipeUp() }
                    rig.settle(100)
                    compose.waitForIdle()
                }
                val shelf = compose.onNodeWithTag(last).getBoundsInRoot()
                println("AINGCHECK-GAMESTAB last=$last before=$before after=$shelf barTop=${bar.top}")
                assertTrue("목록이 내려가지 않았다 — 이 화면 높이에서 내용이 짧다(기준선이 같다)", shelf.bottom < before.bottom)
                assertTrue(
                    "끝까지 내린 마지막 줄 아래 끝(${shelf.bottom})이 막대 위 끝 - 24(${bar.top - 24.dp}) 와 다르다 — 목록 끝 여백(LocalShellContentBottom)이 빠졌다",
                    abs((bar.top - 24.dp - shelf.bottom).value) <= 1f,
                )
                return
            }
            golden("games-tab-shell-${if (dark) "dark" else "light"}")
        }
    }

    private fun golden(name: String) {
        val bitmap = compose.onRoot().captureToImage().asAndroidBitmap()
        val mp = File(requireNotNull(System.getProperty("aingcheck.repoRoot")) { "aingcheck.repoRoot 없음" }, "multiplatform")
        val evidence = File(mp, "androidApp/build/aingcheck-snapshots/shell/$name.png")
        write(bitmap, evidence)
        val golden = File(mp, "androidApp/snapshots/shell/$name.png")
        if (System.getenv("AINGCHECK_SNAPSHOT_RECORD") == "1") {
            write(bitmap, golden)
            fail("$name: 골든을 기록했다(${golden.path}) — 기록 실행은 실패로 끝난다. 기록 변수 없이 다시 돌려 대조한다.")
        }
        val recordingHost = System.getProperty("os.name")?.startsWith("Mac") == true && System.getProperty("os.arch") == "aarch64"
        if (!recordingHost) {
            println("AINGCHECK-GAMESTAB $name 골든 대조 건너뜀(기록 호스트 아님) — 구조 단언만")
            return
        }
        assertTrue("$name: 골든이 없다(${golden.path}) — 이 맥에서 AINGCHECK_SNAPSHOT_RECORD=1 로 기록한다", golden.isFile)
        val expected = BitmapFactory.decodeFile(golden.path, BitmapFactory.Options().apply { inPreferredConfig = Bitmap.Config.ARGB_8888 })
        assertEquals("$name 크기", "${expected.width}x${expected.height}", "${bitmap.width}x${bitmap.height}")
        val want = IntArray(expected.width * expected.height).also { expected.getPixels(it, 0, expected.width, 0, 0, expected.width, expected.height) }
        val got = IntArray(bitmap.width * bitmap.height).also { bitmap.getPixels(it, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height) }
        val off = want.indices.count { i -> channelDelta(want[i], got[i]) > 48 }
        val ratio = off.toDouble() / want.size
        println("AINGCHECK-GAMESTAB $name golden off=$off ratio=$ratio")
        assertTrue("$name 골든과 다르다($off px) — 증거 ${evidence.path}", ratio <= 0.01)
    }

    private fun channelDelta(a: Int, b: Int): Int =
        maxOf(abs((a ushr 24) - (b ushr 24)), abs((a shr 16 and 0xFF) - (b shr 16 and 0xFF)), abs((a shr 8 and 0xFF) - (b shr 8 and 0xFF)), abs((a and 0xFF) - (b and 0xFF)))

    private fun write(bitmap: Bitmap, file: File) {
        file.parentFile.mkdirs()
        file.outputStream().use { require(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)) { "PNG 인코딩 실패" } }
    }
}
