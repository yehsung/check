// 계약: server-contract.md §3-3 team_league · §3-10 token_usage_board · minigame_board · minigame_alltime_board · minigame_yesterday_winner ·
//       §13-6 A(team_league 두 모드 같은 봉투 — legacy 만 옛 team_weekly_leaderboard 로 접음) · §13-6 H(배열 그대로) (g1) · WBS WP-10 시험
//       (legacy PGRST202 폴백 · group 에서 team_weekly_leaderboard 0회 · legacy 본문 키 정확히 → wire/requests.json 그대로)
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.WireTextRules
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.RankBoardQuery
import com.yehsung.aingcheck.core.wire.models.leagueDisplay
import com.yehsung.aingcheck.core.foundation.platform.Collation
import com.yehsung.aingcheck.testkit.mock.MockRouter
import com.yehsung.aingcheck.testkit.mock.StubResponse
import io.ktor.client.HttpClient
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * 〔판 10 · WP-10〕 순위 망 층: ① 리그 합본 `loadLeague` 의 두 모드 길 ② 토큰 · 미니게임 범위 본문(legacy = 판 9 바이트 · group = 범위 키).
 * 실제로 나간 요청을 MockRouter 로 잰다(망 0).
 */
class RankingsScopedCallsTest {
    private object UnusedTextRules : WireTextRules {
        override fun sanitized(raw: String): String = raw
        override fun hasVisibleContent(text: String): Boolean = text.isNotEmpty()
        override fun statusMessageSanitized(raw: String): String = raw
    }

    private object Lexical : Collation {
        override fun compare(a: String, b: String): Int = a.compareTo(b)
    }

    private fun service(router: MockRouter): SupabaseWorkService {
        val client = HttpClient(router.engine) { SupabaseWorkService.clientConfig(this) }
        return SupabaseWorkService("https://golden.invalid", "anon", client, { SwiftDate(1_796_083_200.0) }, UnusedTextRules) { "ABCDEF12-0000-4000-8000-000000000000" }
    }

    private fun sorted(element: JsonElement): JsonElement = when (element) {
        is JsonObject -> JsonObject(element.entries.sortedBy { it.key }.associateTo(LinkedHashMap()) { it.key to sorted(it.value) })
        is JsonArray -> JsonArray(element.map { sorted(it) })
        else -> element
    }

    private fun body(text: String): String = sorted(SwiftJson.parse(text)).toString()

    private val legacyRows =
        """[{"team_id":"t1","team_name":"옛팀","weekly_goal_hours":40,"total_seconds":7200,"working_count":1,"member_count":2,"center":"seoul","week_start":"2026-11-23"}]"""

    private val envelope = """{"status":"ok","week_start":"2026-11-30","min_visible":3,"rows":[
        {"team_id":"g2","name":"디자인","visible_members":4,"avg_seconds":3600,"total_seconds":14400,"working_count":0,"weekly_goal_hours":20,"is_mine":true,"rank":2},
        {"team_id":"g1","name":"아잉 개발","visible_members":3,"avg_seconds":7200,"total_seconds":21600,"working_count":2,"weekly_goal_hours":40,"is_mine":true,"rank":1},
        {"team_id":"g3","name":"바깥","visible_members":5,"avg_seconds":0,"total_seconds":0,"working_count":0,"weekly_goal_hours":60,"is_mine":false,"rank":3},
        {"team_id":"g4","name":"쉬는 내 그룹","visible_members":3,"avg_seconds":0,"total_seconds":0,"working_count":0,"weekly_goal_hours":30,"is_mine":true,"rank":4}
    ]}"""

