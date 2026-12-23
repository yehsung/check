// 계약: server-contract.md §3-3 team_status_board · my_work_state · team_update · §13-6 A·K·L (g1) · checkcore-group-layer.md §3-4 · WBS WP-06 시험 줄
// 〔판 10 · WP-06〕 지금 탭 group 모드: 현황 매핑 · 보이기 끔 → 시간 없음 · 근무 중 아님 · stale → 마지막 확인 줄 없음 · 개인 카드 목표 없음 ·
// 고르기 → 다른 board · not_member → team_mine · 목표 권한(그룹장·부그룹장 · 운영자 관리 아님) · forbidden → 실패 줄 + team_mine · 함수 없음은 접지 않는다 ·
// 켜는 날(legacy → group) 비우고 다시 읽기. 모든 시험 끝은 group 그물(옛 팀 RPC 일곱 · 표 직접 GET · `team_id=eq.` GET 0회)을 지난다(h.assertClean).
// 계약: server-contract.md §13-7 (team_status_board.members[].suspended — 11-26 서버 안정화 더함) — WP-22 시험: 정지된 다른 그룹원은 근무 중 목록 · 다른 그룹 묶음 ·
//   메시지 근무 판정 · 그룹 평균 · 명단 근무 칸 어디에도 근무로 서지 않는다(서버 값이 잘못 와도) · 정지된 내 줄 · 내 카드는 그대로.
package com.yehsung.aingcheck.core.stores.now

import com.yehsung.aingcheck.core.session.ServerGateRecheckReason
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** group 모드 지금 탭 서버: team_mine · team_status_board(그룹별) · my_work_state · team_update + 지금 탭 기본(사람 목록 · 할 일 — [NowStubServer]). */
class GroupNowServer {
    val base = NowStubServer()
    var groups: List<String> = listOf(group("g-1", "주말 스터디", role = "owner", goal = 20))
    val boards = LinkedHashMap<String, Reply>()
    var myWork: Reply = Reply.Json(MY_WORK_WORKING)
    var update: Reply = Reply.Json("""{"status":"ok","team":{"team_id":"g-1","name":"주말 스터디","weekly_goal_hours":45}}""")
    var teamMine: () -> Reply = { Reply.Json("""{"status":"ok","mode":"group","teams":[${groups.joinToString(",")}],"requests_out":[]}""") }

    fun route(r: RecordedRequest): Reply? = when (r.rpcName) {
        "team_mine" -> teamMine()
        "team_status_board" -> boards[teamOf(r)] ?: Reply.Json(board(teamOf(r) ?: "?", emptyList()))
        "my_work_state" -> myWork
        "team_update" -> update
        else -> base.route(r)
    }

    companion object {
        val ME = StoreHarness.ME

        fun teamOf(r: RecordedRequest): String? =
            (SwiftJson.parse(r.bodyText) as? JsonObject)?.get("p_team_id")?.jsonPrimitive?.content

        fun group(id: String, name: String, role: String = "member", goal: Int = 40, adminManaged: Boolean = false, unread: Int = 0): String =
            """{"team_id":"$id","name":"$name","role":"$role","visibility":"public","join_policy":"open","admin_managed":$adminManaged,""" +
                """"member_count":6,"member_cap":50,"weekly_goal_hours":$goal,"invite":null,"pending_requests":0,"chat_unread":$unread}"""

        /** 한 사람 줄(평평 — §13-6 I·K). [work] 가 null 이면 `work.visible=false` + 근무 칸 null. */
        fun member(id: String, name: String, work: String?, role: String = "member", center: String? = null, status: String? = null, character: String = "aing"): String {
            val w = work ?: """{"visible":false,"is_working":null,"working_since":null,"today_seconds":null,"week_seconds":null,"stale":null}"""
            val c = center?.let { "\"$it\"" } ?: "null"
            val s = status?.let { "\"$it\"" } ?: "null"
            return """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"$character","status_message":$s,"role":"$role","center":$c,""" +
                """"focus_mode":false,"badge":null,"work":$w}"""
        }

        fun working(since: String, today: Long, week: Long, stale: Boolean = false): String =
            """{"visible":true,"is_working":true,"working_since":"$since","today_seconds":$today,"week_seconds":$week,"stale":$stale}"""

        fun resting(today: Long, week: Long): String =
            """{"visible":true,"is_working":false,"working_since":null,"today_seconds":$today,"week_seconds":$week,"stale":false}"""

        fun board(teamId: String, members: List<String>, goal: Int = 20, myRole: String = "owner"): String =
            """{"status":"ok","team":{"team_id":"$teamId","name":"그룹 $teamId","weekly_goal_hours":$goal,"member_count":${members.size},"my_role":"$myRole"},""" +
                """"week_start":"2026-09-14","now":"2026-09-17T05:05:00Z","members":[${members.joinToString(",")}]}"""

        /** 나: 폰에서 01:20Z 부터 근무 중 · 오늘 3:45:00(13,500) · 이번 주 24시간(86,400) — 응답 now 까지 열린 몫 포함. */
        const val MY_WORK_WORKING =
            """{"status":"ok","server_now":"2026-09-17T05:05:00Z","week_start":"2026-09-14","open_session":{"id":"MWS-OPEN","started_at":"2026-09-17T01:20:00Z","source":"phone"},""" +
                """"today_seconds":13500,"week_seconds":86400,"presence":"working","stale":false}"""

        const val MY_WORK_OFF =
            """{"status":"ok","server_now":"2026-09-17T05:05:00Z","week_start":"2026-09-14","open_session":null,"today_seconds":3600,"week_seconds":7200,"presence":"off_work","stale":false}"""
    }
}

