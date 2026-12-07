// 원본: Tests/checkTests/V03xxMahjongPanelRenderTests.swift 의 뜻(판이 실제로 그려진다 — 패 · 펠트 · 손 칸) — Android 판 8.
// 그림은 빌드 폴더(ui/build/aingcheck-snapshots/desktop/mahjong-*.png)에만 쓴다 — 골든 비교가 아니라 사람이 볼 렌더와 '빈 화면이 아니다' 단언.
package com.yehsung.aingcheck.ui.games.mahjong

import com.yehsung.aingcheck.core.rules.mahjong.MahjongFormat
import com.yehsung.aingcheck.core.session.app.AppConfig
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.mahjong.GamesMahjongText
import com.yehsung.aingcheck.core.stores.mahjong.MahjongActionResponse
import com.yehsung.aingcheck.core.stores.mahjong.MahjongStateApplyOutcome
import com.yehsung.aingcheck.core.stores.mahjong.MahjongStatePayload
import com.yehsung.aingcheck.core.stores.mahjong.applyState
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import com.yehsung.aingcheck.ui.components.PortraitSubject
import com.yehsung.aingcheck.core.stores.mahjong.MahjongStore
import com.yehsung.aingcheck.core.stores.mahjong.startPractice
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.Job
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class GamesMahjongRenderDesktopTest {
    // 없으면: 패 그리기(통 · 삭 · 글자 · 뒷면)나 가로 판 배치가 깨져 빈 펠트만 나와도 상호작용 시험은 초록이다.
    @Test
    fun practiceTableRendersTilesOnFelt() {
        val h = UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }
        val mahjong = MahjongStore(null, h.storeScope, clock = { SwiftDate(1_800_000_000.0) }, botContext = h.storeScope.coroutineContext.minusKey(Job))
        mahjong.timersEnabled = false
        mahjong.practiceRuntime.delayScale = 0.0
        mahjong.practiceRuntime.pickHumanSeat = { 1 }
        mahjong.practiceRuntime.makeWall = { (0 until 136).shuffled(kotlin.random.Random(11)) }
        mahjong.practiceRuntime.nextSeed = { 5uL }
        h.mahjong = mahjong
        val games = GamesStore(h.context)
        games.appDidBecomeActive()
        games.mahjongScreenDidAppear()
        mahjong.startPractice(MahjongFormat.tonpuu, timed = false)
        h.testScope.advanceUntilIdle()
        val image = DesktopSnapshots.render(852, 393) { AingTheme(dark = true) { GamesMahjongTableView(games, mahjong, "나", null, onRules = {}, onLeaveTable = {}) } }
        DesktopSnapshots.writePng(image, File(DesktopSnapshots.outDir(), "mahjong-table-practice.png"))
        // 펠트 · 손 칸 · 패 몸체 크림색이 모두 있어야 한다(빈 화면 · 펠트만이 아니다).
        val cream = image.argb.count { p -> ((p shr 16) and 0xFF) > 230 && ((p shr 8) and 0xFF) > 225 && (p and 0xFF) > 240 }
        val felt = image.argb.count { p -> val r = (p shr 16) and 0xFF; val g = (p shr 8) and 0xFF; val b = p and 0xFF; r in 50..70 && g in 90..110 && b in 82..102 }
        assertTrue(cream > 5_000, "패 몸체가 안 보인다($cream)")
        assertTrue(felt > 20_000, "펠트가 안 보인다($felt)")
        val lobby = DesktopSnapshots.render(393, 852) {
            AingTheme(dark = false) { GamesMahjongScreen(games, MahjongStore(null, h.storeScope, clock = { SwiftDate(1_800_000_000.0) }), "나", null) }
        }
        DesktopSnapshots.writePng(lobby, File(DesktopSnapshots.outDir(), "mahjong-lobby.png"))
        h.close()
    }

    // 없으면: 판 도중 계정을 지운 사람 자리에 흐린 아잉이 서고 '상대 캐릭터'로 읽힌다(판 13 얼굴 규칙 검토 꼭-1 · 세 기기 공통 판정 J3 — 옛 꼴 '탈' 이니셜 그대로).
    // 서버는 그 자리를 user 없음 · deleted 참으로 준다(셋이 판을 계속한다). 게임 kit 아바타는 읽는 말을 비우므로 '탈' 글자 대신 캐릭터 초상 수로 잰다
    // (상대 초상만 세면 '내 캐릭터'로 읽히는 초상을 세워도 초록이라 어느 주어든 센다).
    @Test
    fun deletedSeatKeepsTheInitialNotACharacter() {
        val base = SwiftJson.decode(MahjongActionResponse.Serializer, RepoFiles.readText("Tests/checkTests/Fixtures/mahjong-rpc/mahjong_state__turn_mine.json")).state!!
        assertEquals(3 to 4, portraits(base, "mahjong-table-online.png"), "기준선: 넷이 앉은 판은 상대 캐릭터 셋 · 초상 넷(나 포함)")
        val left = base.copy(seats = base.seats!!.map { if (it.seatNo == 1) it.copy(user = null, deleted = true) else it })
        assertEquals(2 to 3, portraits(left, "mahjong-table-left-seat.png"), "탈퇴 자리는 캐릭터를 세우지 않는다(상대 셋 → 둘 · 초상 넷 → 셋)")
    }

    /** 온라인 판 [payload] 를 가로 탁자로 그려 (상대 캐릭터 초상 수, 모든 캐릭터 초상 수)를 센다 — '탈퇴' 카드가 초상 말로 읽히지 않는지도 본다. 그림은 [png] 로 남긴다. */
    @OptIn(ExperimentalTestApi::class)
    private fun portraits(payload: MahjongStatePayload, png: String): Pair<Int, Int> {
        val h = UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }
        val mahjong = MahjongStore(null, h.storeScope, clock = { SwiftDate(1_800_000_000.0) })
        mahjong.timersEnabled = false
        h.mahjong = mahjong
        val games = GamesStore(h.context)
        assertEquals(MahjongStateApplyOutcome.applied, mahjong.applyState(payload))
        val subjects = setOf(PortraitSubject.MINE, PortraitSubject.OPPONENT, PortraitSubject.PLAYER)
        fun said(n: SemanticsNode) = n.config.getOrElseNullable(SemanticsProperties.ContentDescription) { null } ?: emptyList()
        var count = -1 to -1
        runDesktopComposeUiTest(852, 393) {
            setContent { AingTheme(dark = true) { GamesMahjongTableView(games, mahjong, "나", null, onRules = {}, onLeaveTable = {}) } }
            waitForIdle()
            count = onAllNodes(hasContentDescription(PortraitSubject.OPPONENT), useUnmergedTree = true).fetchSemanticsNodes().size to
                onAllNodes(SemanticsMatcher("캐릭터 초상") { n -> said(n).any { it in subjects } }, useUnmergedTree = true).fetchSemanticsNodes().size
            for (card in onAllNodes(hasText(GamesMahjongText.deletedChip)).fetchSemanticsNodes()) {
                assertTrue(said(card).none { it in subjects }, "탈퇴 카드가 캐릭터로 읽힌다: ${said(card)}")
            }
        }
        val image = DesktopSnapshots.render(852, 393) { AingTheme(dark = true) { GamesMahjongTableView(games, mahjong, "나", null, onRules = {}, onLeaveTable = {}) } }
        DesktopSnapshots.writePng(image, File(DesktopSnapshots.outDir(), png))
        h.close()
        return count
    }
}
