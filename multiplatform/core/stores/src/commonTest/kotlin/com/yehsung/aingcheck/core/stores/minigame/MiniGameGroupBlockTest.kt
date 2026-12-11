// 계약: .claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md §5 '지운다'(혼자 판 판 표 막기 · 판 표 없이 끝난 판 버리기 · start_round game_blocked 갈래)
// 〔판 14 · GGL v2〕 혼자 판(미니게임 · 언덕 혼자)은 그룹이 막지 않는다 — 판 표를 늘 묻고 점수를 올린다. v2 서버는 판 표를 game_blocked 로 거절하지 않는다.
package com.yehsung.aingcheck.core.stores.minigame

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.Reply
import com.yehsung.aingcheck.core.stores.games.StoreHarness
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals

@OptIn(ExperimentalCoroutinesApi::class)
class MiniGameGroupBlockTest {
    private fun route(start: String): (RecordedRequest) -> Reply? = { r ->
        when {
            r.rpcName == "minigame_start_round" -> Reply.Json(start)
            r.rpcName == "minigame_submit_score" -> Reply.Json("""{"status":"ok","best_score":13,"plays":1,"improved":true}""")
            r.rpcName == "minigame_board" || r.rpcName == "minigame_yesterday_winner" -> Reply.Json("[]")
            r.path == "/rest/v1/profiles" && r.method == "GET" -> Reply.Json("""[{"minigame_public":true}]""")
            else -> null
        }
    }

    // 없으면(v1 이 남으면): 그룹장이 고른 게임의 혼자 판이 판 표를 묻지 않아 점수가 순위에 오르지 않는다.
    @Test
    fun soloRoundsAskATokenAndRecordTheScore() = runTest {
        for (kind in listOf(MiniGameKind.flappy, MiniGameKind.hill)) {
            val h = StoreHarness(this, route = route("""{"status":"ok","token":"t1"}"""))
            h.signIn()
            val hub = GamesMiniGameHub(h.context)
            hub.openScreen(kind)
            hub.beginRound(kind)
            advanceUntilIdle()
            assertEquals(1, h.server.count("minigame_start_round"), "$kind 판 표")
            hub.recordScore(kind, 11)
            advanceUntilIdle()
            assertEquals(1, h.server.count("minigame_submit_score"), "$kind 점수 올리기")
            assertEquals(emptyList(), h.blockRefreshes, "혼자 판은 그룹 목록을 다시 읽지 않는다")
        }
    }

    // 없으면(v1 이 남으면): 옛 서버의 game_blocked 거절에 '같은 그룹 사람끼리' 글을 띄운다 — 혼자 판에는 맞지 않는 말이다.
    @Test
    fun anOldGameBlockedAnswerIsAnOrdinaryRefusal() = runTest {
        val h = StoreHarness(this, route = route("""{"status":"game_blocked"}"""))
        h.signIn()
        val hub = GamesMiniGameHub(h.context)
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        assertEquals(1, h.server.count("minigame_start_round"))
        assertNotEquals(GameBlockText.blockedFallback, hub.submitNotice)
        assertEquals(emptyList(), h.blockRefreshes)
    }
}