@OptIn(ExperimentalCoroutinesApi::class)
class NowStoreGroupTest {
    private fun at(iso: String) = SwiftISO8601.parse(iso)!!

    private class Rig(val h: StoreHarness, val server: GroupNowServer, val store: NowStore) {
        fun count(rpc: String) = h.storeRequests.count { it.rpcName == rpc }
        fun boardTeams(): List<String?> = h.storeRequests.filter { it.rpcName == "team_status_board" }.map(GroupNowServer::teamOf)

        /** 옛 팀 길(멤버십 끼워 읽기 · work_* 직접 GET · 옛 목표 RPC)이 0회다 — group 그물과 별도로 이름을 박아 잰다. */
        fun assertNoOldTeamPaths() {
            val old = h.server.requests.filter { r ->
                r.path == "/rest/v1/memberships" || (r.method == "GET" && r.path.startsWith("/rest/v1/work_")) ||
                    r.rpcName in setOf("set_team_weekly_goal", "join_team", "create_team", "lookup_team_by_code")
            }
            assertEquals(emptyList(), old.map { it.key }, "group 모드에서 옛 팀 길")
        }
    }

    private suspend fun TestScope.rig(setup: (GroupNowServer) -> Unit = {}): Rig {
        val server = GroupNowServer().also(setup)
        val h = StoreHarness(this) { server.route(it) }
        h.serverMode = TestServerMode.group
        h.signIn()
        val store = NowStore(h.context, h.storeScope, NowTodoStorage("/mem/aing", InMemoryTodoFileSystem()), runsPeriodicRefresh = false, ManualScheduler())
        store.appDidBecomeActive()
        advanceUntilIdle()
        return Rig(h, server, store)
    }

    private val me = GroupNowServer.ME

    /** 〔판 16 · 12-18 기능 조사 13번〕 근무가 저절로 끝났으면 근무 단추 아래 '언제 · 왜' 한 줄 — 옛 서버 · 근무 중 · 모르는 시각이면 없다. */
    @Test
    fun aWorkThatEndedByItselfSaysWhenAndWhy(): Unit = runTest {
        fun off(lastAutoEnd: String) = Reply.Json(GroupNowServer.MY_WORK_OFF.dropLast(1) + ",\"last_auto_end\":$lastAutoEnd}")
        // 13:20 KST = 04:20 UTC(서버는 +00:00 으로 싣는다).
        val abandoned = rig { it.myWork = off("""{"ended_at":"2026-09-17T04:20:00+00:00","reason":"abandoned"}""") }
        assertEquals("연결이 끊겨 13:20에 자동 종료됐어요", abandoned.store.autoEndLine)
        val phone = rig { it.myWork = off("""{"ended_at":"2026-09-17T00:05:00+00:00","reason":"phone_no_reply"}""") }
        assertEquals("확인 알림에 답이 없어 9:05에 자동 종료됐어요", phone.store.autoEndLine)
        val unknown = rig { it.myWork = off("""{"ended_at":"2026-09-17T04:20:00+00:00","reason":"meteor"}""") }
        assertEquals("13:20에 근무가 저절로 끝났어요", unknown.store.autoEndLine, "모르는 까닭은 접는다(아이폰과 같게)")
        // 옛 서버(칸 없음) · null · 모양 틀림 · 시각 없음 — 아무것도 안 그린다.
        assertNull(rig { it.myWork = Reply.Json(GroupNowServer.MY_WORK_OFF) }.store.autoEndLine)
        assertNull(rig { it.myWork = off("null") }.store.autoEndLine)
        assertNull(rig { it.myWork = off("\"sleep\"") }.store.autoEndLine)
        assertNull(rig { it.myWork = off("""{"reason":"sleep"}""") }.store.autoEndLine)
        // 근무 중이면(서버가 칸을 실어 보내도) 없다.
        val working = rig { it.myWork = Reply.Json(GroupNowServer.MY_WORK_WORKING.dropLast(1) + ""","last_auto_end":{"ended_at":"2026-09-17T00:05:00+00:00","reason":"sleep"}}""") }
        assertNull(working.store.autoEndLine)
    }

