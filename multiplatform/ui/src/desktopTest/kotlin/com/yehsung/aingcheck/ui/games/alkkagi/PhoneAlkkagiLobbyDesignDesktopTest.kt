// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §6-2(아이폰 4ec2b4415 · 알까기 로비 틀) · 상시 #r_HxsSbcUerv2o(두 모드 구성 하나)
// 〔새 디자인 4단계 · 로비 틀〕 그림 띠(전적 · 내 루비 딱지) → 받은 신청 줄 → 보낸 신청 → 연습 상대 카드 → 상대 → 지금 대결 → 순위 · 머리 책 → 규칙 시트.
// 로비는 실서버 픽스처 응답(alkkagi_lobby__ok — 받은 신청 하나 · 보낸 신청 하나 · 사람 14)으로 세운다.
// 기준 그림 = ui/snapshots/games/alkkagi/desktop/phone-alkkagi-lobby-{dark,light}.png.
package com.yehsung.aingcheck.ui.games.alkkagi

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.foundation.layout.size
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiOnlineStore
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiPhoneFirstTimeCoach
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiServing
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.AlkkagiResponse
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import com.yehsung.aingcheck.ui.games.GamesLobbyTags
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlin.test.BeforeTest
import kotlin.test.Test

@OptIn(ExperimentalTestApi::class, kotlinx.coroutines.ExperimentalCoroutinesApi::class)
class PhoneAlkkagiLobbyDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun fixture(name: String): AlkkagiResponse = SwiftJson.decode(AlkkagiResponse.serializer(), RepoFiles.readText("$FIX/$name.json"))

    private class Rig(val games: GamesStore, val alkkagi: AlkkagiOnlineStore)

    /** 로비 픽스처로 세운 스토어 + 게임 스토어(내 루비 1,234). [recordWins] 는 기준선용 전적 바꿈. */
    private fun rig(recordWins: Long? = null): Rig {
        val scope = TestScope()
        val lobby = fixture("alkkagi_lobby__ok").let { l -> if (recordWins == null) l else l.copy(record = l.record?.copy(wins = recordWins)) }
        val ranking = fixture("alkkagi_ranking__ok")
        val stub = AlkkagiServing { call ->
            when (call.rpcName) {
                "alkkagi_lobby" -> lobby
                "alkkagi_ranking" -> ranking
                else -> throw kotlinx.coroutines.CancellationException("각본 없음 ${call.rpcName}")
            }
        }
        val s = AlkkagiOnlineStore(scope, stub, clock = { SwiftDate(lobby.serverNowMs / 1000) })
        s.outsidePollStepSeconds = 3_600.0
        s.rankingEnabled = true // 순위 절(§8 공용 순위 줄)이 서게
        s.spectatorFeaturesEnabled = true // '지금 대결 중' 절(§8 관전 줄 — 두 얼굴 · [관전] 회색 + 눈)이 서게
        // 시험 시계 위에서 로비를 한 번 받는다(runBlocking 으로 기다리면 시험 스케줄러가 안 돌아 멈춘다).
        scope.launch { s.refreshLobby(); s.refreshRanking() }
        scope.runCurrent()
        scope.advanceTimeBy(100)
        scope.runCurrent()
        check(s.users.isNotEmpty()) { "로비 픽스처가 서지 않았다" }
        val h = UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }
        h.tetris.rubyBalance = 1_234
        h.prefs.putBoolean(AlkkagiPhoneFirstTimeCoach.seenKey, true)
        return Rig(GamesStore(h.context), s)
    }

    private fun scene(dark: Boolean, recordWins: Long? = null): @Composable () -> Unit {
        val pool = ArrayDeque(List(POOL) { rig(recordWins) })
        return {
            val r = remember { pool.removeFirst() }
            BoardTestTheme(dark) {
                GamesAlkkagiScreen(r.games, r.alkkagi, myUserID = null, myName = "나", refreshHz = 60, modifier = Modifier.size(W.dp, H.dp), onBack = {}, reduceMotion = true)
            }
        }
    }

    /** 기준선: 그림 띠의 전적 딱지 숫자만 바꾼다. */
    private fun shot(dark: Boolean) = W4cDesktopSnapshots.check(
        "games/alkkagi", "phone-alkkagi-lobby-${if (dark) "dark" else "light"}", W, H, scene(dark), scene(dark, recordWins = 7),
    )

    @Test fun lobbyDark() = shot(true)
    @Test fun lobbyLight() = shot(false)

    /** 띠 하나 · 받은 신청 줄 · 연습 상대 카드 · 옛 '내 전적' 카드 없음 · 머리 책 → 규칙 시트. */
    @Test
    fun lobbyFrameOrderAndRulesBook() = runDesktopComposeUiTest(W, H) {
        // 남은 시간 글이 1초마다 돈다 — 시계를 손으로 넘긴다.
        mainClock.autoAdvance = false
        val r = rig()
        setContent { BoardTestTheme { GamesAlkkagiScreen(r.games, r.alkkagi, myUserID = null, myName = "나", refreshHz = 60, onBack = {}, reduceMotion = true) } }
        mainClock.advanceTimeBy(500)
        onAllNodesWithTag(GamesLobbyTags.HERO).assertCountEquals(1)
        onAllNodesWithTag(GamesLobbyTags.INVITE_ROW).assertCountEquals(1)
        onAllNodesWithTag(AlkkagiLobbyTags.PRACTICE).assertCountEquals(1)
        onAllNodesWithTag(GamesLobbyTags.RULES_SHEET).assertCountEquals(0)
        onNodeWithTag(GamesLobbyTags.RULES_BOOK).performClick()
        mainClock.advanceTimeBy(500)
        onAllNodesWithTag(GamesLobbyTags.RULES_SHEET).assertCountEquals(1)
    }

    private companion object {
        const val W = 390
        const val H = 2000
        const val POOL = 6
        const val FIX = "Tests/checkTests/Fixtures/alkkagi-rpc"
    }
}
