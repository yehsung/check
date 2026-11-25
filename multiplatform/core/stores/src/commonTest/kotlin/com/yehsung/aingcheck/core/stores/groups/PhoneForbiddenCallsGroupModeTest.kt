// 계약: server-contract.md §0-5 ② · §4 · §6-3 S7 · §13-6 A · checkcore-group-layer.md §1-3 (g1) · WBS §1-1 · WP-03
// 〔판 10 · WP-03〕 금지 호출 그물의 group 모드 몫: 옛 팀 RPC 일곱 · 표 직접 GET(teams · memberships · team_join_requests · team_chat_* ·
// app_config · duel_quick_phrases) · work_* 의 team_id=eq. GET 은 group 모의에서만 금지, legacy 모의에서는 판 9 길이라 허용. profiles focus_mode 쓰기는 두 모드 금지.
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.testkit.mock.PhoneForbiddenCalls
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

class PhoneForbiddenCallsGroupModeTest {
    private fun rpc(name: String) = RecordedRequest("POST", "/rest/v1/rpc/$name", emptyList(), emptyMap(), "{}")
    private fun get(table: String, vararg query: Pair<String, String>) = RecordedRequest("GET", "/rest/v1/$table", query.toList(), emptyMap(), "")
    private fun patch(table: String, body: String) = RecordedRequest("PATCH", "/rest/v1/$table", emptyList(), emptyMap(), body)

    private val group = TestServerMode.group
    private val legacy = TestServerMode.legacy

    @Test
    fun oldTeamRpcsAreForbiddenOnlyInGroupMode() {
        for (name in listOf("create_team", "join_team", "lookup_team_by_code", "my_team_invite_code", "set_team_weekly_goal", "team_weekly_leaderboard")) {
            assertNotNull(PhoneForbiddenCalls.violation(rpc(name), group), "$name: group 에서 금지(S7 실행권 회수)")
            assertNull(PhoneForbiddenCalls.violation(rpc(name), legacy), "$name: legacy 는 판 9 길(§13-6 A)")
            assertNull(PhoneForbiddenCalls.violation(rpc(name)), "$name: 기본(legacy) 그물")
        }
        // work_tick 은 폰이 두 모드 모두 부르지 않는다.
        assertNotNull(PhoneForbiddenCalls.violation(rpc("work_tick"), legacy))
        assertNotNull(PhoneForbiddenCalls.violation(rpc("work_tick"), group))
        // 새 RPC 는 group 에서도 그물 밖.
        for (name in listOf("team_mine", "team_status_board", "my_work_state", "team_league", "team_chat_page", "app_bootstrap", "duel_quick_phrases")) {
            assertNull(PhoneForbiddenCalls.violation(rpc(name), group), name)
        }
    }

    @Test
    fun directTableReadsAreForbiddenOnlyInGroupMode() {
        val reads = listOf(
            get("teams", "select" to "name"),
            get("memberships", "select" to "team_id,role,teams(name,weekly_goal_hours)", "user_id" to "eq.u"),
            get("team_join_requests"),
            get("team_chat_messages", "team_id" to "eq.t"),
            get("team_chat_reads"),
            get("app_config"),
            get("duel_quick_phrases"),
        )
        for (r in reads) {
            assertNotNull(PhoneForbiddenCalls.violation(r, group), "${r.path}: group 에서 직접 GET 금지(§4)")
            assertNull(PhoneForbiddenCalls.violation(r, legacy), "${r.path}: legacy 는 허용")
        }
        // 본인 행 읽기(profiles) · 표 밖 길(auth · storage)은 그물 밖.
        assertNull(PhoneForbiddenCalls.violation(get("profiles", "id" to "eq.u"), group))
        assertNull(PhoneForbiddenCalls.violation(RecordedRequest("GET", "/storage/v1/object/avatars/u.jpg", emptyList(), emptyMap(), ""), group))
    }

    @Test
    fun workTablesByTeamAreForbiddenInGroupModeButOwnRowsAreNot() {
        for (table in listOf("work_statuses", "work_sessions", "work_status_devices")) {
            val byTeam = get(table, "select" to "*", "team_id" to "eq.team-1")
            assertNotNull(PhoneForbiddenCalls.violation(byTeam, group), "$table?team_id=eq.: group 에서 금지(남의 근무는 RPC 로만)")
            assertNull(PhoneForbiddenCalls.violation(byTeam, legacy), "$table?team_id=eq.: legacy 판 9 지금 탭 현황")
            assertNull(PhoneForbiddenCalls.violation(get(table, "user_id" to "eq.u"), group), "$table 본인 행")
        }
        // 근무 표 쓰기는 두 모드 금지 그대로.
        assertNotNull(PhoneForbiddenCalls.violation(patch("work_sessions", "{}"), legacy))
    }

    @Test
    fun profilesFocusModeWriteStaysForbiddenInBothModes() {
        val focus = patch("profiles", """{"focus_mode":true}""")
        assertNotNull(PhoneForbiddenCalls.violation(focus, legacy))
        assertNotNull(PhoneForbiddenCalls.violation(focus, group))
        assertNull(PhoneForbiddenCalls.violation(patch("profiles", """{"avatar_url":"x"}"""), group))
    }

    @Test
    fun violationsListUsesTheMode() {
        val requests = listOf(rpc("join_team"), get("memberships"), rpc("team_mine"))
        assertEquals(emptyList(), PhoneForbiddenCalls.violations(requests))
        assertEquals(2, PhoneForbiddenCalls.violations(requests, group).size)
    }
}