    // 없으면: G03 전 서버(team_league 없음)에서 legacy 리그가 통째로 '불러오지 못했어요'가 된다 — 판 9 길로 **한 번** 접혀야 한다(주 인자 그대로).
    @Test
    fun legacyFoldsOnceToTheOldFunctionWhenTeamLeagueIsMissing() = runBlocking<Unit> {
        val router = MockRouter()
            .rpc("team_league", StubResponse.missingFunction("team_league"))
            .rpc("team_weekly_leaderboard", StubResponse.Json(legacyRows))
        val page = assertNotNull(service(router).loadLeague(TOKEN, 2, groupMode = false))
        assertEquals(listOf("team_league", "team_weekly_leaderboard"), router.requests.map { it.rpcName })
        assertEquals("""{"p_week_offset":2}""", body(router.requests[0].bodyText))
        assertEquals("""{"p_week_offset":2}""", body(router.requests[1].bodyText), "옛 길도 같은 주")
        assertEquals(listOf("t1"), page.entries.map { it.id })
        assertEquals(null, page.entries.single().isMine, "옛 줄은 is_mine 이 없다(내 그룹 id 로 가른다)")
        assertTrue(!page.fromLeagueEnvelope)
        // not_enabled 도 legacy 동안은 옛 길(WBS §1-1).
        val disabled = MockRouter()
            .rpc("team_league", StubResponse.Json("""{"status":"not_enabled"}"""))
            .rpc("team_weekly_leaderboard", StubResponse.Json(legacyRows))
        assertNotNull(service(disabled).loadLeague(TOKEN, 0, groupMode = false))
        assertEquals(listOf("team_league", "team_weekly_leaderboard"), disabled.requests.map { it.rpcName })
    }

    // 없으면: 켜는 날 뒤 실행권을 거둔 옛 함수(team_weekly_leaderboard)를 부른다 — group 은 접지 않는다(빈 손 = 실패).
    @Test
    fun groupModeNeverCallsTheOldLeague() = runBlocking<Unit> {
        val missing = MockRouter().rpc("team_league", StubResponse.missingFunction("team_league"))
        assertNull(service(missing).loadLeague(TOKEN, 0, groupMode = true))
        assertEquals(listOf("team_league"), missing.requests.map { it.rpcName })
        val disabled = MockRouter().rpc("team_league", StubResponse.Json("""{"status":"not_enabled"}"""))
        assertNull(service(disabled).loadLeague(TOKEN, 0, groupMode = true))
        assertEquals(0, disabled.requests.count { it.rpcName == "team_weekly_leaderboard" })
        val invalid = MockRouter().rpc("team_league", StubResponse.Json("""{"status":"invalid"}"""))
        assertNull(service(invalid).loadLeague(TOKEN, 0, groupMode = false), "legacy 도 ok 가 아닌 다른 답은 옛 길로 바꿔 묻지 않는다")
        assertEquals(0, invalid.requests.count { it.rpcName == "team_weekly_leaderboard" })
    }

    // 없으면: 서버 순위 · 서버 평균 대신 클라가 총합 ÷ 인원으로 다시 재고, 내 그룹이 하나만 강조되고, 0 합계인 내 그룹 줄이 사라진다.
    @Test
    fun envelopeMapsServerRankAverageAndManyMineRows() = runBlocking<Unit> {
        val router = MockRouter().rpc("team_league", StubResponse.Json(envelope))
        val page = assertNotNull(service(router).loadLeague(TOKEN, 9, groupMode = true))
        assertEquals("""{"p_week_offset":6}""", body(router.requests.single().bodyText), "주 인자는 0~6 으로 접어 보낸다")
        assertEquals("2026-11-30", page.serverWeekStart)
        assertEquals(3L, page.minVisible)
        assertTrue(page.fromLeagueEnvelope)
        val g2 = page.entries.first { it.id == "g2" }
        assertEquals(3600L, g2.averageSeconds, "서버 avg_seconds(총합 14400 ÷ 4 = 3600 과 우연히 같지 않게 아래 g1 로 다시 본다)")
        val g1 = page.entries.first { it.id == "g1" }
        assertEquals(7200L, g1.averageSeconds)
        assertEquals(3L, g1.memberCount, "인원 = visible_members")
        assertEquals(null, g1.center, "센터 칸 없음")
        val display = page.entries.leagueDisplay(emptySet(), Lexical)
        assertEquals(listOf("g1", "g2", "g4"), display.entries.map { it.id }, "서버 순위 순 · 0 합계 바깥 줄은 숨기고 0 합계 내 줄은 남긴다")
        assertEquals(listOf(true, true, true), display.entries.map { it.isMine(emptySet()) }, "is_mine 여러 줄")
        assertEquals(false, display.myTeamMissing, "개인(내 그룹 id 없음)이면 '우리 그룹이 없었어요'를 말하지 않는다")
    }

