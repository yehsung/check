// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §6-1(아이폰 15b8a7293 · 1:1 테트리스) · 상시 #r_HxsSbcUerv2o(두 모드 구성 하나)
// 〔새 디자인 4단계 · 1:1 테트리스〕 폰 그림(LocalGamesPhoneDesign = true) — 판 위 결과 덮개(어둡게 덮기 없음) · 조작 줄 자리 [로비로] ·
// 상대 줄 얼굴 32 · 이름 type15 600 · '보낸 공격' accent · 머리 칩 type13 600 을 두 모드로 그려 기준 그림과 대조한다.
// Windows 길(거짓)은 GamesSnapshotDesktopTest 의 tetris-duel-match 옛 기준 그림이 지킨다.
// 기준 그림 = ui/snapshots/games/tetris/desktop/phone-tetris-duel-{match,won,lost}-{dark,light}.png.
package com.yehsung.aingcheck.ui.games.minigame

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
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
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.TetrisActionResponse
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import com.yehsung.aingcheck.ui.games.GamesFrameTags
import com.yehsung.aingcheck.ui.games.LocalGamesPhoneDesign
import com.yehsung.aingcheck.ui.games.tetris.GamesTetrisDuelMatchView
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.test.TestScope
import kotlin.test.BeforeTest
import kotlin.test.Test

