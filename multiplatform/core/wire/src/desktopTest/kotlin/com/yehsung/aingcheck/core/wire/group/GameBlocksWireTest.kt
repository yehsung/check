// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §1 · §3-1 · §3-2 · §3-3 · §4-1 — 합성 JSON.
// 〔판 14 · 그룹 게임 잠그기〕 새 칸은 서버 스위치가 켜졌을 때만 온다 — 없으면 막힘 없음(지금과 같은 응답).
package com.yehsung.aingcheck.core.wire.group

import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.GroupList
import com.yehsung.aingcheck.core.wire.models.GroupPatch
import com.yehsung.aingcheck.core.wire.models.GroupPreviewResponse
import com.yehsung.aingcheck.core.wire.models.PublicGroupPage
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.TeamPatchRequest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class GameBlocksWireTest {
    // 없으면: 막힘 합계를 버려 자물쇠가 서지 않거나 · 이름을 가린 그룹(null)을 버려 '외 N' 수가 어긋나거나 · key 없는 줄 하나로 전체가 깨진다.
    @Test
    fun teamMineCarriesBlockedGamesAndPerGroupKeys() {
        val list = decodeWire(
            GroupList.serializer(),
            """{"status":"ok","mode":"group",
               "teams":[{"team_id":"t1","name":"막기 시험 하나","game_blocks":["tetris","gomoku"]},{"team_id":"t2","game_blocks":["all"]},{"team_id":"t3"}],
               "requests_out":[{"request_id":"r1","team_id":"t9","name":"들어갈 그룹","game_blocks":["chess"]}],
               "blocked_games":[{"key":"tetris","team_ids":["t1"],"team_names":["막기 시험 하나"]},
                                {"key":"chess","team_ids":["t1","t2"],"team_names":["둘째 그룹",null]},
                                {"team_ids":["t1"]},
                                {"key":"gomoku","team_ids":["t2"],"team_names":[7]}]}""",
        )
        assertEquals(listOf("tetris", "gomoku"), list.groups[0].gameBlocks)
        assertEquals(listOf("all"), list.groups[1].gameBlocks)
        assertNull(list.groups[2].gameBlocks, "칸 없음 = 막힘 없음")
        assertEquals(listOf("chess"), list.outgoingRequests.single().gameBlocks)
        val blocked = list.blockedGames!!
        assertEquals(listOf("tetris", "chess", "gomoku"), blocked.map { it.key }, "key 없는 줄만 버린다")
        assertEquals(listOf("둘째 그룹", null), blocked[1].teamNames, "가린 이름은 자리를 지킨 null")
        assertEquals(listOf("t1", "t2"), blocked[1].teamIds)
        assertEquals(listOf<String?>(null), blocked[2].teamNames, "글자가 아닌 이름 = null")

        val off = decodeWire(GroupList.serializer(), """{"status":"ok","mode":"group","teams":[{"team_id":"t1"}],"requests_out":[]}""")
        assertNull(off.blockedGames, "스위치 꺼짐 — 칸 없음")
    }

    // 없으면: 가입 전 한 줄(미리보기 · 공개 목록)이 서지 않는다.
    @Test
    fun previewAndPublicListCarryKeys() {
        val preview = decodeWire(GroupPreviewResponse.serializer(), """{"status":"ok","team":{"name":"우리","member_count":3,"game_blocks":["chess","tetris"]}}""")
        assertEquals(listOf("chess", "tetris"), preview.team!!.gameBlocks)
        val page = decodeWire(PublicGroupPage.serializer(), """{"status":"ok","items":[{"team_id":"a","game_blocks":["all"]},{"team_id":"b","game_blocks":"x"}]}""")
        assertEquals(listOf("all"), page.items!![0].gameBlocks)
        assertNull(page.items!![1].gameBlocks, "배열이 아니면 그 칸만 null")
    }

    // 없으면: 스위치 칸을 못 읽어 켜는 날에도 자물쇠가 서지 않는다(또는 다른 칸과 섞여 켜진다).
    @Test
    fun bootstrapFeatureKey() {
        val on = decodeWire(AppBootstrap.serializer(), """{"status":"ok","mode":"group","features":{"team_game_blocks":true}}""")
        assertEquals(true, on.features?.teamGameBlocks)
        assertNull(on.features?.teamChatHide)
        val odd = decodeWire(AppBootstrap.serializer(), """{"status":"ok","mode":"group","features":{"team_game_blocks":"true"}}""")
        assertNull(odd.features?.teamGameBlocks, "참/거짓이 아니면 꺼짐")
    }

    // 없으면: 다 풀기([])가 null 로 빠져 서버가 '안 바꿈'으로 읽거나 · 다른 패치에 game_blocks 가 끼어 스위치가 꺼진 날 invalid 를 받는다.
    @Test
    fun patchBodyKeepsEmptyArrayAndDropsNull() {
        assertEquals("""{"game_blocks":[]}""", sortedBody(GroupPatch.serializer(), GroupPatch(gameBlocks = emptyList())))
        assertEquals("""{"game_blocks":["gomoku","tetris"]}""", sortedBody(GroupPatch.serializer(), GroupPatch(gameBlocks = listOf("gomoku", "tetris"))))
        assertEquals("""{"weekly_goal_hours":40}""", sortedBody(GroupPatch.serializer(), GroupPatch(weeklyGoalHours = 40)))
        assertEquals(
            """{"p_patch":{"game_blocks":["all"]},"p_team_id":"t"}""",
            sortedBody(TeamPatchRequest.serializer(GroupPatch.serializer()), TeamPatchRequest("t", GroupPatch(gameBlocks = listOf("all")))),
        )
        assertEquals("game_blocked", RPCStatus.gameBlocked)
        assertEquals("target_game_blocked", RPCStatus.targetGameBlocked)
    }
}
