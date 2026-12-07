// 계약: server-contract.md §3-3 team_league · team_person_ranking · §3-10 · §3-11 report_target('team_name') · §13-6 A · §13-6 H · §13-7 (g1)
//       · WBS WP-10 시험(legacy PGRST202 폴백 · group 에서 team_weekly_leaderboard 0회 · is_mine 여러 줄 · 사람별 rows:[] 두 문구 · need_opt_in 카드 ·
//       legacy 본문 키 정확히) · layout-B.md(순위 탭 그룹 칩 = 지금 탭과 함께)
package com.yehsung.aingcheck.core.stores.rankings

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.stores.messages.NaturalKoNameCollation
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class RankingsGroupModeTest {
    /** 내 그룹 둘: team-1(공개 · 9/1 들어옴) · team-2(비공개 · 9/15 들어옴 — 데모 '이번 주' 9/14 주 안). 처음 든 그룹 = team-1. */
    private val teamMine = """{"status":"ok","mode":"group","requests_out":[],"teams":[
        {"team_id":"team-1","name":"아잉 데모팀","role":"member","visibility":"public","join_policy":"open","member_count":3,"weekly_goal_hours":40,
         "joined_at":"2026-09-01T00:00:00+00:00","prefs":{"show_work":true}},
        {"team_id":"team-2","name":"비밀 스터디","role":"owner","visibility":"private","join_policy":"approval","member_count":2,"weekly_goal_hours":20,
         "joined_at":"2026-09-15T01:00:00+00:00","prefs":{"show_work":true}}
    ]}"""

    /** 서버 순위 순서가 응답 차례와 다르다(클라가 서버 순위로 줄을 세우는지). */
    private val league = """{"status":"ok","week_start":"2026-09-14","min_visible":3,"rows":[
        {"team_id":"team-1","name":"아잉 데모팀","visible_members":3,"avg_seconds":0,"total_seconds":0,"working_count":0,"weekly_goal_hours":40,"is_mine":true,"rank":3},
        {"team_id":"g-zero","name":"쉬는 그룹","visible_members":4,"avg_seconds":0,"total_seconds":0,"working_count":0,"weekly_goal_hours":40,"is_mine":false,"rank":4},
        {"team_id":"team-2","name":"비밀 스터디","visible_members":2,"avg_seconds":5400,"total_seconds":10800,"working_count":1,"weekly_goal_hours":20,"is_mine":true,"rank":2},
        {"team_id":"g-out","name":"바깥 그룹","visible_members":5,"avg_seconds":9000,"total_seconds":45000,"working_count":2,"weekly_goal_hours":40,"is_mine":false,"rank":1}
    ]}"""

    private fun rank(tokenGlobal: Boolean, miniGameGlobal: Boolean = true, duelGlobal: Boolean = false) =
        """{"token":{"group":true,"global":$tokenGlobal},"minigame":{"group":true,"global":$miniGameGlobal},"duel":{"group":true,"global":$duelGlobal}}"""

    private fun tokenRow(user: String, name: String, total: Long): String =
        """{"user_id":"$user","display_name":"$name","avatar_url":null,"claude_input":$total,"claude_output":0,"claude_cache_read":0,""" +
            """"claude_cache_creation":0,"codex_input":0,"codex_output":0,"total":$total,"today_total":0,"today_date":"2026-09-17","codex_effective":0}"""

    private fun person(id: String, name: String, seconds: Long, rank: Long) =
        """{"person":{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null},"week_seconds":$seconds,"rank":$rank}"""

    private fun sorted(element: JsonElement): JsonElement = when (element) {
        is JsonObject -> JsonObject(element.entries.sortedBy { it.key }.associateTo(LinkedHashMap()) { it.key to sorted(it.value) })
        is JsonArray -> JsonArray(element.map { sorted(it) })
        else -> element
    }

    private fun body(r: RecordedRequest): String = sorted(SwiftJson.parse(r.bodyText)).toString()

    private fun StoreHarness.bodies(rpc: String): List<String> = storeRequests.filter { it.rpcName == rpc }.map(::body)

    private suspend fun TestScope.make(mode: TestServerMode, route: (RecordedRequest) -> Reply?): Pair<StoreHarness, RankingsStore> {
        val h = StoreHarness(this) { r ->
            route(r) ?: when {
                mode == TestServerMode.group && r.rpcName == "team_mine" -> Reply.Json(teamMine)
                else -> null
            }
        }
        h.serverMode = mode
        h.signIn()
        return h to RankingsStore(h.context, h.storeScope, NaturalKoNameCollation)
    }

    // 없으면: group 에서 옛 team_weekly_leaderboard(S7 회수)를 부르거나, 서버 순위 대신 평균을 다시 재거나, 내 그룹이 하나만 강조된다.
    @Test
    fun groupLeagueUsesTeamLeagueOnlyAndMarksEveryMineRow() = runTest {
        var tokenGlobal = false
        val (h, store) = make(TestServerMode.group) { r ->
            when (r.rpcName) {
                "team_league" -> Reply.Json(league)
                "my_account" -> Reply.Json("""{"status":"ok","user_id":"${StoreHarness.ME}","rank":${rank(tokenGlobal)}}""")
                else -> null
            }
        }
        store.tabDidAppear()
        advanceUntilIdle()
        assertEquals(1, h.count("team_league"))
        assertEquals(0, h.count("team_weekly_leaderboard"), "group 은 옛 리그 함수를 부르지 않는다")
        assertEquals(listOf("{}"), h.bodies("team_league"), "〔WP-20 골든〕 이번 주(0)는 키를 뺀다 — 서버 기본값 0 · Swift 공용 층과 같은 바이트")
        val rows = store.leagueDisplay
        assertEquals(listOf("g-out", "team-2", "team-1"), rows.map { it.id }, "서버 순위 순 · 0 합계 바깥 줄 숨김 · 0 합계 내 줄 남김")
        assertEquals(listOf(1, 2, 3), rows.mapIndexed { i, e -> store.leagueDisplayRank(i, e) })
        assertEquals(listOf(false, true, true), rows.map { store.isMine(it) }, "내 그룹 둘 다 강조")
        assertEquals(listOf(false, true, false), rows.map { store.isPrivateOurs(it) }, "비공개 내 그룹 = 우리만 봐요")
        assertEquals(listOf(true, false, false), rows.map { store.canReport(it) }, "신고 깃발은 바깥 줄에만")
        assertEquals(9000L, rows[0].averageSeconds, "평균은 서버 avg_seconds")
        assertEquals(RankingsText.leagueMultiGroupNote, store.leagueHeaderNote)
        assertTrue(store.showsScopePicker)
        assertEquals(RankingsScope.all, store.currentScope, "리그는 처음에 전체(그룹 리그)")
        assertEquals(1, h.count("my_account"), "전체 순위 문이 열리면 내 스위치를 한 번 읽는다")
        assertEquals("그룹 리그", RankingsText.segmentTitle(RankingsBoard.league, group = store.groupsOpen))
        h.assertClean()
    }

    // 없으면: 판 9 서버(team_league 없음)에서 legacy 리그가 죽거나, legacy 에 범위 키 · my_account 가 새어 판 9 와 다른 호출이 나간다.
    @Test
    fun legacyFoldsOnceToOldLeagueAndKeepsVersion9Bodies() = runTest {
        val (h, store) = make(TestServerMode.legacy) { r ->
            when (r.rpcName) {
                "team_league" -> Reply.missingFunction
                "team_weekly_leaderboard" -> Reply.Json(
                    """[{"team_id":"team-1","team_name":"아잉 데모팀","weekly_goal_hours":40,"total_seconds":3600,"working_count":0,"member_count":3,"center":"seoul"}]""",
                )
                "token_usage_board", "minigame_board", "minigame_yesterday_winner", "minigame_alltime_board" -> Reply.Json("[]")
                else -> if (r.path == "/rest/v1/profiles" && r.method == "GET") Reply.Json("""[{"token_usage_public":true}]""") else null
            }
        }
        store.tabDidAppear()
        advanceUntilIdle()
        assertEquals(listOf("rpc/team_league", "rpc/team_weekly_leaderboard"), h.paths())
        assertEquals(listOf("team-1"), store.leagueDisplay.map { it.id })
        assertTrue(store.isMine(store.leagueDisplay.single()), "옛 줄은 내 그룹 id 로 가른다")
        assertFalse(store.showsScopePicker)
        assertFalse(store.showsGroupChips)
        assertNull(store.leagueHeaderNote)
        assertFalse(store.canReport(store.leagueDisplay.single()))
        store.selectScope(RankingsScope.group)
        assertFalse(store.showsPeople, "legacy 는 사람별 순위가 없다")
        store.select(RankingsBoard.tokens)
        advanceUntilIdle()
        store.select(RankingsBoard.minigame)
        advanceUntilIdle()
        store.select(com.yehsung.aingcheck.core.wire.models.MiniGameBoardScope.allTime)
        advanceUntilIdle()
        assertEquals(listOf("""{"p_month":"2026-09"}"""), h.bodies("token_usage_board"))
        assertEquals(listOf("""{"p_game":"timing_bar"}"""), h.bodies("minigame_board"))
        assertEquals(listOf("""{"p_game":"timing_bar"}"""), h.bodies("minigame_yesterday_winner"))
        assertEquals(listOf("""{"p_game":"timing_bar"}"""), h.bodies("minigame_alltime_board"))
        assertEquals(0, h.count("my_account"), "legacy 는 스위치를 읽지 않는다")
        assertNull(store.miniGamePrizeNote)
        assertTrue(store.showsMiniGameQuorum)
        h.assertClean()
    }

    // 없으면: 사람별 빈 표가 '들어오기 전 주'와 '기록 없음'을 가르지 못하고, 순위 칩이 지금 탭 고른 그룹과 따로 논다.
    @Test
    fun peopleRankingFollowsSelectedGroupAndExplainsEmptyWeeks() = runTest {
        val (h, store) = make(TestServerMode.group) { r ->
            when (r.rpcName) {
                "team_league" -> Reply.Json(league)
                "my_account" -> Reply.Json("""{"status":"ok","rank":${rank(false)}}""")
                "team_person_ranking" -> {
                    val b = r.bodyText
                    if (b.contains("team-2") && !b.contains("p_week_offset")) {
                        Reply.Json("""{"status":"ok","week_start":"2026-09-14","rows":[${person("u-b", "둘째", 3600, 2)},${person(StoreHarness.ME, "나", 7200, 1)}]}""")
                    } else {
                        Reply.Json("""{"status":"ok","week_start":"2026-09-14","rows":[]}""")
                    }
                }
                else -> null
            }
        }
        store.tabDidAppear()
        advanceUntilIdle()
        assertEquals("team-1", store.selectedGroupID, "처음 든 그룹")
        store.selectScope(RankingsScope.group)
        assertTrue(store.showsPeople)
        assertTrue(store.showsGroupChips)
        assertFalse(store.groupChipsIncludeAll, "리그 사람별 칩에는 '모든 그룹'이 없다")
        advanceUntilIdle()
        assertEquals(listOf("""{"p_team_id":"team-1"}"""), h.bodies("team_person_ranking"))
        assertEquals(RankingsText.peopleEmpty, store.people.emptyText(store.peopleGroup?.joinedAt), "rows:[] + 들어온 뒤 주 = 기록 없음")

        store.selectChip("team-2")
        assertEquals("team-2", h.session.profile?.selectedGroupID, "순위 칩이 지금 탭과 같은 고른 그룹을 바꾼다")
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"team-2"}""", h.bodies("team_person_ranking").last())
        assertEquals(listOf(StoreHarness.ME, "u-b"), store.people.ordered.map { it.person.userId }, "서버 순위 순")
        assertEquals(listOf(1, 2), store.people.ordered.mapIndexed { i, row -> store.people.displayRank(i, row) })

        store.stepPeopleWeek(-1)
        assertEquals(emptyList(), store.people.rows, "주를 옮기는 순간 줄을 비운다")
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"team-2","p_week_offset":1}""", h.bodies("team_person_ranking").last())
        assertEquals(RankingsText.peopleBeforeJoin, store.people.emptyText(store.peopleGroup?.joinedAt), "들어온 주(9/14 주)보다 앞선 주")

        store.selectChip("team-1")
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"team-1","p_week_offset":1}""", h.bodies("team_person_ranking").last())
        assertEquals(RankingsText.peopleEmpty, store.people.emptyText(store.peopleGroup?.joinedAt))

        // 리그로 돌아가면 그룹 리그(사람별 요청 없음).
        val before = h.count("team_person_ranking")
        store.selectScope(RankingsScope.all)
        advanceUntilIdle()
        assertFalse(store.showsPeople)
        assertEquals(before, h.count("team_person_ranking"))
        h.assertClean()
    }

    // 없으면: 전체 순위를 안 켠 사람에게 빈 표('아직 없어요')만 보이고 켜는 길이 없다 — 또는 켜기가 PATCH 로 새 칸을 쓴다.
    @Test
    fun globalScopeNeedsOptInThenOptsInAndReloads() = runTest {
        var tokenGlobal = false
        val (h, store) = make(TestServerMode.group) { r ->
            when (r.rpcName) {
                "team_league" -> Reply.Json(league)
                "my_account" -> Reply.Json("""{"status":"ok","rank":${rank(tokenGlobal)}}""")
                "set_rank_visibility" -> {
                    tokenGlobal = true
                    Reply.Json("""{"status":"ok","rank":${rank(true)}}""")
                }
                "token_usage_board", "minigame_board", "minigame_yesterday_winner" -> Reply.Json("[]")
                else -> if (r.path == "/rest/v1/profiles" && r.method == "GET") Reply.Json("""[{"token_usage_public":true}]""") else null
            }
        }
        store.tabDidAppear()
        advanceUntilIdle()
        store.select(RankingsBoard.tokens)
        advanceUntilIdle()
        assertEquals(RankingsScope.group, store.currentScope, "토큰은 처음에 내 그룹(내 모든 그룹)")
        assertTrue(store.groupChipsIncludeAll)
        assertNull(store.selectedChipGroupID, "'모든 그룹' 칩")
        assertEquals(listOf("""{"p_month":"2026-09","p_scope":"group"}"""), h.bodies("token_usage_board"), "내 모든 그룹 = p_team_id 없음(A-11)")

        store.selectChip("team-2")
        advanceUntilIdle()
        assertEquals("""{"p_month":"2026-09","p_scope":"group","p_team_id":"team-2"}""", h.bodies("token_usage_board").last())
        assertEquals("team-2", store.selectedChipGroupID)
        store.selectChip(null)
        advanceUntilIdle()
        assertEquals("""{"p_month":"2026-09","p_scope":"group"}""", h.bodies("token_usage_board").last())

        val asked = h.count("token_usage_board")
        store.selectScope(RankingsScope.all)
        advanceUntilIdle()
        assertTrue(store.showsOptInCard, "전체 + 내 스위치 꺼짐 = 켜기 안내")
        assertEquals(asked, h.count("token_usage_board"), "안 켰으면 빈 배열뿐이라 묻지 않는다")

        store.optInGlobal()
        advanceUntilIdle()
        assertEquals(listOf("""{"p_board":"token","p_on":true,"p_scope":"global"}"""), h.bodies("set_rank_visibility"))
        assertFalse(store.showsOptInCard)
        assertEquals("""{"p_month":"2026-09","p_scope":"global"}""", h.bodies("token_usage_board").last(), "켠 뒤 전체로 다시 읽는다")
        assertEquals(0, h.storeRequests.count { it.method == "PATCH" }, "전체 스위치는 PATCH 가 아니다")

        // 미니게임: 처음 내 그룹 — 상금 글자는 '켠 사람끼리', 정족수 줄은 전체 표에서만.
        store.select(RankingsBoard.minigame)
        advanceUntilIdle()
        assertEquals(RankingsText.prizeAmongGlobal, store.miniGamePrizeNote)
        assertFalse(store.showsMiniGameQuorum)
        assertEquals("어제 1등 · 내 그룹", store.yesterdayChampionTitle, "[내 그룹] 의 어제 1등은 그 범위 1등이다(상금 1등이라고 말하지 않는다)")
        assertEquals("""{"p_game":"timing_bar","p_scope":"group"}""", h.bodies("minigame_board").last())
        store.selectScope(RankingsScope.all)
        advanceUntilIdle()
        assertFalse(store.showsOptInCard, "미니게임 전체는 이미 켰다")
        assertTrue(store.showsMiniGameQuorum)
        assertEquals("어제 1등 · 전체 순위를 켠 사람끼리", store.yesterdayChampionTitle, "[전체] 의 어제 1등 = 상금 1등(⚑1)")
        assertEquals("""{"p_game":"timing_bar","p_scope":"global"}""", h.bodies("minigame_board").last())
        assertEquals("""{"p_game":"timing_bar","p_scope":"global"}""", h.bodies("minigame_yesterday_winner").last())
        store.select(MiniGameKind.flappy)
        advanceUntilIdle()
        assertEquals("""{"p_game":"flappy","p_scope":"global"}""", h.bodies("minigame_board").last())
        h.assertClean()
    }

    // 없으면: 리그 줄 메뉴의 신고가 report_content(메시지)로 가거나 키 집합이 틀려 함수가 안 골라진다.
    @Test
    fun reportGroupNameSendsTeamNameTarget() = runTest {
        val (h, store) = make(TestServerMode.group) { r ->
            when (r.rpcName) {
                "team_league" -> Reply.Json(league)
                "my_account" -> Reply.Json("""{"status":"ok","rank":${rank(false)}}""")
                "report_target" -> Reply.Json("""{"status":"ok","report_id":"r1"}""")
                else -> null
            }
        }
        store.tabDidAppear()
        advanceUntilIdle()
        assertTrue(store.reportGroupName("g-out", ContentReportReason.inappropriate, "숨은 글"))
        advanceUntilIdle()
        assertEquals(listOf("""{"p_kind":"team_name","p_reason":"inappropriate","p_team_id":"g-out"}"""), h.bodies("report_target"))
        assertEquals("신고를 받았어요 · 운영자가 확인해요", store.leagueNotice)
        assertFalse(store.leagueNoticeIsError)
        // 〔다듬기 3〕 '기타'면 직접 적기 · 200자 넘침은 보내지 않는다.
        assertFalse(store.reportGroupName("g-out", ContentReportReason.other, "가".repeat(201)))
        assertEquals(1, h.bodies("report_target").size)
        assertEquals("자세한 내용은 200자까지예요", store.leagueNotice)
        assertTrue(store.reportGroupName("g-out", ContentReportReason.other, "광고예요"))
        val last = kotlinx.serialization.json.Json.parseToJsonElement(h.bodies("report_target").last()) as JsonObject
        assertEquals(
            mapOf("p_kind" to "team_name", "p_team_id" to "g-out", "p_reason" to "other", "p_detail" to "광고예요"),
            last.mapValues { (it.value as kotlinx.serialization.json.JsonPrimitive).content },
        )
        h.assertClean()
    }

    // 없으면: 운영자가 가린 바깥 그룹 이름(서버 name:null)이 빈 줄 · 빈 신고 대화상자로 그려진다.
    @Test
    fun hiddenOutsideGroupNameIsLabelledAndNotReportable() = runTest {
        val hidden = """{"status":"ok","week_start":"2026-09-14","min_visible":3,"rows":[
            {"team_id":"g-hidden","name":null,"name_hidden":true,"visible_members":4,"avg_seconds":7200,"total_seconds":28800,"working_count":1,"weekly_goal_hours":40,"is_mine":false,"rank":1},
            {"team_id":"team-1","name":"아잉 데모팀","visible_members":3,"avg_seconds":3600,"total_seconds":10800,"working_count":0,"weekly_goal_hours":40,"is_mine":true,"rank":2}
        ]}"""
        val (h, store) = make(TestServerMode.group) { r ->
            when (r.rpcName) {
                "team_league" -> Reply.Json(hidden)
                "my_account" -> Reply.Json("""{"status":"ok","rank":${rank(false)}}""")
                else -> null
            }
        }
        store.tabDidAppear()
        advanceUntilIdle()
        val row = store.leagueDisplay.first()
        assertEquals("g-hidden", row.id)
        assertEquals(GroupListText.hiddenName, RankingsText.leagueName(row))
        assertFalse(store.canReport(row), "가린 이름은 신고할 글이 없다")
        assertTrue(RankingsText.leagueRowAccessibility(1, row, false, store.leagueNow).startsWith("1위, ${GroupListText.hiddenName},"))
        assertEquals("아잉 데모팀", RankingsText.leagueName(store.leagueDisplay[1]))
        h.assertClean()
    }

    // 없으면: 서버가 가렸다고 한 바깥 그룹(name_hidden:true)이 이름을 실어 보내면 그 이름이 그대로 그려지고 신고 깃발까지 선다 — 판정이 빈 이름 기준이라서.
    //         또 내 그룹 줄(그룹원에게는 가린 이름도 그대로 온다)을 '이름을 가린 그룹'으로 바꾸거나, 깃발 없는 옛 줄의 빈 이름을 빈 줄로 그린다.
    @Test
    fun hiddenNameIsDecidedByTheServerFlag() = runTest {
        val rows = """{"status":"ok","week_start":"2026-09-14","min_visible":3,"rows":[
            {"team_id":"g-flagged","name":"가렸지만 실린 이름","name_hidden":true,"visible_members":4,"avg_seconds":7200,"total_seconds":28800,"working_count":1,"weekly_goal_hours":40,"is_mine":false,"rank":1},
            {"team_id":"team-1","name":"아잉 데모팀","name_hidden":true,"visible_members":3,"avg_seconds":3600,"total_seconds":10800,"working_count":0,"weekly_goal_hours":40,"is_mine":true,"rank":2},
            {"team_id":"g-old","name":"","visible_members":5,"avg_seconds":1800,"total_seconds":9000,"working_count":0,"weekly_goal_hours":40,"is_mine":false,"rank":3},
            {"team_id":"g-plain","name":"보이는 그룹","name_hidden":false,"visible_members":5,"avg_seconds":900,"total_seconds":4500,"working_count":0,"weekly_goal_hours":40,"is_mine":false,"rank":4}
        ]}"""
        val (h, store) = make(TestServerMode.group) { r ->
            when (r.rpcName) {
                "team_league" -> Reply.Json(rows)
                "my_account" -> Reply.Json("""{"status":"ok","rank":${rank(false)}}""")
                else -> null
            }
        }
        store.tabDidAppear()
        advanceUntilIdle()
        val byID = store.leagueDisplay.associateBy { it.id }
        val flagged = byID.getValue("g-flagged")
        assertEquals(true, flagged.nameHidden, "봉투 name_hidden 을 읽는다")
        assertEquals(GroupListText.hiddenName, RankingsText.leagueName(flagged), "깃발이 정본 — 실린 이름을 그리지 않는다")
        assertFalse(store.canReport(flagged), "가린 이름은 신고 깃발이 없다")
        assertTrue(RankingsText.leagueRowAccessibility(1, flagged, false, store.leagueNow).startsWith("1위, ${GroupListText.hiddenName},"))
        val mine = byID.getValue("team-1")
        assertEquals("아잉 데모팀", RankingsText.leagueName(mine), "내 그룹 줄은 가린 이름도 그대로(그룹원은 안다)")
        assertFalse(store.canReport(mine))
        val old = byID.getValue("g-old")
        assertNull(old.nameHidden)
        assertEquals(GroupListText.hiddenName, RankingsText.leagueName(old), "깃발이 없을 때만 빈 이름으로 가른다")
        assertFalse(store.canReport(old))
        val plain = byID.getValue("g-plain")
        assertEquals("보이는 그룹", RankingsText.leagueName(plain))
        assertTrue(store.canReport(plain), "가리지 않은 바깥 줄은 신고할 수 있다")
        h.assertClean()
    }

    // 없으면: group 모드 그룹 0개 사람의 토큰 · 미니게임 처음 칸이 [내 그룹] 이라 자기 줄 하나만 보인다 — §2-2 '개인은 전체 스위치를 켜면 전체 순위,
    //         안 켰으면 켜기 안내'. 고른 칸은 그대로 따르고, 그룹이 있는 사람의 처음 칸(내 그룹)은 바뀌지 않는다.
    @Test
    fun personalUserBoardsDefaultToGlobalWithOptInCard() = runTest {
        val personal = """{"status":"ok","mode":"group","requests_out":[],"teams":[]}"""
        val (h, store) = make(TestServerMode.group) { r ->
            when (r.rpcName) {
                "team_mine" -> Reply.Json(personal)
                "team_league" -> Reply.Json("""{"status":"ok","week_start":"2026-09-14","min_visible":3,"rows":[]}""")
                "my_account" -> Reply.Json("""{"status":"ok","rank":${rank(tokenGlobal = false, miniGameGlobal = true)}}""")
                "minigame_board", "minigame_yesterday_winner" -> Reply.Json("[]")
                else -> null
            }
        }
        store.tabDidAppear()
        advanceUntilIdle()
        assertTrue(store.isPersonal, "group · 소속 읽음 · 그룹 0개")
        assertTrue(store.myGroups.isEmpty())
        store.select(RankingsBoard.tokens)
        advanceUntilIdle()
        assertEquals(RankingsScope.all, store.currentScope, "개인의 토큰 처음 칸은 [전체]")
        assertTrue(store.showsOptInCard, "전체 스위치를 안 켰다 — 켜기 안내")
        assertFalse(store.showsGroupChips)
        assertEquals(0, h.count("token_usage_board"), "안 켰으면 묻지 않는다(빈 배열뿐)")

        store.select(RankingsBoard.minigame)
        advanceUntilIdle()
        assertEquals(RankingsScope.all, store.currentScope, "개인의 미니게임 처음 칸도 [전체]")
        assertFalse(store.showsOptInCard, "미니게임 전체는 켰다")
        assertEquals(listOf("""{"p_game":"timing_bar","p_scope":"global"}"""), h.bodies("minigame_board"))

        // 사용자가 고른 칸은 그대로 따른다.
        store.selectScope(RankingsScope.group)
        advanceUntilIdle()
        assertEquals(RankingsScope.group, store.currentScope)
        assertEquals("""{"p_game":"timing_bar","p_scope":"group"}""", h.bodies("minigame_board").last())
        h.assertClean()
    }

    // 없으면: legacy 서버가 team_league 를 열면(G04 · 켜기 전) 과거 주 글이 판 9 의 '5명 중 4명 참여'에서 '5명'으로 바뀐다.
    @Test
    fun legacyEnvelopeKeepsVersion9PastWeekParticipation() = runTest {
        val legacyEnvelope = """{"status":"ok","week_start":"2026-09-07","min_visible":3,"rows":[
            {"team_id":"team-1","name":"아잉 데모팀","name_hidden":false,"visible_members":5,"avg_seconds":3600,"total_seconds":18000,"working_count":0,
             "weekly_goal_hours":40,"is_mine":true,"rank":1,"member_count":5,"participant_count":4,"center":"seoul"}
        ]}"""
        val groupEnvelope = """{"status":"ok","week_start":"2026-09-07","min_visible":3,"rows":[
            {"team_id":"team-1","name":"아잉 데모팀","visible_members":5,"avg_seconds":3600,"total_seconds":18000,"working_count":0,"weekly_goal_hours":40,"is_mine":true,"rank":1}
        ]}"""
        for ((mode, body, want) in listOf(
            Triple(TestServerMode.legacy, legacyEnvelope, "5명 중 4명 참여 · 목표 40시간"),
            Triple(TestServerMode.group, groupEnvelope, "5명 · 목표 40시간"),
        )) {
            val (h, store) = make(mode) { r ->
                when (r.rpcName) {
                    // 지난 주(오프셋 1 = 9/7 주)만 이 봉투 — 이번 주는 같은 줄을 이번 주(9/14)로.
                    "team_league" -> Reply.Json(if (r.bodyText.contains("\"p_week_offset\":1")) body else body.replace("2026-09-07", "2026-09-14"))
                    "my_account" -> Reply.Json("""{"status":"ok","rank":${rank(false)}}""")
                    else -> null
                }
            }
            store.tabDidAppear()
            advanceUntilIdle()
            store.stepLeagueWeek(-1)
            advanceUntilIdle()
            val row = store.leagueDisplay.single()
            assertTrue(store.isLeaguePastWeek)
            assertEquals(want, RankingsText.leagueSubtitle(row, store.leagueNow), "$mode")
            assertEquals(0, h.count("team_weekly_leaderboard"), "봉투가 ok 면 옛 함수로 접지 않는다($mode)")
            h.assertClean()
        }
    }

    // 없으면: 첫 조회가 떠 있는 사이 바깥(지금 탭 칩)에서 고른 그룹이 바뀌면 옛 그룹 줄이 도착해 새 칩 아래 남고, 다시 묻는 사람이 없다.
    @Test
    fun selectedGroupChangedElsewhereWhileFirstLoadIsInFlightRefetches() = runTest {
        val held = kotlinx.coroutines.CompletableDeferred<Unit>()
        val (h, store) = make(TestServerMode.group) { r ->
            when (r.rpcName) {
                "team_league" -> Reply.Json(league)
                "my_account" -> Reply.Json("""{"status":"ok","rank":${rank(false)}}""")
                "token_usage_board" -> when {
                    r.bodyText.contains("team-1") -> Reply.Gate(held, Reply.Json("[${tokenRow("u-a", "하나팀 사람", 100)}]"))
                    r.bodyText.contains("team-2") -> Reply.Json("[${tokenRow("u-b", "둘팀 사람", 200)}]")
                    else -> Reply.Json("[]")
                }
                else -> if (r.path == "/rest/v1/profiles" && r.method == "GET") Reply.Json("""[{"token_usage_public":true}]""") else null
            }
        }
        store.tabDidAppear()
        advanceUntilIdle()
        store.select(RankingsBoard.tokens)
        advanceUntilIdle()
        store.selectChip("team-1")
        // 가상 시간은 밀지 않는다 — 밀면 붙잡힌 조회가 HTTP 시한에 걸려 '늦은 응답'이 아니라 '실패'가 된다.
        runCurrent()
        assertTrue(store.tokenState.isLoading, "team-1 조회가 떠 있다")
        // 지금 탭에서 고른 그룹을 바꿨다(순위 칩과 같은 값) — 화면의 LaunchedEffect 가 refreshIfStale 을 부른다.
        assertTrue(h.session.selectGroup("team-2"))
        store.refreshIfStale()
        runCurrent()
        held.complete(Unit)
        advanceUntilIdle()
        assertEquals("team-2", store.selectedChipGroupID)
        assertEquals(listOf("u-b"), store.tokenBoard.map { it.userID }, "옛 그룹(team-1) 줄이 새 칩 아래 남았다")
        assertEquals("""{"p_month":"2026-09","p_scope":"group","p_team_id":"team-2"}""", h.bodies("token_usage_board").last())
        assertFalse(store.tokenState.isLoading)
        h.assertClean()
    }

    // 없으면: 켜기 안내를 보다가 나 탭 설정에서 '전체 순위 공개'를 켜고 30초 안에 돌아오면 빈 표('아직 없어요')가 남는다.
    @Test
    fun optInFromSettingsRefetchesOnReturn() = runTest {
        val (h, store) = make(TestServerMode.group) { r ->
            when (r.rpcName) {
                "team_league" -> Reply.Json(league)
                "my_account" -> Reply.Json("""{"status":"ok","rank":${rank(false)}}""")
                "set_rank_visibility" -> Reply.Json("""{"status":"ok","rank":${rank(true)}}""")
                "token_usage_board" -> Reply.Json("[${tokenRow("u-g", "전체 사람", 300)}]")
                else -> if (r.path == "/rest/v1/profiles" && r.method == "GET") Reply.Json("""[{"token_usage_public":true}]""") else null
            }
        }
        store.tabDidAppear()
        advanceUntilIdle()
        store.select(RankingsBoard.tokens)
        advanceUntilIdle()
        store.selectScope(RankingsScope.all)
        advanceUntilIdle()
        assertTrue(store.showsOptInCard)
        val asked = h.count("token_usage_board")
        // 나 탭으로 갔다가(같은 스위치 한 벌) 켜고 곧바로 돌아온다.
        store.tabDidDisappear()
        store.switches.save(com.yehsung.aingcheck.core.wire.models.RankBoardKind.token, com.yehsung.aingcheck.core.wire.models.RankScope.global, true)
        advanceUntilIdle()
        store.tabDidAppear()
        advanceUntilIdle()
        assertFalse(store.showsOptInCard)
        assertEquals(asked + 1, h.count("token_usage_board"), "돌아오면 전체 순위를 받는다")
        assertEquals(listOf("u-g"), store.tokenBoard.map { it.userID })
        h.assertClean()
    }

    // 〔판 13 · 그룹 사진 §8-3-4 · §8-5-3〕 없으면: 이름을 가린 바깥 그룹의 사진을 신고할 길이 없거나, Windows(사진 신고 꺼짐)의 깃발 판정이 바뀐다.
    @Test
    fun leagueReportTargetsAddPhotoOnlyWhenThePhoneAsks() = runTest {
        val photo = "0f8fad5b-d9cb-469f-a165-70867728950e.jpg"
        val rows = """{"status":"ok","week_start":"2026-09-14","min_visible":3,"rows":[
            {"team_id":"g-hidden","name":null,"name_hidden":true,"photo_path":"$photo","visible_members":4,"avg_seconds":7200,"total_seconds":28800,"working_count":1,"weekly_goal_hours":40,"is_mine":false,"rank":1},
            {"team_id":"g-hidden-nophoto","name":null,"name_hidden":true,"visible_members":4,"avg_seconds":7000,"total_seconds":28000,"working_count":1,"weekly_goal_hours":40,"is_mine":false,"rank":2},
            {"team_id":"g-both","name":"보이는 그룹","photo_path":"$photo","visible_members":5,"avg_seconds":900,"total_seconds":4500,"working_count":0,"weekly_goal_hours":40,"is_mine":false,"rank":3},
            {"team_id":"team-1","name":"아잉 데모팀","photo_path":"$photo","visible_members":3,"avg_seconds":600,"total_seconds":1800,"working_count":0,"weekly_goal_hours":40,"is_mine":true,"rank":4}
        ]}"""
        val (h, store) = make(TestServerMode.group) { r ->
            when (r.rpcName) {
                "app_bootstrap" -> Reply.Json(com.yehsung.aingcheck.testkit.mock.ServerModeFixtures.withTeamPhoto(com.yehsung.aingcheck.testkit.mock.ServerModeFixtures.appBootstrapGroup))
                "team_league" -> Reply.Json(rows)
                "my_account" -> Reply.Json("""{"status":"ok","rank":${rank(false)}}""")
                "report_target" -> Reply.Json("""{"status":"ok","report_id":"r1"}""")
                else -> null
            }
        }
        store.tabDidAppear()
        advanceUntilIdle()
        val byID = store.leagueDisplay.associateBy { it.id }
        val Name = com.yehsung.aingcheck.core.rules.text.GroupReportTarget.Name
        val Photo = com.yehsung.aingcheck.core.rules.text.GroupReportTarget.Photo
        // 폰(photoTargets = true)
        assertEquals(listOf(Photo), store.reportTargets(byID.getValue("g-hidden"), photoTargets = true), "가린 이름 + 사진 → 사진만")
        assertTrue(store.canReport(byID.getValue("g-hidden"), photoTargets = true))
        assertEquals(emptyList(), store.reportTargets(byID.getValue("g-hidden-nophoto"), photoTargets = true), "기준선: 경로만 다름 → 깃발 없음")
        assertFalse(store.canReport(byID.getValue("g-hidden-nophoto"), photoTargets = true))
        assertEquals(listOf(Name, Photo), store.reportTargets(byID.getValue("g-both"), photoTargets = true))
        assertFalse(store.canReport(byID.getValue("team-1"), photoTargets = true), "내 그룹 줄은 여전히 없음")
        // Windows(기본값) — 지금 그대로.
        assertFalse(store.canReport(byID.getValue("g-hidden")), "기본값은 사진 신고를 켜지 않는다")
        assertEquals(listOf(Name), store.reportTargets(byID.getValue("g-both")))
        // 사진 신고 보내기: 종류 team_photo · 대상 그룹 · p_ref 없음.
        assertTrue(store.reportGroupName("g-hidden", ContentReportReason.inappropriate, kind = "team_photo"))
        advanceUntilIdle()
        assertEquals("""{"p_kind":"team_photo","p_reason":"inappropriate","p_team_id":"g-hidden"}""", h.bodies("report_target").last())
        h.assertClean()
    }
}