    @Test
    fun boardMapsToMembershipCardsAndWorkingList(): Unit = runTest {
        val rig = rig { s ->
            s.boards["g-1"] = Reply.Json(
                GroupNowServer.board(
                    "g-1",
                    listOf(
                        GroupNowServer.member(me, "나", GroupNowServer.working("2026-09-17T01:20:00Z", 13_500, 86_400), role = "owner"),
                        GroupNowServer.member("u-mint", "민트", GroupNowServer.working("2026-09-17T00:55:00Z", 15_000, 50_000), center = "seoul", status = "회의 중", character = "fox"),
                        GroupNowServer.member("u-lime", "라임", GroupNowServer.working("2026-09-17T03:30:00Z", 5_700, 20_000)),
                        GroupNowServer.member("u-jadu", "자두", GroupNowServer.resting(3_000, 30_000)),
                        GroupNowServer.member("u-hidden", "숨김", null),
                    ),
                ),
            )
        }
        val (h, store) = rig.h to rig.store
        assertTrue(store.isGroupMode)
        assertEquals(NowMembership("g-1", "주말 스터디", 20, "owner"), store.membership, "소속 = 고른 그룹(team_mine 줄)")
        assertEquals(listOf("g-1"), rig.boardTeams())
        assertEquals(1, rig.count("my_work_state"))
        assertFalse(store.hasNoTeam)

        // 내 카드 = my_work_state(서버 초 + 받은 뒤 흐른 시간) · 출처 source · 목표 = 고른 그룹 1인당 20시간.
        val card = assertNotNull(store.myCard(h.now()))
        assertTrue(card.isWorking && !card.isStale && card.hasGoal)
        assertEquals(NowWorkOrigin.phone, card.origin)
        assertEquals(at("2026-09-17T01:20:00Z"), card.sessionStartedAt)
        assertEquals(13_500, card.todaySeconds)
        assertEquals(86_400, card.weekSeconds)
        assertEquals(20, card.goalHours)
        val later = assertNotNull(store.myCard(h.now().addingTimeInterval(61.0)))
        assertEquals(13_561, later.todaySeconds, "근무 중 ∧ 끊기지 않음 — 받은 뒤 흐른 시간을 더한다")
        assertEquals("이번 주 24.0시간 · 목표 20시간 · 120%", card.weekLine)

        // 근무 중 목록: 고른 그룹의 보이는 근무 중(오래 일한 순, 나 제외) — 보이기 끈 사람 · 쉬는 사람 없음. 센터 · 상태메시지는 board 값.
        val people = store.workingPeople(h.now())
        val teammates = people.filter { it.isTeammate }
        assertEquals(listOf("u-mint", "u-lime"), teammates.map { it.id })
        assertEquals("seoul", teammates[0].center)
        assertEquals("회의 중", teammates[0].statusMessage)
        // 12-06 얼굴 규칙: 줄이 실은 착용값이 근무 중 줄 얼굴 힌트로 닿는다(사진 없는 사람이 표가 오기 전 이니셜이 되지 않게).
        assertEquals(listOf("fox", "aing"), teammates.map { it.character })
        assertEquals(4 * 3600 + 10 * 60, teammates[0].elapsedSeconds, "경과는 working_since 부터")
        // 둘째 묶음 = 내 다른 그룹 사람(app_user_directory.is_working — 현황에 없는 사람만, 경과 없음).
        val others = people.filter { !it.isTeammate }
        assertTrue(others.isNotEmpty() && others.none { it.id in setOf("u-mint", "u-lime", "u-jadu", "u-hidden", me) })
        assertTrue(others.all { it.elapsedSeconds == null })
        assertEquals(NowLoadState.loaded, store.workingLoadState)
        assertEquals(setOf(me, "u-mint", "u-lime", "u-jadu"), store.visibleBoardMemberIDs, "메시지 근무 판정 재료 — 보이는 그룹원만")
        assertEquals((86_400L + 50_000 + 20_000 + 30_000).toInt() / 4, store.groupAverageWeekSeconds)
        assertNull(store.notice)
        rig.assertNoOldTeamPaths()
        h.assertClean()
    }

    @Test
    fun hiddenMemberStaysInRosterWithNameOnly(): Unit = runTest {
        val rig = rig { s ->
            s.boards["g-1"] = Reply.Json(
                GroupNowServer.board(
                    "g-1",
                    listOf(
                        GroupNowServer.member(me, "나", GroupNowServer.resting(0, 0)),
                        GroupNowServer.member("u-hidden", "숨김", null, status = "비밀"),
                    ),
                ),
            )
        }
        val (h, store) = rig.h to rig.store
        val roster = assertNotNull(store.teamRoster(h.now()))
        val hidden = (roster.working + roster.resting).single { it.id == "u-hidden" }
        assertFalse(hidden.workVisible)
        assertFalse(hidden.isWorking)
        assertEquals(0, hidden.weekSeconds, "보이기를 끈 사람은 시간이 없다")
        assertFalse(hidden.isGoalMet)
        assertNull(hidden.statusMessage, "이름 · 캐릭터만(A-13)")
        assertEquals("aing", hidden.character)
        assertEquals("숨김", hidden.spokenSummary(h.now()), "쉬는 중이라고도 말하지 않는다")
        assertTrue(store.workingPeople(h.now()).none { it.id == "u-hidden" })
        assertFalse("u-hidden" in store.visibleBoardMemberIDs)
        h.assertClean()
    }

