// 계약: .claude/game-switch-1212/CONTRACT-game-switch.md §4 · §5 · devices/TODO-android.md §1 '혼자 하기 판 시작' · §6 ④
// 〔판 15 · 게임 끄고 켜기〕 꺼진 혼자 게임의 판 시작 거절(game_off) — 토큰을 다시 기다리지 않고 안내 한 줄 + 스위치 다시 읽기.
package com.yehsung.aingcheck.core.stores.minigame

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.Reply
import com.yehsung.aingcheck.core.stores.games.StoreHarness
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MiniGameGameSwitchTest {
    private val route: (RecordedRequest) -> Reply? = { r ->
        when {
            r.rpcName == "minigame_start_round" -> Reply.Json("""{"status":"game_off"}""")
            r.rpcName == "minigame_board" || r.rpcName == "minigame_yesterday_winner" -> Reply.Json("[]")
            r.path == "/rest/v1/profiles" && r.method == "GET" -> Reply.Json("""[{"minigame_public":true}]""")
            else -> null
        }
    }

    // 없으면: 꺼진 게임의 판 표 거절이 보통 거절처럼 백오프로 거듭 다시 부르고(인편 수명 30분 동안) · 안내가 없고 · 칸이 1분 동안 남는다.
    @Test
    fun gameOffDropsTheWaitingScoreSaysSoAndRereadsTheSwitch() = runTest {
        val h = StoreHarness(this, route = route)
        h.signIn()
        val hub = GamesMiniGameHub(h.context)
        var rereads = 0
        hub.onSwitchedOff = { rereads += 1 }
        hub.openScreen(MiniGameKind.flappy)
        hub.beginRound(MiniGameKind.flappy)
        advanceUntilIdle()
        assertEquals(GameSwitchText.off, hub.submitNotice)
        assertTrue(rereads >= 1, "스위치를 다시 읽지 않았다")
        hub.recordScore(MiniGameKind.flappy, 11)
        advanceUntilIdle()
        val asked = h.server.count("minigame_start_round")
        advanceTimeBy(30 * 60_000L)
        advanceUntilIdle()
        assertEquals(asked, h.server.count("minigame_start_round"), "꺼진 게임 판 표를 백오프로 다시 부른다")
        assertTrue(hub.pendingSubmits.none { it.kind == MiniGameKind.flappy }, "토큰 기다리는 인편이 남았다")
        assertEquals(0, h.server.count("minigame_submit_score"))
    }
}
