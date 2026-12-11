// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §6-2(아이폰 0cade948f · 1:1 길건너 로비 틀) · 상시 #r_HxsSbcUerv2o(두 모드 구성 하나)
// 〔새 디자인 4단계 · 로비 틀〕 그림 띠(전적 · 내 루비) → 받은 신청 줄 → 보낸 신청 → 상대 → 순위 · '이렇게 겨뤄요' = 머리 책 → 규칙 시트.
// 로비는 실서버 픽스처 응답(crossy_duel_lobby__ok — 받은 신청 하나 · 보낸 신청 하나)으로 세운다.
// 기준 그림 = ui/snapshots/games/crossy/desktop/phone-crossy-duel-lobby-{dark,light}.png.
package com.yehsung.aingcheck.ui.games.crossy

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
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelStore
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.CrossyDuelLobbyResponse
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import com.yehsung.aingcheck.ui.games.GamesLobbyTags
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.gomoku.FakeBoardHost
import com.yehsung.aingcheck.ui.games.gomoku.RpcStub
import com.yehsung.aingcheck.ui.games.gomoku.fixtureText
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.core.stores.crossy.refreshRanking
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlin.test.BeforeTest
import kotlin.test.Test

@OptIn(ExperimentalTestApi::class, kotlinx.coroutines.ExperimentalCoroutinesApi::class)
class PhoneCrossyDuelLobbyDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private class Rig(val games: GamesStore, val duel: CrossyDuelStore)

    /** 로비 픽스처로 세운 스토어 + 게임 스토어(내 루비 1,234). [wins] 는 기준선용 전적 바꿈. */
    private fun rig(wins: Long? = null): Rig {
        val raw = SwiftJson.decode(CrossyDuelLobbyResponse.serializer(), RepoFiles.readText("$FIX/crossy_duel_lobby__ok.json"))
        val lobby = if (wins == null) raw else raw.copy(me = raw.me?.copy(wins = wins))
        val clock = { SwiftDate((raw.serverNowMs ?: 0.0) / 1000) }
        val scope = TestScope()
        val stub = RpcStub(scope).respondWith("crossy_duel_ranking") { _, _ -> fixtureText(FIX, "crossy_duel_ranking__ok") }
        val host = FakeBoardHost(stub.service(clock), ME, AppConfig(duelsEnabled = true), clock)
        val s = CrossyDuelStore(host, scope, clock)
        s.gameLoopStepSeconds = 3_600.0
        s.pollStepSeconds = 3_600.0
        s.uptime = { 1_000.0 }
        s.rankingEnabled = true
        scope.launch { s.applyLobby(lobby); s.refreshRanking() } // 순위 절(§8 공용 순위 줄)이 서게
        scope.runCurrent()
        scope.advanceTimeBy(100)
        scope.runCurrent()
        check(s.visibleIncomingInvites.isNotEmpty()) { "로비 픽스처가 서지 않았다" }
        val h = UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }
        h.tetris.rubyBalance = 1_234
        return Rig(GamesStore(h.context), s)
    }

    private fun scene(dark: Boolean, wins: Long? = null): @Composable () -> Unit {
        val pool = ArrayDeque(List(POOL) { rig(wins) })
        return {
            val r = remember { pool.removeFirst() }
            BoardTestTheme(dark) {
                GamesCrossyDuelScreen(r.games, r.duel, myUserID = ME, refreshHz = 60, modifier = Modifier.size(W.dp, H.dp), onBack = {}, reduceMotion = true)
            }
        }
    }

    /** 기준선: 그림 띠의 전적 딱지 숫자만 바꾼다. */
    private fun shot(dark: Boolean) = W4cDesktopSnapshots.check(
        "games/crossy", "phone-crossy-duel-lobby-${if (dark) "dark" else "light"}", W, H, scene(dark), scene(dark, wins = 7),
    )

    @Test fun lobbyDark() = shot(true)
    @Test fun lobbyLight() = shot(false)

    /** 띠 하나 · 받은 신청 줄 · 옛 '내 전적' 카드 없음 · 머리 책 → '이렇게 겨뤄요' 시트. */
    @Test
    fun lobbyFrameAndRulesBook() = runDesktopComposeUiTest(W, H) {
        mainClock.autoAdvance = false
        val r = rig()
        setContent { BoardTestTheme { GamesCrossyDuelScreen(r.games, r.duel, myUserID = ME, refreshHz = 60, onBack = {}, reduceMotion = true) } }
        mainClock.advanceTimeBy(500)
        onAllNodesWithTag(GamesLobbyTags.HERO).assertCountEquals(1)
        onAllNodesWithTag(GamesLobbyTags.INVITE_ROW).assertCountEquals(1)
        onAllNodesWithTag(GamesLobbyTags.RULES_SHEET).assertCountEquals(0)
        onNodeWithTag(GamesLobbyTags.RULES_BOOK).performClick()
        mainClock.advanceTimeBy(500)
        onAllNodesWithTag(GamesLobbyTags.RULES_SHEET).assertCountEquals(1)
    }

    private companion object {
        const val W = 390
        const val H = 1500
        const val POOL = 6
        const val FIX = "Tests/checkTests/Fixtures/crossy-duel-rpc"
        const val ME = "06294292-2330-4534-a668-2492b7976017"
    }
}
