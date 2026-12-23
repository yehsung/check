// 원본: Tests/CheckMobileKitTests/NowWidgetTests.swift(카드 · 사람 · 할 일 · 소속 없음) · BaseWidgetSnapshotTests.swift:119-152(착용 캐릭터) ·
//       WidgetAILimitsTests.swift(리밋 칸) ·
//       Sources/CheckMobileKit/Now/NowStore.swift:694-823 · NowStoreAILimits.swift @ 3bd04bd
package com.yehsung.aingcheck.feature.phone.widget

import com.yehsung.aingcheck.core.stores.me.MeAILimitWidgetPanel
import com.yehsung.aingcheck.core.stores.me.MeAILimitWidgetRow
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.feature.phone.MemoryWidgetFile
import com.yehsung.aingcheck.feature.phone.work.PhoneGroupWorkServer
import com.yehsung.aingcheck.feature.phone.work.PhoneWorkServer
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class NowWidgetSnapshotSinkTest {
    private fun TestScope.rig(noTeam: Boolean = false): PhoneHarness {
        val server = PhoneWorkServer()
        val h = PhoneHarness(this) { r ->
            when {
                noTeam && r.path == "/rest/v1/memberships" -> Reply.Json("[]")
                // 할 일 동기화는 함수가 없는 서버로(조용히 접힌다 — 경로 없는 418 은 재시도가 가상 시간을 끝없이 민다).
                r.rpcName == "todo_sync" -> Reply.missingFunction
                else -> server.route(r)
            }
        }
        h.signIn()
        return h
    }

    /**
     * 할 일 파일이 열린 뒤에는 가상 시간을 끝까지 밀지 않는다 — 할 일 동기화의 5분 주기 타이머(TodoSyncRules.periodicSeconds)가 스스로 다시 걸려
     * advanceUntilIdle 이 끝나지 않는다(요청 기록이 쌓여 OOM). 디바운스(1.5초)·쓰기가 끝날 만큼만 민다.
     */
    private fun TestScope.settleAfterTodoOpened() {
        advanceTimeBy(10_000)
        runCurrent()
    }

    private fun snapshot(h: PhoneHarness): WidgetSnapshot = assertNotNull(WidgetSnapshotCodec.decode(assertNotNull(h.widgetFile.bytes, "스냅숏 파일이 있어야 한다")))

    private val panel = MeAILimitWidgetPanel(
        providers = listOf(MeAILimitWidgetRow("claude", 30.0, null, null, null, SwiftDate(1_789_621_000.0))),
        todayTokens = 12,
    )

    @Test
    fun refreshWritesMyCardWorkingPeopleAndTodos() = runTest {
        val h = rig()
        h.app.now.refresh()
        advanceUntilIdle()
        val s = snapshot(h)
        val me = assertNotNull(s.me)
        assertTrue(me.working)
        assertEquals(WidgetSnapshot.WorkState.working, me.status)
        assertEquals(SwiftISO8601.parse("2026-09-17T01:20:00Z"), me.sessionStartedAt, "위젯이 스스로 세도록 서버 세션 시작 시각")
        assertEquals(40, me.goalHours)
        assertEquals(emptyList(), s.working, "나는 '지금 근무 중' 목록에 없다")
        assertTrue(s.generatedAt <= h.now() && s.generatedAt >= SwiftDate(1_789_621_500.0), "generatedAt 은 쓴 순간의 세션 시계")
        assertTrue(h.widgetReloads >= 1)
        // 〔판 10 · WP-15〕 legacy 소속 있음 = 판 9 뜻 그대로(범위 칸 없음 — 판 9 와 같은 바이트).
        assertNull(s.scope)
        assertFalse(assertNotNull(h.widgetFile.bytes).decodeToString().contains("scope"), "legacy 소속 있음 스냅숏에 범위 키를 싣지 않는다")
    }

    /** 〔판 16 · 12-18 5번〕 이 폰이 연 근무면 늦어도 끝나는 때(다음 확인 + 10분)를 싣는다 — 맥 근무(출처 mac)는 싣지 않는다. */
    @Test
    fun phoneWorkCarriesItsLatestEnd() = runTest {
        val h = rig()
        h.app.now.refresh()
        advanceUntilIdle()
        assertNull(assertNotNull(snapshot(h).me).tickUntil, "폰이 연 근무가 아니면 싣지 않는다")
        val checkAt = SwiftDate(1_789_628_000.0)
        h.app.now.phoneSession = com.yehsung.aingcheck.core.stores.now.NowPhoneSession("s-1", com.yehsung.aingcheck.core.stores.now.NowWorkOrigin.phone, checkAt = checkAt)
        h.app.now.refresh()
        advanceUntilIdle()
        assertEquals(checkAt.addingTimeInterval(600.0), assertNotNull(snapshot(h).me).tickUntil)
        assertTrue(assertNotNull(h.widgetFile.bytes).decodeToString().contains("tickUntil"))
    }

    /**
     * 사람 · 할 일 칸(W2-f 검증 7차 지적: 앞 시험은 이름과 달리 근무 중 사람을 빈 목록만 보고 할 일을 재지 않았다). 팀원은 경과 시작 시각과 얼굴
     * 캐릭터를 싣고, 다른 팀 사람은 근무 여부만(경과 시각 없음 — 남의 근무 길이를 위젯에 퍼뜨리지 않는다). 할 일은 지금 계정 파일의 줄.
     */
    @Test
    fun peopleCarryTeammateStartAndFaceAndTodosArePreviewed() = runTest {
        val teammate = "00000000-0000-4000-8000-0000000000aa"
        val stranger = "00000000-0000-4000-8000-0000000000bb"
        val h = PhoneHarness(this, drawableCharacters = listOf("aing", "fox", "ghost")) { r ->
            when {
                r.rpcName == "app_user_characters" -> Reply.Json("""[{"user_id":"$teammate","character":"fox"},{"user_id":"$stranger","character":"ghost"}]""")
                r.rpcName == "app_user_directory" -> Reply.Json(
                    """[{"user_id":"$teammate","display_name":"팀원","is_working":true},{"user_id":"$stranger","display_name":"남","is_working":true}]""",
                )
                r.path == "/rest/v1/work_statuses" -> Reply.Json(
                    """[{"user_id":"${PhoneHarness.ME}","status":"working","updated_at":"2026-09-17T05:04:40Z","last_seen_at":"2026-09-17T05:04:40Z","active_session_id":"S-OPEN","profiles":{"display_name":"나","avatar_url":null}},""" +
                        """{"user_id":"$teammate","status":"working","updated_at":"2026-09-17T05:04:40Z","last_seen_at":"2026-09-17T05:04:40Z","active_session_id":"S-TEAM","profiles":{"display_name":"팀원","avatar_url":null}}]""",
                )
                r.path == "/rest/v1/work_sessions" && r.query.any { it.second == "is.null" } -> Reply.Json(
                    """[{"id":"S-OPEN","user_id":"${PhoneHarness.ME}","started_at":"2026-09-17T01:20:00Z","ended_at":null},""" +
                        """{"id":"S-TEAM","user_id":"$teammate","started_at":"2026-09-17T02:00:00Z","ended_at":null}]""",
                )
                r.rpcName == "todo_sync" -> Reply.missingFunction
                else -> PhoneWorkServer().route(r)
            }
        }
        h.signIn()
        h.app.now.appDidBecomeActive()
        settleAfterTodoOpened()
        assertTrue(h.app.now.addTodo("우유 사기"), "전제: 지금 계정 파일이 열렸다")
        h.app.now.refresh()
        settleAfterTodoOpened()
        val s = snapshot(h)
        val team = s.working.single { it.teammate }
        assertEquals("팀원", team.name)
        assertEquals(SwiftISO8601.parse("2026-09-17T02:00:00Z"), team.startedAt, "팀원은 위젯이 스스로 세도록 근무 시작 시각")
        assertEquals("fox", team.characterID, "근무 중 얼굴은 캐릭터 한 표의 착용값")
        val other = s.working.single { !it.teammate }
        assertEquals("남", other.name)
        assertNull(other.startedAt, "다른 팀 사람의 근무 길이를 싣지 않는다")
        assertEquals("ghost", other.characterID)
        assertEquals(listOf("우유 사기"), s.todosPreview.map { it.title }, "할 일 미리보기")
        assertEquals(false, s.todosPreview.single().isCompleted)
    }

    /** 위젯 할 일 체크(W3-b 패처의 구현): 그 줄 체크 표시만 · generatedAt 그대로 · 로그아웃이면 아무것도 안 한다. 기준선: 모르는 id 는 쓰지 않는다. */
    @Test
    fun widgetTodoCheckPatchesOnlyThatRowAndKeepsGeneratedAt() = runTest {
        val h = rig()
        h.app.now.appDidBecomeActive()
        settleAfterTodoOpened()
        assertTrue(h.app.now.addTodo("우유 사기"))
        settleAfterTodoOpened()
        val before = snapshot(h)
        val row = before.todosPreview.single()
        val writes = h.widgetFile.writes
        assertFalse(h.app.widgetSink.patchTodo("ffffffff-0000-4000-8000-000000000000", true), "모르는 id 는 아무것도 바꾸지 않는다")
        assertEquals(writes, h.widgetFile.writes)
        h.clockShift += 120.0
        assertTrue(h.app.widgetSink.patchTodo(row.id.uppercase(), true))
        val after = snapshot(h)
        assertEquals(true, after.todosPreview.single().isCompleted, "그 줄의 체크 표시")
        assertEquals(before.generatedAt, after.generatedAt, "generatedAt 을 옮기면 근무 중 누적에서 그 사이 시간이 빠진다")
        assertEquals(before.me, after.me)
        assertEquals(writes + 1, h.widgetFile.writes)
        h.app.session.signOut()
        settleAfterTodoOpened()
        assertFalse(h.app.widgetSink.patchTodo(row.id, false), "로그아웃 뒤에는 지운 파일을 다시 만들지 않는다")
        assertNull(h.widgetFile.bytes)
    }

    @Test
    fun noTeamWritesSentinelAndAILimitsLiveBesideItNotInsideIt() = runTest {
        val h = rig(noTeam = true)
        h.app.now.refresh()
        advanceUntilIdle()
        assertEquals(NowWidgetSnapshotSink.noTeamMe, snapshot(h).me, "소속 없음 = 목표 0시간인 me(센티넬)")
        assertEquals(WidgetSnapshot.Scope.legacyNoTeam, snapshot(h).scope, "〔판 10〕 legacy 소속 없음은 범위 칸으로도 말한다")
        // INV-WidgetSnapshot-5dc1a78a: 리밋은 최상위 칸이다 — 리밋을 실어도 소속 없음 센티넬 비교가 흔들리지 않는다.
        h.app.widgetSink.noteAILimitPanel(panel)
        val withLimits = snapshot(h)
        assertEquals(panel, withLimits.aiLimits)
        assertEquals(NowWidgetSnapshotSink.noTeamMe, withLimits.me, "리밋을 실은 뒤에도 소속 없음 판정 그대로")
        // 지금 탭이 다시 써도 리밋 칸을 지우지 않는다(쓰기 창구가 현재 값을 읽어 고친다 — 칸마다 자기 몫만).
        h.app.now.refresh()
        advanceUntilIdle()
        assertEquals(panel, snapshot(h).aiLimits)
    }

    @Test
    fun signedOutWritesNothingAndSignOutClearsTheFile() = runTest {
        val h = rig()
        h.app.now.refresh()
        advanceUntilIdle()
        assertNotNull(h.widgetFile.bytes)
        h.app.session.signOut()
        advanceUntilIdle()
        assertNull(h.widgetFile.bytes, "로그아웃은 스냅숏을 지운다(세션의 onLocalUserDataCleared 고리)")
        assertNull(h.app.widgets.current)
        h.app.widgetSink.noteAILimitPanel(panel)
        h.app.widgetSink.write(deferWhileRefreshing = false)
        assertNull(h.widgetFile.bytes, "로그아웃 뒤 다시 쓰면 위젯이 앞 계정을 그린다 — 쓰지 않는다")
    }

    @Test
    fun knownEquippedCharacterOverwritesButUnknownKeepsThePreviousValue() = runTest {
        // 나 탭이 착용값을 알면(로그인 직후 primeEquippedCharacter — 서버값 null = 기본 아잉) 그 값을 싣는다.
        val known = rig()
        known.app.now.refresh()
        advanceUntilIdle()
        assertTrue(known.app.me.equippedLoaded)
        assertEquals("aing", snapshot(known).characterID)
        // 착용값을 못 받았으면(오프라인) 칸을 건드리지 않는다 — 지난 실행이 쓴 값을 지킨다.
        val seeded = WidgetSnapshot(generatedAt = SwiftDate(1_789_621_000.0), characterID = "fox")
        val server = PhoneWorkServer()
        val unknown = PhoneHarness(this, widgetFile = com.yehsung.aingcheck.feature.phone.MemoryWidgetFile(WidgetSnapshotCodec.encode(seeded))) { r ->
            if (r.path == "/rest/v1/profiles") Reply.Offline else server.route(r)
        }
        unknown.signIn()
        unknown.app.now.refresh()
        advanceUntilIdle()
        assertTrue(!unknown.app.me.equippedLoaded)
        assertEquals("fox", snapshot(unknown).characterID, "모르는 동안 지난 값을 지운다면 위젯 초상이 아잉으로 깜빡인다")
        assertNotNull(snapshot(unknown).me, "다른 칸은 새로 썼다")
    }

    // ---------------------------------------------------------------- 〔판 10 · WP-15〕 위젯 범위 = 지금 탭 범위

    /** group 서버 한 벌(내 소속 · 내 근무 · 고른 그룹 현황 · 사람 목록). [extra] 가 앞선다. */
    private fun TestScope.groupRig(
        server: PhoneGroupWorkServer,
        seed: WidgetSnapshot? = null,
        weeklyGoalPreview: Boolean? = null,
        extra: (com.yehsung.aingcheck.testkit.mock.RecordedRequest) -> Reply? = { null },
    ): PhoneHarness {
        val h = PhoneHarness(this, widgetFile = MemoryWidgetFile(seed?.let(WidgetSnapshotCodec::encode)), weeklyGoalPreview = weeklyGoalPreview) { r -> extra(r) ?: server.route(r) }
        h.serverMode = TestServerMode.group
        h.signIn()
        h.app.now.refresh()
        advanceUntilIdle()
        return h
    }

    /** 앞 실행(판 9 · legacy 소속 없음)이 남긴 파일 — 팀원 한 명이 근무 중이던 목록과 소속 없음 센티넬. */
    private val version9NoTeamSeed = WidgetSnapshot(
        generatedAt = SwiftDate(1_789_621_000.0),
        me = NowWidgetSnapshotSink.noTeamMe,
        working = listOf(WidgetSnapshot.WorkingPerson("옛 팀원", null, true, SwiftDate(1_789_610_000.0))),
    )

    /**
     * group 개인(followups WP-15 ①②): 내 오늘은 **목표 없이**(goalHours 0 + scope personal — `max(1, …)` 가 1시간 고리를 그리던 결함) · 근무 중 목록은
     * 지금 탭과 같은 값(개인은 비어 있다)으로 **쓰인다**(현황이 없어 '팀 상태를 받았나'만 보던 판정이 목록을 한 번도 안 썼다 — 앞 실행 목록이 남았다).
     * 기준선(다른 입력): 앞 파일에는 '옛 팀원'이 있었다.
     */
    @Test
    fun groupPersonalWritesGoallessCardAndReplacesTheWorkingList() = runTest {
        val server = PhoneGroupWorkServer().apply { working = true }
        val h = groupRig(server, seed = version9NoTeamSeed)
        assertTrue(h.app.now.isPersonal, "전제: group 개인")
        val s = snapshot(h)
        assertEquals(WidgetSnapshot.Scope.personal, s.scope)
        val me = assertNotNull(s.me)
        assertEquals(0, me.goalHours, "개인은 목표가 없다 — 지어낸 1시간 목표를 싣지 않는다")
        assertTrue(me.working)
        assertEquals(SwiftISO8601.parse("2026-09-17T01:20:00Z"), me.sessionStartedAt, "위젯이 스스로 세도록 my_work_state 의 세션 시작")
        assertEquals(13_500, me.todaySeconds, "오늘 = my_work_state 서버 초")
        assertEquals(86_400, me.weekSeconds)
        assertFalse(NowWidgetSnapshotSink.isNoTeamMark(s), "개인은 소속 없음이 아니다(위젯이 '팀에 참여하면'을 그리지 않는다)")
        assertEquals(emptyList(), s.working, "근무 중 목록이 지금 탭 값(비어 있음)으로 쓰였다 — 앞 실행의 '옛 팀원'이 남지 않는다")
        h.assertClean()
    }

    /** 〔판 14 · A48〕 그룹 없는 사람의 my_weekly_goal(스위치 [on] · 내 목표 12시간 — 꺼져 있어도 남아 있다). */
    private fun soloWeeklyGoal(on: Boolean): Reply {
        val mine = """{"source":"personal","goal_hours":12,"team_id":null,"team_name":null,"name_hidden":false}"""
        val none = """{"source":"none","goal_hours":null,"team_id":null,"team_name":null,"name_hidden":false}"""
        return Reply.Json(
            """{"status":"ok","enabled":$on,"goal_hours":12,"goal_updated_at":null,"effective":${if (on) mine else none},"effective_when_on":$mine,""" +
                """"groups":[],"week_start":"2026-09-14","week_seconds":86400,"today_seconds":13500,"is_working":true,"working_since":null,"stale":false,""" +
                """"server_now":"2026-09-17T05:05:00+00:00"}""",
        )
    }

    /**
     * 〔판 14 · A48〕 출시 빌드 · 스위치 꺼짐: 내 목표 12 를 정해 둔 개인이어도 위젯은 지금과 같다(personal · 목표 0). 켜지면 personal 범위 그대로
     * 목표 12(계약 7절 '범위는 소속 기준 · personal 에서도 목표가 있으면 고리'). 설정 · 지금 탭이 같은 한 벌을 쓴다.
     */
    @Test
    fun weeklyGoalReachesTheWidgetOnlyWhenSwitchedOn() = runTest {
        val off = groupRig(PhoneGroupWorkServer().apply { working = true }, weeklyGoalPreview = false) { r ->
            if (r.rpcName == "my_weekly_goal") soloWeeklyGoal(on = false) else null
        }
        assertEquals(1, off.count("my_weekly_goal"), "읽었다(안 읽었으면 이 시험은 아무것도 재지 않는다)")
        assertTrue(off.app.me.weeklyGoal === off.app.now.weeklyGoal, "설정 줄과 지금 탭 고리는 같은 한 벌")
        val offMe = assertNotNull(snapshot(off).me)
        assertEquals(WidgetSnapshot.Scope.personal, snapshot(off).scope)
        assertEquals(0, offMe.goalHours, "꺼진 동안은 지금처럼 목표 없음")
        off.assertClean()

        val on = groupRig(PhoneGroupWorkServer().apply { working = true }, weeklyGoalPreview = false) { r ->
            if (r.rpcName == "my_weekly_goal") soloWeeklyGoal(on = true) else null
        }
        assertEquals(WidgetSnapshot.Scope.personal, snapshot(on).scope, "범위는 소속 기준 — 그룹이 없으면 personal")
        assertEquals(12, assertNotNull(snapshot(on).me).goalHours, "켜지면 내 목표로 고리")
        on.assertClean()
    }

    /**
     * group 그룹: 내 카드 = my_work_state + 고른 그룹 목표 · 근무 중 첫 묶음 = 고른 그룹 현황(경과 있음 — 보이기를 끈 사람은 없음) · 둘째 = 사람 목록의
     * 내 다른 그룹 사람(경과 없음 · 같은 사람은 한 번만). 기준선: 쉬는 그룹원 · 보이기를 끈 그룹원은 목록에 없다.
     */
    @Test
    fun groupModeWritesSelectedBoardWithElapsedAndOtherGroupsWithout() = runTest {
        val mint = "00000000-0000-4000-8000-0000000000a1"
        val hidden = "00000000-0000-4000-8000-0000000000a2"
        val rest = "00000000-0000-4000-8000-0000000000a3"
        val other = "00000000-0000-4000-8000-0000000000b1"
        fun member(id: String, name: String, work: String) =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"aing","status_message":null,"role":"member","center":null,"focus_mode":false,"badge":null,"work":$work}"""
        val board = """{"status":"ok","team":{"team_id":"team-1","name":"아잉 데모팀","weekly_goal_hours":40,"member_count":4,"my_role":"member"},"week_start":"2026-09-14",""" +
            """"now":"2026-09-17T05:05:00Z","members":[""" +
            member(PhoneHarness.ME, "나", """{"visible":true,"is_working":true,"working_since":"2026-09-17T01:20:00Z","today_seconds":13500,"week_seconds":86400,"stale":false}""") + "," +
            member(mint, "민트", """{"visible":true,"is_working":true,"working_since":"2026-09-17T02:00:00Z","today_seconds":11100,"week_seconds":40000,"stale":false}""") + "," +
            member(hidden, "숨김", """{"visible":false,"is_working":null,"working_since":null,"today_seconds":null,"week_seconds":null,"stale":null}""") + "," +
            member(rest, "자두", """{"visible":true,"is_working":false,"working_since":null,"today_seconds":3000,"week_seconds":30000,"stale":false}""") + "]}"
        val server = PhoneGroupWorkServer().apply { hasGroup = true; working = true }
        val h = groupRig(server) { r ->
            when (r.rpcName) {
                "team_status_board" -> Reply.Json(board)
                "app_user_directory" -> Reply.Json(
                    """[{"user_id":"$mint","display_name":"민트","is_working":true},{"user_id":"$other","display_name":"남","is_working":true,"center":"busan"}]""",
                )
                else -> null
            }
        }
        val s = snapshot(h)
        assertEquals(WidgetSnapshot.Scope.group, s.scope)
        val me = assertNotNull(s.me)
        assertEquals(40, me.goalHours, "목표 = 고른 그룹 1인당 목표")
        assertEquals(13_500, me.todaySeconds)
        assertEquals(listOf("민트", "남"), s.working.map { it.name }, "고른 그룹 먼저 · 내 다른 그룹 다음 · 같은 사람은 한 번")
        val team = s.working[0]
        assertTrue(team.teammate)
        assertEquals(SwiftISO8601.parse("2026-09-17T02:00:00Z"), team.startedAt, "고른 그룹 사람은 경과(working_since)")
        val stranger = s.working[1]
        assertFalse(stranger.teammate)
        assertNull(stranger.startedAt, "내 다른 그룹 사람은 경과 없음(app_user_directory — 근무 여부만)")
        assertEquals("busan", stranger.center)
        h.assertClean()
    }

    /**
     * 〔WP-22〕 정지된 다른 그룹원(board `suspended` — 계약 §13-7 11-26)은 위젯 근무 중 목록에 서지 않는다 — 서버가 근무 칸을 잘못 실어도, 사람 목록이
     * 근무 중이라 해도(둘째 묶음). 기준선: 같은 판의 정지 아닌 그룹원은 선다.
     */
    @Test
    fun groupModeLeavesSuspendedMembersOutOfTheWorkingList() = runTest {
        val mint = "00000000-0000-4000-8000-0000000000a1"
        val banned = "00000000-0000-4000-8000-0000000000a4"
        val workJson = """{"visible":true,"is_working":true,"working_since":"2026-09-17T02:00:00Z","today_seconds":11100,"week_seconds":40000,"stale":false}"""
        fun member(id: String, name: String, suspended: Boolean) =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"aing","status_message":null,"role":"member","center":null,""" +
                """"focus_mode":false,"badge":null,"suspended":$suspended,"work":$workJson}"""
        val board = """{"status":"ok","team":{"team_id":"team-1","name":"아잉 데모팀","weekly_goal_hours":40,"member_count":3,"my_role":"member"},"week_start":"2026-09-14",""" +
            """"now":"2026-09-17T05:05:00Z","members":[""" + member(PhoneHarness.ME, "나", false) + "," + member(mint, "민트", false) + "," + member(banned, "정지", true) + "]}"
        val server = PhoneGroupWorkServer().apply { hasGroup = true; working = true }
        val h = groupRig(server) { r ->
            when (r.rpcName) {
                "team_status_board" -> Reply.Json(board)
                "app_user_directory" -> Reply.Json("""[{"user_id":"$banned","display_name":"정지","is_working":true}]""")
                else -> null
            }
        }
        val s = snapshot(h)
        assertEquals(WidgetSnapshot.Scope.group, s.scope)
        assertEquals(listOf("민트"), s.working.map { it.name }, "정지된 그룹원은 어느 묶음에도 없다")
        h.assertClean()
    }

    /** 켜는 날(legacy → group): 판 9 소속 없음 표시가 남은 파일인데 내 근무를 아직 못 받았다 — '팀에 참여하면'을 남기지 않고 모름으로 내린다. */
    @Test
    fun groupModeDropsTheLegacyNoTeamMarkWhileMyWorkIsUnknown() = runTest {
        val server = PhoneGroupWorkServer()
        val h = groupRig(server, seed = version9NoTeamSeed.copy(scope = WidgetSnapshot.Scope.legacyNoTeam)) { r ->
            if (r.rpcName == "my_work_state") Reply.Json("""{"status":"not_enabled"}""") else null
        }
        assertNull(h.app.now.myCard(h.now()), "전제: 내 카드를 모른다")
        val s = snapshot(h)
        assertNull(s.me, "모름 = '앱을 열면 채워져요'(소속 없음 안내가 아니다)")
        assertNull(s.scope)
        assertEquals(emptyList(), s.working, "개인 근무 중 목록은 그대로 쓰인다")
    }

    /** 되돌리는 날(group → legacy): group 때 쓴 내 카드가 남았는데 legacy 소속을 아직 못 읽었다 — group 범위를 legacy 뜻으로 그리지 않는다. */
    @Test
    fun legacyDropsAGroupScopedCardItCannotReplaceYet() = runTest {
        val seed = WidgetSnapshot(
            generatedAt = SwiftDate(1_789_621_000.0),
            me = WidgetSnapshot.Me(false, null, 3_600, 7_200, 0, WidgetSnapshot.WorkState.off),
            scope = WidgetSnapshot.Scope.personal,
        )
        val server = PhoneWorkServer()
        val h = PhoneHarness(this, widgetFile = MemoryWidgetFile(WidgetSnapshotCodec.encode(seed))) { r ->
            if (r.path == "/rest/v1/memberships") Reply.Offline else server.route(r)
        }
        h.signIn()
        h.app.now.refresh()
        advanceUntilIdle()
        assertFalse(h.app.now.isGroupMode)
        val s = snapshot(h)
        assertNull(s.me, "legacy 가 개인(목표 0) 카드를 소속 없음으로 읽지 않게 모름으로 내린다")
        assertNull(s.scope)
    }
}
