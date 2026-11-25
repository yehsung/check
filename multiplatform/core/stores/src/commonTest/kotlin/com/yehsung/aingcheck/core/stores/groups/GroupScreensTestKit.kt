// 계약: server-contract.md §3-2 · §13-6 A·B · §13-7 (g1) · WBS WP-07 시험
// 〔판 10 · WP-07〕 그룹 화면 ① 스토어 시험 공용: 스텁 서버 + 로그인한 문맥 + 그룹 스토어(모드 · 서버 문 변형 · team_mine 줄 · 본문 키 읽기).
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.testkit.mock.PhoneForbiddenCalls
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.test.TestScope
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlin.test.assertEquals

internal object GroupScreensTestKit {
    fun row(
        id: String,
        name: String,
        role: String = "member",
        showWork: Boolean = true,
        invite: String = "null",
        pending: Int = 0,
        unread: Int = 0,
        policy: String = "open",
        visibility: String = "public",
    ): String =
        """{"team_id":"$id","name":"$name","role":"$role","visibility":"$visibility","join_policy":"$policy","admin_managed":false,""" +
            """"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T00:00:00+00:00",""" +
            """"prefs":{"show_work":$showWork,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":$invite,""" +
            """"pending_requests":$pending,"chat_unread":$unread,"invite_by_members":false}"""

    fun mine(rows: List<String>, requestsOut: String = "[]", mode: String = "group"): Reply =
        Reply.Json("""{"status":"ok","mode":"$mode","teams":[${rows.joinToString(",")}],"requests_out":$requestsOut}""")

    fun status(value: String, extra: String = ""): Reply = Reply.Json("""{"status":"$value"$extra}""")

    /** group 서버 문(기본) — [suspended] · [canCreate] 를 바꾼 판. */
    fun groupBootstrap(suspended: Boolean = false, canCreate: Boolean = true, teamsMax: Int = 5): String =
        ServerModeFixtures.appBootstrapGroup
            .replace("\"suspended\":null", if (suspended) "\"suspended\":{\"until\":null,\"reason\":\"시험\"}" else "\"suspended\":null")
            .replace("\"can_create_team\":true", "\"can_create_team\":$canCreate")
            .replace("\"teams_max\":5", "\"teams_max\":$teamsMax")

    /**
     * 하네스 + 그룹 스토어. group 이면 지난 실행의 서버 문 저장본을 심어 로그인 직후부터 group 으로 선다(`app_bootstrap` 도 같은 본문).
     * [route] 가 먼저 답하고, 없으면 하네스 기본(client_release · 기기 등록 · 서버 문 · team_mine 기본).
     */
    suspend fun TestScope.make(
        mode: TestServerMode = TestServerMode.group,
        bootstrap: String? = null,
        teamMine: () -> Reply? = { mine(listOf(row("g-1", "그룹1"))) },
        route: (RecordedRequest) -> Reply? = { null },
    ): Pair<StoreHarness, GroupsStore> {
        val boot = bootstrap ?: if (mode == TestServerMode.group) ServerModeFixtures.appBootstrapGroup else ServerModeFixtures.appBootstrapLegacy
        val h = StoreHarness(this) { r ->
            route(r) ?: when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> if (mode == TestServerMode.group) teamMine() else null
                ServerModeFixtures.APP_BOOTSTRAP -> Reply.Json(boot)
                else -> null
            }
        }
        h.serverMode = mode
        if (mode == TestServerMode.group) {
            h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"${StoreHarness.ME}","bootstrap":$boot}""")
        }
        val store = GroupsStore(h.context, h.storeScope)
        h.signIn()
        return h to store
    }

    fun body(r: RecordedRequest): JsonObject = Json.parseToJsonElement(r.bodyText).jsonObject

    fun StoreHarness.calls(rpc: String): List<RecordedRequest> = storeRequests.filter { it.rpcName == rpc }

    /** 끝 단언: 모르는 요청 0 · 폰 금지 호출 0(두 그물 — 판 9 그물 + group 그물: 옛 팀 RPC 일곱 · 표 직접 GET). */
    fun StoreHarness.assertGroupClean() {
        assertClean()
        assertEquals(emptyList(), PhoneForbiddenCalls.violations(server.requests, TestServerMode.group), "group 모드 금지 호출")
        for (old in listOf("join_team", "create_team", "lookup_team_by_code")) {
            assertEquals(0, server.requests.count { it.rpcName == old }, "group 모의에서 $old 0회")
        }
    }

    /** 새 그룹 RPC(legacy 에서 0회여야 하는 것 — 두 모드 같은 모양인 team_mine 은 뺀다). */
    val newGroupRpcs: Set<String> = setOf(
        "team_preview", "team_public_list", "team_create", "team_join", "team_join_public", "team_request_cancel", "team_set_my_prefs", "report_target",
    )
}