    /** 〔WP-22〕 board `suspended` 줄(정지된 내 줄 포함)을 만든다 — 나머지 칸은 [GroupNowServer.member] 그대로. */
    private fun suspended(row: String): String = row.replace("\"work\":", "\"suspended\":true,\"work\":")

    @Test
    fun suspendedOthersAreNeverWorkingAnywhere(): Unit = runTest {
        val rig = rig { s ->
            s.boards["g-1"] = Reply.Json(
                GroupNowServer.board(
                    "g-1",
                    listOf(
                        // 정지된 나: 내 줄 · 내 카드 그대로.
                        suspended(GroupNowServer.member(me, "나", GroupNowServer.working("2026-09-17T01:20:00Z", 13_500, 86_400), role = "owner")),
                        GroupNowServer.member("u-mint", "민트", GroupNowServer.working("2026-09-17T00:55:00Z", 15_000, 50_000)),
                        // 정지된 다른 사람 — 서버가 근무 칸을 잘못 실어 보내도(visible true · 근무 중 · 상태메시지 · 센터) 근무로 세지 않는다.
                        suspended(GroupNowServer.member("u-coral", "코랄", GroupNowServer.working("2026-09-17T02:00:00Z", 9_000, 40_000), center = "busan", status = "회의 중")),
                        GroupNowServer.member("u-hidden", "숨김", null),
                    ),
                ),
            )
        }
        val (h, store) = rig.h to rig.store
        val coral = store.teamMembers.single { it.id == "u-coral" }
        assertTrue(coral.suspended)
        assertFalse(coral.workVisible)
        assertNull(coral.statusMessage)
        assertNull(coral.center)
        assertFalse(store.teamMembers.single { it.id == me }.suspended, "정지된 내 줄은 정지 표시가 아니다(내 카드 · 근무 그대로)")

        val people = store.workingPeople(h.now())
        assertEquals(listOf("u-mint"), people.filter { it.isTeammate }.map { it.id }, "근무 중 N명 · 위젯 재료에 정지된 사람이 없다")
        assertTrue(people.none { it.id == "u-coral" }, "사람 목록이 근무 중이라 해도 '다른 그룹' 묶음에 서지 않는다")
        assertEquals(setOf(me, "u-mint"), store.visibleBoardMemberIDs, "메시지 근무 판정 재료에서 빠진다")
        assertEquals((86_400 + 50_000) / 2, store.groupAverageWeekSeconds, "그룹 평균에서 빠진다")

        val roster = assertNotNull(store.teamRoster(h.now()))
        val coralRow = (roster.working + roster.resting).single { it.id == "u-coral" }
        assertTrue(coralRow.suspended)
        assertFalse(coralRow.workVisible)
        assertFalse(coralRow.isWorking)
        assertEquals(0, coralRow.weekSeconds)
        assertNull(coralRow.statusMessage)
        assertNull(coralRow.center)
        assertNull(coralRow.avatarURL)
        assertEquals("aing", coralRow.character, "이름 · 캐릭터는 남는다")
        assertEquals("코랄, 이용 정지", coralRow.spokenSummary(h.now()))
        val hiddenRow = (roster.working + roster.resting).single { it.id == "u-hidden" }
        assertFalse(hiddenRow.suspended, "근무 안 보이기는 정지가 아니다(지금 그대로)")
        assertEquals("숨김", hiddenRow.spokenSummary(h.now()))
        val myRow = roster.working.single { it.id == me }
        assertFalse(myRow.suspended)
        assertTrue(myRow.workVisible && myRow.isWorking)
        assertTrue(myRow.spokenSummary(h.now()).startsWith("나, 나, 근무 중"), myRow.spokenSummary(h.now()))
        assertTrue(assertNotNull(store.myCard(h.now())).isWorking, "내 카드는 my_work_state 그대로")
        h.assertClean()
    }

    @Test
    fun staleMemberHasNoLastSeenLineAndFrozenNumbers(): Unit = runTest {
        val rig = rig { s ->
            s.boards["g-1"] = Reply.Json(
                GroupNowServer.board(
                    "g-1",
                    listOf(
                        GroupNowServer.member(me, "나", GroupNowServer.resting(0, 0)),
                        GroupNowServer.member("u-bori", "보리", GroupNowServer.working("2026-09-17T02:00:00Z", 11_100, 40_000, stale = true)),
                    ),
                ),
            )
        }
        val (h, store) = rig.h to rig.store
        val bori = store.workingPeople(h.now()).single { it.id == "u-bori" }
        assertTrue(bori.isStale, "끊김은 서버 stale 만")
        assertNull(bori.lastSeenAt, "board 는 마지막 신호 시각을 주지 않는다(SF-03)")
        assertEquals(NowText.connectionLost, NowText.staleLastSeen(null))
        val frozen = bori.elapsedSeconds
        val laterBori = store.workingPeople(h.now().addingTimeInterval(600.0)).single { it.id == "u-bori" }
        assertEquals(frozen, laterBori.elapsedSeconds, "끊긴 사람의 경과는 받은 시각에서 멈춘다")
        val row = assertNotNull(store.teamRoster(h.now().addingTimeInterval(600.0))).working.single { it.id == "u-bori" }
        assertEquals(40_000, row.weekSeconds, "끊긴 사람의 숫자에 지역 경과를 더하지 않는다")
        assertNull(row.lastSeenAt)
        h.assertClean()
    }

