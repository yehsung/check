// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §6-2 — 그 그룹 순위 화면에서 막은 게임 칩을 숨긴다(그룹 범위의 teams[].game_blocks).
// '모든 그룹' 칩 · 전체 범위 · 막지 않은 그룹 칩은 그대로.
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

    // 없으면: 테트리스를 막은 그룹 칩에서 테트리스가 메뉴에 남아 늘 빈 표다 · 또는 막지 않은 칩 · 전체에서도 숨는다.
    @Test
    fun chosenGroupChipHidesTheGamesThatGroupBlocks() = runTest {
        var blocks2 = ""","game_blocks":["tetris","timing_bar"]"""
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
        assertEquals(RankingsScope.group, store.currentScope)
        assertEquals(emptySet(), store.miniGameHiddenKinds, "'모든 그룹' 칩 — 서버도 그대로다")

        store.selectChip("team-2")
        advanceUntilIdle()
        assertEquals(setOf(MiniGameKind.timingBar, MiniGameKind.tetris), store.miniGameHiddenKinds)
        // '모든 그룹' 칩으로 돌아오면 막은 그룹이 아직 골라져 있어도(지금 탭과 같은 고른 그룹) 숨기지 않는다.
        store.selectChip(null)
        advanceUntilIdle()
        assertEquals("team-2", store.peopleTeamID)
        assertEquals(emptySet(), store.miniGameHiddenKinds, "'모든 그룹' 칩 — 막은 그룹을 고른 채여도 그대로")
        store.selectChip("team-1")
        advanceUntilIdle()
        assertEquals(emptySet(), store.miniGameHiddenKinds, "막지 않은 그룹")

        store.selectChip("team-2")
        store.selectScope(RankingsScope.all)
        advanceUntilIdle()
        assertEquals(emptySet(), store.miniGameHiddenKinds, "전체 범위는 그대로")
        store.selectScope(RankingsScope.group)
        advanceUntilIdle()

        blocks2 = ""","game_blocks":["all"]"""
        h.session.refreshProfile()
        advanceUntilIdle()
        store.selectChip("team-2")
        advanceUntilIdle()
        assertEquals(MiniGameKind.entries.toSet(), store.miniGameHiddenKinds, "all = 모든 게임")

        blocks2 = "" // 꺼짐 — 칸 자체가 없다
        h.session.refreshProfile()
        advanceUntilIdle()
        assertEquals(emptySet(), store.miniGameHiddenKinds)
    }
}