    // 없으면: legacy 본문에 null 범위 키가 실려 판 9 서버가 함수를 못 고르거나(PGRST202) 골든 wire/requests.json 이 빨개진다.
    @Test
    fun legacyBoardBodiesAreByteForByteVersion9() = runBlocking<Unit> {
        val router = MockRouter()
            .rpc("token_usage_board", StubResponse.Json("[]"))
            .rpc("minigame_board", StubResponse.Json("[]"))
            .rpc("minigame_yesterday_winner", StubResponse.Json("[]"))
            .rpc("minigame_alltime_board", StubResponse.Json("[]"))
        val s = service(router)
        s.fetchTokenBoard(TOKEN, "2026-11")
        s.fetchTokenBoard(TOKEN, "2026-11", RankBoardQuery.legacy)
        s.fetchMiniGameBoard(TOKEN, "flappy")
        s.fetchMiniGameBoard(TOKEN, "flappy", "2026-11-25", RankBoardQuery.legacy)
        s.fetchMiniGameYesterdayWinner(TOKEN, "flappy")
        s.fetchMiniGameYesterdayWinner(TOKEN, "flappy", RankBoardQuery.legacy)
        s.fetchMiniGameAllTimeBoard(TOKEN, "crossy")
        s.fetchMiniGameAllTimeBoard(TOKEN, "crossy", RankBoardQuery.legacy)
        assertEquals(
            listOf(
                """{"p_month":"2026-11"}""", """{"p_month":"2026-11"}""",
                """{"p_game":"flappy"}""", """{"p_day":"2026-11-25","p_game":"flappy"}""",
                """{"p_game":"flappy"}""", """{"p_game":"flappy"}""",
                """{"p_game":"crossy"}""", """{"p_game":"crossy"}""",
            ),
            router.requests.map { body(it.bodyText) },
        )
        // 글자 그대로도(정렬 전) 판 9 와 같다 — 키 순서까지.
        assertEquals("""{"p_month":"2026-11"}""", router.requests[0].bodyText)
        assertEquals("""{"p_game":"flappy","p_day":"2026-11-25"}""", router.requests[3].bodyText)
    }

    // 없으면: group 의 [전체] · [내 그룹] · 고른 그룹이 서버에 닿지 않는다(범위 키 빠짐) — 또는 global 에 그룹 id 가 섞인다.
    @Test
    fun groupBoardBodiesCarryScopeKeysOnlyWhenSet() = runBlocking<Unit> {
        val router = MockRouter()
            .rpc("token_usage_board", StubResponse.Json("[]"))
            .rpc("minigame_board", StubResponse.Json("[]"))
            .rpc("minigame_yesterday_winner", StubResponse.Json("[]"))
            .rpc("minigame_alltime_board", StubResponse.Json("[]"))
        val s = service(router)
        s.fetchTokenBoard(TOKEN, "2026-12", RankBoardQuery.group())
        s.fetchTokenBoard(TOKEN, "2026-12", RankBoardQuery.group("G-1"))
        s.fetchTokenBoard(TOKEN, "2026-12", RankBoardQuery.global)
        s.fetchTokenBoard(TOKEN, "2026-12", RankBoardQuery("global", "g-1"))
        s.fetchMiniGameBoard(TOKEN, "flappy", null, RankBoardQuery.group("g-1"))
        s.fetchMiniGameYesterdayWinner(TOKEN, "flappy", RankBoardQuery.global)
        s.fetchMiniGameAllTimeBoard(TOKEN, "crossy", RankBoardQuery.group())
        assertEquals(
            listOf(
                """{"p_month":"2026-12","p_scope":"group"}""",
                """{"p_month":"2026-12","p_scope":"group","p_team_id":"g-1"}""",
                """{"p_month":"2026-12","p_scope":"global"}""",
                """{"p_month":"2026-12","p_scope":"global"}""",
                """{"p_game":"flappy","p_scope":"group","p_team_id":"g-1"}""",
                """{"p_game":"flappy","p_scope":"global"}""",
                """{"p_game":"crossy","p_scope":"group"}""",
            ),
            router.requests.map { body(it.bodyText) },
        )
    }

    private companion object {
        const val TOKEN = "tok"
    }
}
