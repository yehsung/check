// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §1 · §2 · §3-1 · §3-2
// 〔판 14 · 그룹 게임 잠그기〕 그룹 설정 '막은 게임': 누가 보고 누가 바꾸나 · team_update(p_patch.game_blocks) 모양 · 덮개 · 되돌림 글.
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.foundation.ship.likeTheShippedApp
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class GroupGameBlocksSettingsTest {
    private val me = StoreHarness.ME

    private fun bootstrap(on: Boolean?): String =
        if (on == null) ServerModeFixtures.appBootstrapGroup
        else ServerModeFixtures.appBootstrapGroup.replace("\"features\":{", "\"features\":{\"team_game_blocks\":$on,")

    private fun row(role: String, blocks: String?, adminManaged: Boolean = false): String =
        """{"team_id":"g-1","name":"새벽반","role":"$role","visibility":"public","join_policy":"open","admin_managed":$adminManaged,""" +
            """"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-11-01T00:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0""" +
            (if (blocks != null) ""","game_blocks":$blocks""" else "") + "}"

    private fun mine(row: String): Reply = Reply.Json("""{"status":"ok","mode":"group","teams":[$row],"requests_out":[]}""")

    private suspend fun TestScope.make(
        switchOn: Boolean? = true,
        teamMine: () -> Reply,
        extra: (RecordedRequest) -> Reply? = { null },
    ): Pair<StoreHarness, GroupSettingsStore> {
        val body = bootstrap(switchOn)
        val h = StoreHarness(this) { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> teamMine()
                ServerModeFixtures.APP_BOOTSTRAP -> Reply.Json(body)
                else -> extra(r)
            }
        }
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$me","bootstrap":$body}""")
        val groups = GroupsStore(h.context, h.storeScope)
        h.signIn(me)
        return h to GroupSettingsStore(groups, "g-1")
    }

    private fun StoreHarness.patches(): List<String> =
        storeRequests.filter { it.rpcName == "team_update" }.map { Regex("\"p_patch\":(\\{[^}]*\\})").find(it.bodyText)!!.groupValues[1] }

    // 없으면: 그룹원에게 바꾸는 칸이 서거나(서버 forbidden) · 스위치가 꺼졌는데 칸이 서서 저장이 invalid 로 튕기거나 · 운영자 관리 그룹(소마)의 그룹장이 바꾸게 된다.
    @Test
    fun onlyStaffOfAnOrdinaryGroupWithTheSwitchOnEdit() = runTest {
        data class Case(val role: String, val adminManaged: Boolean, val switchOn: Boolean?, val shown: Boolean, val edits: Boolean)
        val cases = listOf(
            Case("owner", false, true, shown = true, edits = true),
            Case("deputy", false, true, shown = true, edits = true),
            Case("member", false, true, shown = true, edits = false),
            Case("owner", true, true, shown = true, edits = false),
            Case("owner", false, false, shown = false, edits = false),
            Case("owner", false, null, shown = false, edits = false),
        )
        for (c in cases) {
            val (h, store) = make(c.switchOn, { mine(row(c.role, "[]", c.adminManaged)) })
            val gate = h.context.serverGate.state
            assertEquals(c.shown, store.gameBlocksShown(gate), "보임: $c")
            assertEquals(c.edits, store.canEditGameBlocks(gate), "바꿈: $c")
        }
    }

    // 없으면: 서버가 받지 않는 모양(겹침 · 차례 · all 섞임)을 보내거나 · 빈 배열(다 풀기)을 키째 빼 먹어 풀리지 않거나 · 저장하는 동안 옛 값이 깜박인다.
    @Test
    fun leaderSavesTheNormalizedListAndEmptyMeansUnblockAll() = runTest {
        var blocks = "[]"
        val (h, store) = make(teamMine = { mine(row("owner", blocks)) }) { r ->
            if (r.rpcName == "team_update") {
                blocks = Regex("\"game_blocks\":(\\[[^]]*])").find(r.bodyText)!!.groupValues[1]
                Reply.Json("""{"status":"ok","team":{"team_id":"g-1","game_blocks":$blocks}}""")
            } else null
        }
        assertEquals(emptyList(), store.gameBlocks)
        store.saveGameBlocks(listOf("gomoku", "tetris", "gomoku", "next_year_game"))
        assertEquals(listOf("tetris", "gomoku"), store.gameBlocks, "누르는 순간 덮개(§2 차례 · 겹침 · 모르는 키 뺌)")
        advanceUntilIdle()
        assertEquals(GameBlockText.saved, store.notice)
        assertEquals(listOf("tetris", "gomoku"), store.gameBlocks)

        assertNull(store.saveGameBlocks(listOf("gomoku", "tetris")), "같은 값이면 부르지 않는다")
        store.saveGameBlocks(listOf("chess", "all"))
        advanceUntilIdle()
        assertEquals(listOf("all"), store.gameBlocks)
        store.saveGameBlocks(emptyList())
        advanceUntilIdle()
        assertEquals(emptyList(), store.gameBlocks)
        assertEquals(listOf("""{"game_blocks":["tetris","gomoku"]}""", """{"game_blocks":["all"]}""", """{"game_blocks":[]}"""), h.patches())
    }

    // 없으면: invalid(그사이 스위치가 꺼짐)에 막은 게임 말이 아닌 '바꿀 수 없는 값'이 뜨거나 · 저장 못 한 값이 그대로 보여 막힌 줄 안다.
    @Test
    fun refusalsRollBack() = runTest {
        var reply = "invalid"
        val (h, store) = make(teamMine = { mine(row("deputy", """["chess"]""")) }) { r ->
            if (r.rpcName == "team_update") Reply.Json("""{"status":"$reply"}""") else null
        }
        assertEquals(listOf("chess"), store.gameBlocks)
        store.saveGameBlocks(listOf("chess", "gomoku"))
        assertEquals(listOf("gomoku", "chess"), store.gameBlocks)
        advanceUntilIdle()
        assertEquals(listOf("chess"), store.gameBlocks, "되돌림")
        assertEquals(GameBlockText.saveFailed, store.notice)
        assertTrue(store.noticeIsError)

        reply = "forbidden"
        val before = h.count(ServerModeFixtures.TEAM_MINE)
        store.saveGameBlocks(emptyList())
        advanceUntilIdle()
        assertEquals(listOf("chess"), store.gameBlocks)
        assertEquals(GroupManageText.forbidden, store.notice, "권한 거절은 그룹 설정 다른 칸과 같은 글")
        assertEquals(before + 1, h.count(ServerModeFixtures.TEAM_MINE), "역할이 바뀌었을 수 있다 — 다시 읽기")
        assertFalse(store.isSaving(GroupSettingField.GameBlocks))
    }

    /** 축구가 막힌 목록을 읽고 → 다른 게임 하나를 바꿔 저장하고 → 새로 읽는다. 저장에 실린 글과 다시 읽은 막힘을 준다. */
    private suspend fun TestScope.changesAnotherGame(): Pair<List<String>, List<String>> {
        var blocks = """["chess","bump_soccer"]"""
        val (h, store) = make(teamMine = { mine(row("owner", blocks)) }) { r ->
            if (r.rpcName == "team_update") {
                blocks = Regex("\"game_blocks\":(\\[[^]]*])").find(r.bodyText)!!.groupValues[1]
                Reply.Json("""{"status":"ok","team":{"team_id":"g-1","game_blocks":$blocks}}""")
            } else null
        }
        assertEquals(listOf("chess", "bump_soccer"), store.gameBlocks, "읽은 값에서 축구가 빠졌다")
        store.saveGameBlocks(store.gameBlocks + "gomoku" - "chess")
        advanceUntilIdle()
        assertEquals(GameBlockText.saved, store.notice)
        val (_, again) = make(teamMine = { mine(row("owner", blocks)) })
        return h.patches() to again.gameBlocks
    }

    // 없으면: 축구를 안 싣는 앱에서 그룹장이 다른 게임 하나만 바꿔도 맥 · 아이폰에서 막아 둔 축구가 조용히 풀린다.
    @Test
    fun soccerStaysBlockedWhenAnotherGameChanges() = runTest {
        val expected = listOf("""{"game_blocks":["gomoku","bump_soccer"]}""") to listOf("gomoku", "bump_soccer")
        assertEquals(expected, changesAnotherGame(), "개발판")
        likeTheShippedApp { assertEquals(expected, changesAnotherGame(), "내는 앱의 모양") }
    }
}