    @Test
    fun personalHasCardWithoutGoalAndNoBoard(): Unit = runTest {
        val rig = rig { s ->
            s.groups = emptyList()
            s.myWork = Reply.Json(GroupNowServer.MY_WORK_OFF)
        }
        val (h, store) = rig.h to rig.store
        assertTrue(store.isPersonal)
        assertFalse(store.hasNoTeam, "판 9 합류 카드(hasNoTeam)는 legacy 몫 — group 개인은 서지 않는다")
        assertNull(store.membership)
        assertEquals(0, rig.count("team_status_board"), "개인은 현황이 없다")
        val card = assertNotNull(store.myCard(h.now()), "개인도 내 카드가 선다(my_work_state)")
        assertFalse(card.hasGoal, "개인은 목표 고리 없음(PR-04)")
        assertFalse(card.isWorking)
        assertEquals("이번 주 2.0시간", card.weekLine)
        assertEquals(3_600, card.todaySeconds, "쉬는 중 — 서버 값 그대로(지역 경과 없음)")
        assertEquals(3_600, assertNotNull(store.myCard(h.now().addingTimeInterval(120.0))).todaySeconds)
        assertFalse(store.canEditGoal, "개인은 목표 연필이 없다")
        assertEquals(NowLoadState.loaded, store.workingLoadState, "개인 — 사람 목록을 받으면 근무 중 자리가 선다")
        assertEquals(NowLoadState.loaded, store.myCardLoadState)
        // 〔판 10 · WP-15〕 위젯 싱크와 근무 중 목록이 같이 보는 문 — 개인은 현황이 없어도 선다(followups WP-15 ②).
        assertFalse(store.hasLoadedTeam)
        assertTrue(store.hasLoadedWorkingPeople, "개인은 현황 없이도 근무 중 목록을 가를 만큼 받았다")
        rig.assertNoOldTeamPaths()
        h.assertClean()
    }

    @Test
    fun selectingAnotherGroupLoadsItsBoardAndKeepsMyCard(): Unit = runTest {
        val rig = rig { s ->
            s.groups = listOf(GroupNowServer.group("g-1", "주말 스터디", goal = 20), GroupNowServer.group("g-2", "호두 연구소", goal = 40, adminManaged = true))
            s.boards["g-1"] = Reply.Json(GroupNowServer.board("g-1", listOf(GroupNowServer.member("u-mint", "민트", GroupNowServer.working("2026-09-17T00:55:00Z", 1, 1)))))
            s.boards["g-2"] = Reply.Json(GroupNowServer.board("g-2", listOf(GroupNowServer.member("u-coral", "코랄", GroupNowServer.working("2026-09-17T03:00:00Z", 1, 1)))))
        }
        val (h, store) = rig.h to rig.store
        assertEquals("g-1", store.selectedGroup?.teamId, "기본 = 처음 든 그룹")
        assertEquals(listOf("u-mint"), store.workingPeople(h.now()).filter { it.isTeammate }.map { it.id })

        assertTrue(store.selectGroup("g-2"))
        advanceUntilIdle()
        assertEquals(listOf("g-1", "g-2"), rig.boardTeams(), "고르기 → 그 그룹 현황")
        assertEquals(NowMembership("g-2", "호두 연구소", 40, "member", adminManaged = true), store.membership)
        assertEquals(listOf("u-coral"), store.workingPeople(h.now()).filter { it.isTeammate }.map { it.id })
        assertEquals(40, store.myCard(h.now())?.goalHours, "목표 막대는 고른 그룹 목표를 따른다")
        assertEquals("g-2", h.session.profile?.selectedGroupID, "값의 주인은 세션 — 순위 탭 칩과 함께 움직인다")

        // 탭을 다시 볼 때: 받아 둔 현황이 고른 그룹 것이면 30초 안엔 다시 읽지 않는다.
        val boards = rig.count("team_status_board")
        store.tabDidAppear()
        advanceUntilIdle()
        assertEquals(boards, rig.count("team_status_board"))
        rig.assertNoOldTeamPaths()
        h.assertClean()
    }