@OptIn(ExperimentalTestApi::class)
class PhoneTetrisDuelDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val now = SwiftDate(1_789_621_500.0)

    /** 데모 픽스처 한 장으로 판을 세운 스토어(판 경과 시계는 멈춘다 — 렌더 사이에 초가 넘어가면 장면이 흔들린다). */
    private fun store(fixture: String): GamesStore {
        val h = UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }
        h.tetris.clock = { now }
        h.tetris.uptime = { 1_000.0 }
        val store = GamesStore(h.context)
        val state = SwiftJson.decode(TetrisActionResponse.serializer(), RepoFiles.readText("$FIXTURES/rpc.tetris_state@$fixture.json"))
        store.tetris.applyState(requireNotNull(state.state))
        check(store.tetris.match != null) { "픽스처로 판이 서지 않았다: $fixture" }
        return store
    }

    /** 그릴 때마다 새 스토어(화면이 내려가며 손가락 · 키를 놓는다 — 같은 스토어면 둘째 그림이 달라질 수 있다). */
    private fun scene(dark: Boolean, fixture: String, meName: String = "나", meCharacter: String = "fox"): @Composable () -> Unit {
        val pool = ArrayDeque(List(POOL) { store(fixture) })
        return {
            val store = remember { pool.removeFirst() }
            AingTheme(dark = dark) {
                CompositionLocalProvider(LocalGamesPhoneDesign provides true) {
                    // 〔새 디자인 4단계 · §8 대국 머리〕 폰 머리줄(이름 + 판돈 · 관전 부제 · 책)이 서게 뒤로 · 책을 넘긴다.
                    GamesTetrisDuelMatchView(store, refreshHz = 60, appActive = true, reduceMotion = true, meName = meName,
                        modifier = Modifier.size(W.dp, H.dp), meCharacterID = meCharacter, onBack = {}, onRules = {})
                }
            }
        }
    }

    private fun mode(dark: Boolean) = if (dark) "dark" else "light"

    private fun shot(name: String, dark: Boolean, fixture: String, baselineName: String? = null, baselineCharacter: String? = null) = W4cDesktopSnapshots.check(
        "games/tetris", "phone-tetris-duel-$name-${mode(dark)}", W, H,
        scene(dark, fixture), scene(dark, fixture, meName = baselineName ?: "나", meCharacter = baselineCharacter ?: "fox"),
    )

    @Test fun matchDark() = shot("match", true, "demo-tetris-playing", baselineName = "나둘")
    @Test fun matchLight() = shot("match", false, "demo-tetris-playing", baselineName = "나둘")
    @Test fun wonDark() = shot("won", true, "demo-tetris-won", baselineCharacter = "shiba")
    @Test fun wonLight() = shot("won", false, "demo-tetris-won", baselineCharacter = "shiba")
    @Test fun lostDark() = shot("lost", true, "demo-tetris-lost", baselineCharacter = "shiba")
    @Test fun lostLight() = shot("lost", false, "demo-tetris-lost", baselineCharacter = "shiba")

    /** 〔새 디자인 4단계 · 로비 틀 §6-2〕 로비: 그림 띠 → 받은 신청 줄 → …. 기준선은 내 루비 딱지 숫자 하나. Windows 는 옛 기준 그림(lobby-invites-light)이 지킨다. */
    private fun lobbyStore(ruby: Long): GamesStore {
        val h = UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }
        h.tetris.clock = { now }
        h.tetris.uptime = { 1_000.0 }
        val store = GamesStore(h.context)
        val lobby = SwiftJson.decode(com.yehsung.aingcheck.core.wire.games.TetrisLobbyResponse.serializer(), RepoFiles.readText("$FIXTURES/_games-tetris-lobby-invites/rpc.tetris_lobby.json"))
        kotlinx.coroutines.runBlocking { store.tetris.applyLobby(lobby) }
        h.tetris.rubyBalance = ruby // 로비 응답이 잔액을 싣는다(42) — 기준선이 달라지게 받은 뒤에 덮는다.
        return store
    }

    private fun lobbyScene(dark: Boolean, ruby: Long = 100): @Composable () -> Unit {
        val pool = ArrayDeque(List(POOL) { lobbyStore(ruby) })
        return {
            val store = remember { pool.removeFirst() }
            AingTheme(dark = dark) {
                CompositionLocalProvider(LocalGamesPhoneDesign provides true) {
                    com.yehsung.aingcheck.ui.games.tetris.GamesTetrisDuelScreen(store, myUserID = null, refreshHz = 60, now = { now }, modifier = Modifier.size(W.dp, LOBBY_H.dp))
                }
            }
        }
    }

    @Test fun lobbyDark() = W4cDesktopSnapshots.check("games/tetris", "phone-tetris-duel-lobby-dark", W, LOBBY_H, lobbyScene(true), lobbyScene(true, ruby = 7))
    @Test fun lobbyLight() = W4cDesktopSnapshots.check("games/tetris", "phone-tetris-duel-lobby-light", W, LOBBY_H, lobbyScene(false), lobbyScene(false, ruby = 7))

    /** 폰 결과: 판 위 덮개 → 접기 → 알약 → 펼치기 · 조작 줄 자리 [로비로](판 22 부터 [다시 신청]이 옆에). */
    @Test
    fun phoneResultFoldsAndLobbySitsWhereTheControlsWere() = runDesktopComposeUiTest(W, H) {
        val store = store("demo-tetris-won")
        setContent {
            AingTheme(dark = false) { CompositionLocalProvider(LocalGamesPhoneDesign provides true) {
                GamesTetrisDuelMatchView(store, refreshHz = 60, appActive = true, reduceMotion = true, meName = "나", modifier = Modifier.size(W.dp, H.dp))
            } }
        }
        waitForIdle()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(1)
        onAllNodesWithTag(GamesFrameTags.LOBBY, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GamesFrameTags.AGAIN, useUnmergedTree = true).assertCountEquals(0)
        onAllNodesWithTag("tetris.duel.hardDrop", useUnmergedTree = true).assertCountEquals(0)
        onNodeWithTag(GamesFrameTags.RESULT_FOLD).performClick()
        waitForIdle()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(0)
        onNodeWithTag(GamesFrameTags.RESULT_PILL).performClick()
        waitForIdle()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(1)
    }

    private companion object {
        const val W = 390
        const val H = 844
        const val LOBBY_H = 1500
        const val POOL = 6
        const val FIXTURES = "Sources/CheckMobileKit/Demo/Fixtures/games"
    }
}
