// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §4-2(minigame_start_round → game_blocked · 판 표 없음) · §5
// 〔판 14 · 그룹 게임 잠그기〕 혼자 판(미니게임) — 서버가 판 표를 주지 않으면 까닭을 말하고 막힘을 다시 읽는다. 막힘을 알면 묻지 않는다.
package com.yehsung.aingcheck.core.stores.minigame

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.rules.groupgames.GameBlocks
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.Reply
import com.yehsung.aingcheck.core.stores.games.StoreHarness
import com.yehsung.aingcheck.core.wire.models.GroupBlockedGame
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalCoroutinesApi::class)
class MiniGameGroupBlockTest {
    private val named = "막기 시험 하나 그룹이 막아 둔 게임이에요"

    private fun route(start: String): (RecordedRequest) -> Reply? = { r ->
        when {
            r.rpcName == "minigame_start_round" -> Reply.Json(start)
            r.rpcName == "minigame_submit_score" -> Reply.Json("""{"status":"ok","best_score":13,"plays":1,"improved":true}""")
            r.rpcName == "minigame_board" || r.rpcName == "minigame_yesterday_winner" -> Reply.Json("[]")
            r.path == "/rest/v1/profiles" && r.method == "GET" -> Reply.Json("""[{"minigame_public":true}]""")
            else -> null
        }
    }

    // 없으면: 화면이 옛 막힘을 보고 있을 때 서버가 판 표를 안 줘도 말이 없어 기록되지 않는 판을 계속 두게 되고, 자물쇠가 다음 게임 탭 열기까지 안 선다.
    @Test
    fun serverRefusalSaysWhyAndAsksForFreshBlocks() = runTest {
        val h = StoreHarness(this, route = route("""{"status":"game_blocked"}"""))
        h.signIn()
        val hub = GamesMiniGameHub(h.context)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        assertEquals(1, h.server.count("minigame_start_round"))
        assertEquals(GameBlockText.blockedFallback, hub.submitNotice)
        assertEquals(listOf(true), h.blockRefreshes, "거절 뒤 = 스로틀 없는 다시 읽기")
    }

    // 없으면: 막힌 줄 알면서 판 표를 묻고(헛 왕복) · 판 표 없이 끝난 판이 인편에 남아 백오프로 영영 판 표를 다시 묻는다.
    @Test
    fun aKnownBlockAsksNoTokenAndLeavesNoPendingScore() = runTest {
        val h = StoreHarness(this, route = route("""{"status":"ok","token":"t1"}"""))
        h.signIn()
        h.gameBlocks = GameBlocks.of(true, listOf(GroupBlockedGame("flappy", listOf("t1"), listOf("막기 시험 하나"))))
        val hub = GamesMiniGameHub(h.context)
        hub.openScreen(MiniGameKind.flappy)
        hub.beginRound(MiniGameKind.flappy)
        advanceUntilIdle()
        assertEquals(0, h.server.count("minigame_start_round"))
        assertEquals(named, hub.submitNotice)
        hub.recordScore(MiniGameKind.flappy, 11)
        advanceUntilIdle()
        assertEquals(emptyList(), hub.pendingSubmits)
        assertEquals(0, h.server.count("minigame_submit_score"))
        assertEquals(named, hub.submitNotice)
    }

    // 〔판 14 · 언덕 합침 — 대표 #d_kYCWMB54nmSW〕 없으면: 언덕 혼자 판만 공용 문을 비껴가 막힌 그룹에서도 판 표를 묻거나 · 서버 거절에 말이 없다.
    @Test
    fun hillSoloRoundGoesThroughTheSameDoor() = runTest {
        val refused = StoreHarness(this, route = route("""{"status":"game_blocked"}"""))
        refused.signIn()
        val hub1 = GamesMiniGameHub(refused.context)
        hub1.openScreen(MiniGameKind.hill)
        advanceUntilIdle()
        assertEquals(1, refused.server.count("minigame_start_round"), "기준선: 막힘을 모르면 판 표를 묻는다")
        assertEquals(GameBlockText.blockedFallback, hub1.submitNotice)
        assertEquals(listOf(true), refused.blockRefreshes)

        val known = StoreHarness(this, route = route("""{"status":"ok","token":"t1"}"""))
        known.signIn()
        known.gameBlocks = GameBlocks.of(true, listOf(GroupBlockedGame("hill", listOf("t1"), listOf("막기 시험 하나"))))
        val hub2 = GamesMiniGameHub(known.context)
        hub2.openScreen(MiniGameKind.hill)
        hub2.beginRound(MiniGameKind.hill)
        advanceUntilIdle()
        assertEquals(0, known.server.count("minigame_start_round"))
        assertEquals(named, hub2.submitNotice)
        hub2.recordScore(MiniGameKind.hill, 420)
        advanceUntilIdle()
        assertEquals(emptyList(), hub2.pendingSubmits)
        assertEquals(0, known.server.count("minigame_submit_score"))
    }
}