    /**
     * 〔검토〕 칩을 빠르게 바꿀 때: 앞 그룹 현황을 받는 중에 다른 그룹을 고르면 ① 그 자리에서 현황을 비우고 소속을 새 그룹으로(앞 그룹 사람을 새 이름 아래
     * 그리지 않게) ② 늦게 온 앞 그룹 판은 버리고 ③ 새 그룹 판을 읽는다.
     */
    @Test
    fun quickChipSwitchDropsTheLateBoardOfTheLeftGroup(): Unit = runTest {
        val gate = kotlinx.coroutines.CompletableDeferred<Unit>()
        val gate3 = kotlinx.coroutines.CompletableDeferred<Unit>()
        val rig = rig { s ->
            s.groups = listOf(GroupNowServer.group("g-1", "주말 스터디"), GroupNowServer.group("g-2", "호두 연구소"), GroupNowServer.group("g-3", "야간반"))
            s.boards["g-1"] = Reply.Json(GroupNowServer.board("g-1", listOf(GroupNowServer.member("u-mint", "민트", GroupNowServer.working("2026-09-17T00:55:00Z", 1, 1)))))
            s.boards["g-2"] = Reply.Gate(gate, Reply.Json(GroupNowServer.board("g-2", listOf(GroupNowServer.member("u-coral", "코랄", GroupNowServer.working("2026-09-17T03:00:00Z", 1, 1))))))
        }
        val (h, store) = rig.h to rig.store
        assertEquals("g-1", store.boardGroupID)
        rig.server.boards["g-3"] = Reply.Gate(
            gate3, Reply.Json(GroupNowServer.board("g-3", listOf(GroupNowServer.member("u-pine", "파인", GroupNowServer.working("2026-09-17T02:00:00Z", 1, 1))))),
        )

        assertTrue(store.selectGroup("g-2"))
        runCurrent() // g-2 판에서 멈춰 있다(가상 시계를 밀지 않는다 — 요청 시간 넘김이 문을 대신 열지 않게)
        assertEquals(listOf("g-1", "g-2"), rig.boardTeams())
        assertEquals("g-2", store.membership?.teamID)
        assertTrue(store.teamMembers.isEmpty(), "고르는 순간 앞 그룹(g-1) 사람을 내린다")

        assertTrue(store.selectGroup("g-3"))
        runCurrent() // 프로필 신호만 돈다 — g-2 판은 아직 문 앞이다
        assertTrue(store.isRefreshing, "g-2 판을 기다리는 새로고침이 아직 돈다")
        assertEquals("g-3", store.membership?.teamID, "도는 새로고침이 있어도 고르기를 바로 따른다")
        assertEquals("g-3", store.boardGroupID)
        assertTrue(store.teamMembers.isEmpty())

        gate.complete(Unit)
        runCurrent() // g-2 판이 닿았고, 다음 바퀴가 g-3 판에서 멈춰 있다
        assertEquals(listOf("g-1", "g-2", "g-3"), rig.boardTeams())
        assertEquals("g-3", store.membership?.teamID)
        assertTrue(store.teamMembers.isEmpty(), "늦게 온 g-2 판을 g-3 이름 아래 쓰지 않는다")
        assertNull(store.boardTeam)

        gate3.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf("g-1", "g-2", "g-3"), rig.boardTeams())
        assertEquals("g-3", store.membership?.teamID)
        assertEquals("g-3", store.boardGroupID)
        assertEquals(listOf("u-pine"), store.teamMembers.map { it.id }, "늦게 온 g-2 판은 버렸다")
        assertEquals("g-3", store.boardTeam?.teamId)
        rig.assertNoOldTeamPaths()
        h.assertClean()
    }

    /** 〔검토〕 고르기는 그대로인데 team_mine 이 역할을 바꿔 왔다(내려감) — 다음 새로고침을 기다리지 않고 연필이 사라진다. */
    @Test
    fun membershipFollowsTeamMineRoleChange(): Unit = runTest {
        val rig = rig { s -> s.groups = listOf(GroupNowServer.group("g-1", "주말 스터디", role = "deputy", goal = 20)) }
        val (h, store) = rig.h to rig.store
        assertTrue(store.canEditGoal)
        val boards = rig.count("team_status_board")
        rig.server.groups = listOf(GroupNowServer.group("g-1", "주말 스터디 2", role = "member", goal = 30))
        h.session.refreshProfile()
        advanceUntilIdle()
        assertFalse(store.canEditGoal, "그룹원으로 내려가면 연필이 없다")
        assertEquals(NowMembership("g-1", "주말 스터디 2", 30, "member"), store.membership)
        assertEquals(boards, rig.count("team_status_board"), "고르기가 그대로면 현황을 다시 읽지 않는다")
        h.assertClean()
    }

    /** 〔검토〕 이 그룹에 보이기를 끈 사람이 내 다른 그룹에는 근무를 보인다(사람 목록 is_working) — '내 다른 그룹'에 선다. 사진은 board 값만. */
    @Test
    fun hiddenHereButWorkingInAnotherGroupShowsUnderOtherGroups(): Unit = runTest {
        val rig = rig { s ->
            s.boards["g-1"] = Reply.Json(
                GroupNowServer.board(
                    "g-1",
                    listOf(
                        GroupNowServer.member(me, "나", GroupNowServer.resting(0, 0)),
                        GroupNowServer.member("u-hidden", "숨김", null),
                        GroupNowServer.member("u-plain", "민무늬", GroupNowServer.working("2026-09-17T01:00:00Z", 1, 1)),
                    ),
                ),
            )
            s.base.override(
                "rpc.app_user_directory",
                Reply.Json(
                    """[{"user_id":"u-hidden","display_name":"숨김","avatar_url":"https://cdn.invalid/h.jpg","is_working":true,"message_capable":true,"center":null},""" +
                        """{"user_id":"u-plain","display_name":"민무늬","avatar_url":"https://cdn.invalid/p.jpg","is_working":true,"message_capable":true,"center":"busan","status_message":"목록 글"}]""",
                ),
            )
        }
        val (h, store) = rig.h to rig.store
        val people = store.workingPeople(h.now())
        assertEquals(listOf("u-plain"), people.filter { it.isTeammate }.map { it.id })
        assertEquals(listOf("u-hidden"), people.filter { !it.isTeammate }.map { it.id }, "끈 그룹 현황에서만 빠진다(PR-05)")
        val plain = people.single { it.id == "u-plain" }
        assertNull(plain.avatarURL, "board 가 사진을 비우면 사람 목록으로 메우지 않는다")
        assertNull(plain.center, "센터는 board 값만")
        assertNull(plain.statusMessage, "상태메시지는 board 값만")
        assertNull(assertNotNull(store.teamRoster(h.now())).working.single { it.id == "u-plain" }.avatarURL)
        h.assertClean()
    }

    @Test
    fun notMemberRereadsTeamMineAndMovesToTheFirstGroup(): Unit = runTest {
        var kicked = false
        val rig = rig { s ->
            s.groups = listOf(GroupNowServer.group("g-1", "주말 스터디"), GroupNowServer.group("g-2", "호두 연구소"))
            s.boards["g-2"] = Reply.Json(GroupNowServer.board("g-2", listOf(GroupNowServer.member("u-coral", "코랄", GroupNowServer.working("2026-09-17T03:00:00Z", 1, 1)))))
            s.teamMine = {
                val rows = if (kicked) listOf(GroupNowServer.group("g-2", "호두 연구소")) else s.groups
                Reply.Json("""{"status":"ok","mode":"group","teams":[${rows.joinToString(",")}],"requests_out":[]}""")
            }
        }
        val (h, store) = rig.h to rig.store
        val mines = rig.count("team_mine")
        kicked = true
        rig.server.boards["g-1"] = Reply.Json("""{"status":"not_member"}""")
        store.refresh()
        advanceUntilIdle()
        assertEquals(mines + 1, rig.count("team_mine"), "not_member → team_mine 다시")
        assertEquals("g-2", store.membership?.teamID, "고른 그룹이 사라져 첫 그룹으로")
        assertEquals(listOf("u-coral"), store.workingPeople(h.now()).filter { it.isTeammate }.map { it.id })
        assertNull(store.notice)
        rig.assertNoOldTeamPaths()
        h.assertClean()
    }

    @Test
    fun missingFunctionAndNotEnabledDoNotFoldToOldPaths(): Unit = runTest {
        val rig = rig { s ->
            s.boards["g-1"] = Reply.missingFunction
            s.myWork = Reply.Json("""{"status":"not_enabled"}""")
        }
        val (h, store) = rig.h to rig.store
        assertEquals(NowText.loadFailed, store.notice, "group 에서 함수 없음 · not_enabled 는 실패로 말한다")
        assertNull(store.myCard(h.now()))
        assertEquals(NowLoadState.failed, store.myCardLoadState)
        assertEquals(NowLoadState.failed, store.teamLoadState)
        rig.assertNoOldTeamPaths()
        h.assertClean()
    }

    @Test
    fun goalPencilOnlyForOwnerOrDeputyAndTeamUpdateBody(): Unit = runTest {
        val rig = rig { s -> s.groups = listOf(GroupNowServer.group("g-1", "주말 스터디", role = "owner", goal = 20)) }
        val (h, store) = rig.h to rig.store
        assertTrue(store.canEditGoal)
        // 저장 뒤 team_mine 이 새 목표를 싣는다.
        rig.server.groups = listOf(GroupNowServer.group("g-1", "주말 스터디", role = "owner", goal = 45))
        val mines = rig.count("team_mine")
        assertTrue(store.saveGoal(45))
        advanceUntilIdle()
        val body = SwiftJson.parse(h.storeRequests.single { it.rpcName == "team_update" }.bodyText).jsonObject
        assertEquals("g-1", body["p_team_id"]!!.jsonPrimitive.content)
        assertEquals("""{"weekly_goal_hours":45}""", body["p_patch"].toString(), "패치는 목표 키 하나만")
        assertEquals(mines + 1, rig.count("team_mine"), "성공하면 소속을 다시 읽는다(목표의 주인은 team_mine)")
        assertEquals(45, store.goalHours)
        assertEquals(0, rig.count("set_team_weekly_goal"))
        store.refresh()
        advanceUntilIdle()
        assertEquals(45, store.goalHours, "다음 새로고침이 옛 목표로 되돌리지 않는다")
        h.assertClean()
    }

    @Test
    fun memberAndAdminManagedGroupsHaveNoPencil(): Unit = runTest {
        val member = rig { s -> s.groups = listOf(GroupNowServer.group("g-1", "주말 스터디", role = "member")) }
        assertFalse(member.store.canEditGoal)
        assertFalse(member.store.saveGoal(30), "그룹원은 서버를 부르지 않는다")
        assertEquals(0, member.count("team_update"))
        member.h.assertClean()

        val admin = rig { s -> s.groups = listOf(GroupNowServer.group("g-9", "호두 연구소", role = "owner", adminManaged = true)) }
        assertFalse(admin.store.canEditGoal, "운영자 관리 그룹은 그룹장이어도 연필이 없다")
        admin.h.assertClean()
    }

    @Test
    fun forbiddenShowsTheRoleLineAndRereadsTeamMine(): Unit = runTest {
        val rig = rig { s ->
            s.groups = listOf(GroupNowServer.group("g-1", "주말 스터디", role = "deputy"))
            s.update = Reply.Json("""{"status":"forbidden"}""")
        }
        val (h, store) = rig.h to rig.store
        assertTrue(store.canEditGoal)
        val mines = rig.count("team_mine")
        assertFalse(store.saveGoal(30))
        advanceUntilIdle()
        assertEquals(NowText.goalForbidden, store.goalNotice)
        assertEquals("그룹장·부그룹장만 바꿀 수 있어요", store.goalNotice)
        assertEquals(mines + 1, rig.count("team_mine"), "역할이 바뀌었을 수 있어 소속을 다시 읽는다")
        assertEquals(40, store.goalHours, "실패는 목표를 바꾸지 않는다")
        h.assertClean()
    }

    @Test
    fun switchOnDayClearsLegacyValuesAndRereadsWithGroupPaths(): Unit = runTest {
        val server = GroupNowServer()
        val h = StoreHarness(this) { server.route(it) }
        // 판 9 서버(team_mine 없음 — 세션은 옛 길로 접는다) → 켜는 날 group 서버.
        val groupMine = server.teamMine
        server.teamMine = { if (h.serverMode == TestServerMode.group) groupMine() else Reply.missingFunction }
        h.signIn()
        val store = NowStore(h.context, h.storeScope, NowTodoStorage("/mem/aing", InMemoryTodoFileSystem()), runsPeriodicRefresh = false, ManualScheduler())
        store.appDidBecomeActive()
        advanceUntilIdle()
        assertFalse(store.isGroupMode)
        assertEquals(NowStubServer.TEAM, store.membership?.teamID, "legacy — 판 9 길(멤버십 끼워 읽기)")
        assertEquals(0, h.storeRequests.count { it.rpcName == "team_status_board" || it.rpcName == "my_work_state" }, "legacy 는 새 RPC 를 부르지 않는다")

        // 켜는 날: 서버가 group 이 됐다 → 서버 문 재확인 → 소속 다시 읽기(그룹 스토어 몫) → 지금 탭이 받아 둔 값을 비우고 group 길로.
        h.serverMode = TestServerMode.group
        h.session.recheckServerGate(ServerGateRecheckReason.appConfig)?.join()
        advanceUntilIdle()
        h.session.refreshProfile()
        advanceUntilIdle()
        assertTrue(store.isGroupMode)
        assertEquals("g-1", store.membership?.teamID)
        assertTrue(h.storeRequests.any { it.rpcName == "team_status_board" } && h.storeRequests.any { it.rpcName == "my_work_state" })
        assertNotNull(store.myCard(h.now()))
        h.assertClean()
    }

    /**
     * 〔판 10 · WP-15〕 위젯 쓰기 미루기 가드가 개인에게도 선다: 내 카드 재료(`my_work_state`)가 끊김 임계(90초)보다 낡았는데 새로고침이 돌면 미룬다 —
     * 개인은 현황이 없어 팀 상태 시각만 보던 판정은 한 번도 안 섰다(background 에서 돌아온 직후의 추정을 30초 스로틀이 붙든다).
     * 기준선(같은 개인 · 다른 상태): 새로고침이 돌지 않거나 응답을 받은 뒤에는 미루지 않는다.
     */
    @Test
    fun personalDefersWidgetWriteWhileMyWorkIsOldAndRefreshing(): Unit = runTest {
        val rig = rig { s -> s.groups = emptyList() }
        val (h, store) = rig.h to rig.store
        assertTrue(store.isPersonal)
        assertFalse(store.shouldDeferWidgetWrite(h.now().addingTimeInterval(300.0)), "새로고침이 돌지 않으면 미루지 않는다")
        store.appDidEnterBackground()
        advanceUntilIdle()
        h.clockShift += 300.0
        val gate = CompletableDeferred<Unit>()
        rig.server.myWork = Reply.Gate(gate, Reply.Json(GroupNowServer.MY_WORK_WORKING))
        store.appDidBecomeActive()
        runCurrent()
        assertNotNull(store.refreshTask, "전제: 새로고침이 내 근무 응답을 기다린다")
        assertTrue(store.shouldDeferWidgetWrite(h.now()), "5분 낡은 내 근무 추정을 위젯에 먼저 쓰지 않는다")
        gate.complete(Unit)
        advanceUntilIdle()
        assertFalse(store.shouldDeferWidgetWrite(h.now()), "응답을 받은 뒤에는 미루지 않는다")
        h.assertClean()
    }
}
