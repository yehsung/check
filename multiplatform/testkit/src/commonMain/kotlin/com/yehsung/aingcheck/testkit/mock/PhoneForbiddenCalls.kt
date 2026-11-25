// 원본: Sources/CheckMobileKit/Demo/MobileStubURLProtocol.swift:178-215 (MobileForbiddenCalls) @ a63fea2
// 폰(Android)이 **절대 부르면 안 되는** 서버 호출. 스토어 시나리오 시험 끝에 위반 `[]` 을 단언한다(W2-b ①).
// 〔판 10 · WP-03〕 group 모드 그물 — 계약: server-contract.md §0-5 ② · §4 · §6-3 S7 · §13-6 A (g1) · WBS §1-1 · WP-03.
package com.yehsung.aingcheck.testkit.mock

object PhoneForbiddenCalls {
    /**
     * 이름만으로 금지인 RPC 8개(두 모드 모두). 옛 팀 RPC(`join_team` · `create_team` …)는 여기 없다 — legacy 동안 판 9 길로 산다(§13-6 A).
     * group 모드 모의에서는 [groupModeForbiddenRpcs] 가 막는다.
     */
    val forbiddenRpcs: Set<String> = setOf(
        "take_pokes", "work_tick", "close_abandoned_work_sessions", "ultra_wallet_sync", "buy_ultra",
        "poke_user", "ultra_poke_user", "away_sync",
    )

    /** GET 말고는 금지인 표 7개(근무·기기 상태·토큰 원장·AI 리밋 원장 — 올리는 쪽은 맥·Windows). */
    val readOnlyTables: Set<String> = setOf(
        "work_sessions", "work_statuses", "work_status_devices",
        "token_usage_device_monthly", "token_usage_device_daily", "token_usage_monthly",
        "ai_limits",
    )

    /** profiles 쓰기 본문에 실리면 금지인 칸 3개(맥 빌드·집중 모드 — 집중은 group 에서도 `set_focus_mode` RPC 만). */
    val forbiddenProfileColumns: List<String> = listOf("app_build", "app_version", "focus_mode")

    /**
     * 〔판 10〕 group 모드에서 금지인 옛 RPC 일곱(켜는 날 S7 이 실행권을 거둔다 — 부르면 42501). **legacy 모의에서는 허용**(판 9 길, §13-6 A):
     * 가입 · 지금 탭 합류 카드가 `join_team` · `lookup_team_by_code` · `create_team` 을, 목표 연필이 `set_team_weekly_goal` 을 부른다.
     * (`work_tick` 은 폰이 두 모드 모두 부르지 않는다 — [forbiddenRpcs] 에도 있다.)
     */
    val groupModeForbiddenRpcs: Set<String> = setOf(
        "create_team", "join_team", "lookup_team_by_code", "my_team_invite_code", "set_team_weekly_goal", "team_weekly_leaderboard", "work_tick",
    )

    /**
     * 〔판 10〕 group 모드에서 직접 GET 이 금지인 표(§4 — teams 직접 select 회수 · memberships 본인 행만 · 새 표는 정책 0, RPC 만).
     * `memberships?select=…teams(...)` 끼워 읽기도 이 줄에 걸린다. 대화방 표는 [groupModeForbiddenTablePrefixes].
     */
    val groupModeForbiddenTables: Set<String> = setOf("teams", "memberships", "team_join_requests", "app_config", "duel_quick_phrases")

    /** 〔판 10〕 group 모드에서 직접 GET 이 금지인 표 머리(`team_chat_messages` · `team_chat_reads`). */
    val groupModeForbiddenTablePrefixes: List<String> = listOf("team_chat_")

    /**
     * 위반이면 사람이 읽는 한 줄, 아니면 null. [mode] 가 group 이면 group 그물(옛 RPC 일곱 · 표 직접 GET · `work_*` 의 `team_id=eq.` GET)도 본다.
     * legacy(기본)는 판 9 와 같은 그물이다.
     */
    fun violation(request: RecordedRequest, mode: TestServerMode = TestServerMode.legacy): String? {
        val group = mode == TestServerMode.group
        request.rpcName?.let { rpc ->
            if (rpc in forbiddenRpcs) return "${request.method} rpc/$rpc"
            if (group && rpc in groupModeForbiddenRpcs) return "${request.method} rpc/$rpc (group 모드 — 옛 팀 RPC)"
            return null
        }
        val restPrefix = "/rest/v1/"
        if (!request.path.startsWith(restPrefix)) return null
        val table = request.path.removePrefix(restPrefix).substringBefore('/')
        val isRead = request.method.equals("GET", ignoreCase = true)
        if (table in readOnlyTables && !isRead) return "${request.method} $table"
        if (table == "profiles" && !isRead) {
            for (column in forbiddenProfileColumns) {
                if (request.bodyText.contains("\"$column\"")) return "${request.method} profiles.$column"
            }
        }
        if (group && isRead) {
            if (table in groupModeForbiddenTables || groupModeForbiddenTablePrefixes.any { table.startsWith(it) }) {
                return "GET $table (group 모드 — 표 직접 읽기)"
            }
            if (table.startsWith("work_") && request.query.any { (k, v) -> k == "team_id" && v.startsWith("eq.") }) {
                return "GET $table?team_id=eq. (group 모드 — 남의 근무는 RPC 로만)"
            }
        }
        return null
    }

    fun violations(requests: List<RecordedRequest>, mode: TestServerMode = TestServerMode.legacy): List<String> =
        requests.mapNotNull { violation(it, mode) }

    /** 〔판 10〕 판 머리글 이름(계약 server-contract.md §0-3). */
    const val clientHeaderName: String = "x-aing-client"

    /**
     * 〔판 10〕 머리글을 켠 하네스에서 `/rest/v1/`(표 · RPC) 요청인데 `x-aing-client` 가 없거나 [expected] 와 다른 것(사람이 읽는 줄). 켜는 날 문지기는
     * 머리글 없는 비브라우저 요청을 기본으로 막는다(§7-3 A) — 한 경로라도 빠지면 그 기능이 그날 멈춘다. `assertClean` 끝에 `[]` 를 단언한다.
     */
    fun missingClientHeader(requests: List<RecordedRequest>, expected: String): List<String> = requests.mapNotNull { r ->
        if (!r.path.startsWith("/rest/v1/")) return@mapNotNull null
        val value = r.headers.entries.firstOrNull { it.key.equals(clientHeaderName, ignoreCase = true) }?.value?.firstOrNull()
        if (value == expected) null else "${r.method} ${r.path} ($clientHeaderName=${value ?: "없음"})"
    }
}
