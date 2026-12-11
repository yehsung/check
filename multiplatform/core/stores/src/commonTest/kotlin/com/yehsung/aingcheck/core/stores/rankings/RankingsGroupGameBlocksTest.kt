// 계약: .claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md §5 '지운다'(그룹 순위 숨김) · 대표 #d_HrSigZXx2cNw
// 〔판 14 · GGL v2〕 그룹 순위는 막은 게임도 그대로 보인다 — 혼자 판 · 다른 사람과의 판 기록은 그 그룹 순위에도 남는다.
package com.yehsung.aingcheck.core.stores.rankings

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.messages.NaturalKoNameCollation
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalCoroutinesApi::class)
class RankingsGroupGameBlocksTest {
    private fun teamMine(blocks2: String) = """{"status":"ok","mode":"group","requests_out":[],"teams":[
        {"team_id":"team-1","name":"아잉 데모팀","role":"member","visibility":"public","join_policy":"open","member_count":3,"weekly_goal_hours":40,
         "joined_at":"2026-09-01T00:00:00+00:00","prefs":{"show_work":true}},
        {"team_id":"team-2","name":"비밀 스터디","role":"owner","visibility":"private","join_policy":"approval","member_count":2,"weekly_goal_hours":20,
         "joined_at":"2026-09-15T01:00:00+00:00","prefs":{"show_work":true}$blocks2}
    ]}"""

    private val rank = """{"token":{"group":true,"global":true},"minigame":{"group":true,"global":true},"duel":{"group":true,"global":false}}"""

    // 없으면(v1 이 남으면): 테트리스를 막은 그룹 칩에서 테트리스가 메뉴에서 빠져 그 그룹 사람의 혼자 판 순위를 볼 수 없다.
    @Test
    fun aBlockingGroupChipKeepsEveryGame() = runTest {
        val blocks2 = ""","game_blocks":["tetris","gomoku"]"""
        val h = StoreHarness(this) { r ->
            when (r.rpcName) {
                "team_mine" -> Reply.Json(teamMine(blocks2))
                "my_account" -> Reply.Json("""{"status":"ok","rank":$rank}""")
                "team_league", "token_usage_board", "minigame_board", "minigame_yesterday_winner", "minigame_alltime_board" -> Reply.Json("[]")
                else -> if (r.path == "/rest/v1/profiles" && r.method == "GET") Reply.Json("""[{"token_usage_public":true}]""") else null
            }
        }
        h.serverMode = TestServerMode.group
        h.signIn()
        val store = RankingsStore(h.context, h.storeScope, NaturalKoNameCollation)
        store.tabDidAppear()
        advanceUntilIdle()
        store.select(RankingsBoard.minigame)
        advanceUntilIdle()
        store.selectChip("team-2")
        advanceUntilIdle()
        store.select(MiniGameKind.tetris)
        advanceUntilIdle()
        assertEquals(MiniGameKind.tetris, store.miniGameKind, "막은 그룹 칩에서도 테트리스를 고를 수 있다")
        assertEquals(RankingsScope.group, store.currentScope)
    }
}
