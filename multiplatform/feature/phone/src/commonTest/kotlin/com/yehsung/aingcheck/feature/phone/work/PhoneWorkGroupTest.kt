// 계약: server-contract.md §3-3 work_phone_start(〔유지+〕 resumed · Phase A 에서 no_team 없앰) · work_phone_stop(p_session_id) · my_work_state · §8 #3 ·
//       §13-2 ◇41 person_work · §13-6 A·L (g1) · WBS WP-06 시험 줄(PhoneWorkControllerTest group 몫 · 짝 게이트)
// 〔판 10 · WP-06〕 폰 근무 group 모드: 개인도 시작(스토어 문 · 화면 문이 함께 연다) · resumed → '방금 끝낸 근무에 이어서 기록해요' + 경과는 옛 started_at 부터 ·
// 종료 세션 id 는 my_work_state.open_session.id · no_team 디코드 남김 · features.person_work 참/거짓 모두 폰의 근무 쓰기 키는 같다(폰은 근무 표에 직접 쓰지 않는다 —
// RPC 셋의 본문에 팀 키가 없다). legacy 는 판 9 그대로(팀 없으면 막음 — A-14). 끝 단언은 group 그물(h.assertClean — 요청마다 그때 서버 모드).
package com.yehsung.aingcheck.feature.phone.work

import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.now.NowWorkOrigin
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** group 모드 폰 근무 서버: team_mine(그룹 있음/없음) · my_work_state · team_status_board · 폰 근무 RPC 셋. */
class PhoneGroupWorkServer {
    var hasGroup = false
    var working = false
    var openID = "MWS-OPEN"
    var openStartedAt = "2026-09-17T01:20:00Z"
    var personWork = true

    /** 〔판 16 · 12-18 7번〕 시작이 받아들여지면 내 근무 읽기도 근무 중이라 답한다(실제 서버처럼 — '근무를 시작했어요'는 서버가 근무 안 함이라 하면 숨는다). */
    var opensOnStart = false
    var start: Reply = Reply.Json("""{"status":"ok","session":{"id":"S-NEW","started_at":"2026-09-17T05:05:00Z","origin":"phone"},"check_after_seconds":9000}""")
    var stop: Reply = Reply.Json("""{"status":"ok","session":{"id":"mws-open","started_at":"2026-09-17T01:20:00Z","ended_at":"2026-09-17T05:05:00Z","origin":"phone"}}""")
    var touch: Reply = Reply.Json("""{"status":"ok","session":{"id":"mws-open","started_at":"2026-09-17T01:20:00Z","origin":"phone"},"check_after_seconds":9000}""")

    private fun myWork(): String = if (working) {
        """{"status":"ok","server_now":"2026-09-17T05:05:00Z","week_start":"2026-09-14","open_session":{"id":"$openID","started_at":"$openStartedAt","source":"phone"},""" +
            """"today_seconds":13500,"week_seconds":86400,"presence":"working","stale":false}"""
    } else {
        """{"status":"ok","server_now":"2026-09-17T05:05:00Z","week_start":"2026-09-14","open_session":null,"today_seconds":0,"week_seconds":3600,"presence":"off_work","stale":false}"""
    }

    fun route(r: RecordedRequest): Reply? = when (r.rpcName) {
        ServerModeFixtures.APP_BOOTSTRAP ->
            Reply.Json(if (personWork) ServerModeFixtures.appBootstrapGroup else ServerModeFixtures.appBootstrapGroup.replace("\"person_work\":true", "\"person_work\":false"))
        ServerModeFixtures.TEAM_MINE -> Reply.Json(
            if (hasGroup) ServerModeFixtures.teamMineGroup else """{"status":"ok","mode":"group","teams":[],"requests_out":[]}""",
        )
        "my_work_state" -> Reply.Json(myWork())
        "team_status_board" -> Reply.Json(
            """{"status":"ok","team":{"team_id":"team-1","name":"아잉 데모팀","weekly_goal_hours":40,"member_count":1,"my_role":"member"},"week_start":"2026-09-14",""" +
                """"now":"2026-09-17T05:05:00Z","members":[]}""",
        )
        "app_user_directory" -> Reply.Json("[]")
        "work_phone_start" -> start.also { if (opensOnStart) working = true }
        "work_phone_stop" -> stop
        "work_phone_touch" -> touch
        else -> null
    }
}

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneWorkGroupTest {
    private fun TestScope.rig(server: PhoneGroupWorkServer = PhoneGroupWorkServer()): PhoneHarness {
        val h = PhoneHarness(this) { server.route(it) }
        h.serverMode = TestServerMode.group
        h.signIn()
        h.app.now.refresh()
        advanceUntilIdle()
        h.markRequests()
        return h
    }

    private fun bodyOf(r: RecordedRequest): JsonObject = if (r.bodyText.isEmpty()) JsonObject(emptyMap()) else Json.parseToJsonElement(r.bodyText).jsonObject

    /** 폰 근무 쓰기: RPC 셋만 · 본문에 팀 키 없음 · 근무 표 직접 쓰기 0. */
    private fun assertPersonKeyedWrites(h: PhoneHarness) {
        val writes = h.server.requests.filter { it.method != "GET" && it.path.startsWith("/rest/v1/work_") }
        assertEquals(emptyList(), writes.map { it.key }, "폰은 근무 표에 직접 쓰지 않는다(on_conflict 키를 고르지 않는다)")
        for (r in h.server.requests.filter { it.rpcName?.startsWith("work_phone_") == true }) {
            val keys = bodyOf(r).keys
            assertTrue(keys.none { it.contains("team") }, "${r.rpcName} 본문에 팀 키가 있다: ${r.bodyText}")
            assertTrue(keys.all { it == "p_session_id" }, "${r.rpcName} 본문 키: $keys")
        }
    }

    @Test
    fun personalStartsInGroupModeAndBothGatesAgree() = runTest {
        val h = rig(PhoneGroupWorkServer().apply { opensOnStart = true })
        val now = h.app.now
        val work = h.app.work
        assertTrue(now.isGroupMode)
        assertTrue(now.isPersonal)
        assertFalse(now.hasNoTeam, "화면의 무소속(합류 카드) 갈래가 서지 않는다 — 짝 게이트의 화면 몫")
        assertTrue(work.showsWorkControl, "스토어 문: 개인도 근무 단추가 선다")
        assertFalse(work.showsDisabledWorkControlForNoTeam)
        assertFalse(work.isMyWorkOpen)

        work.clockIn()
        advanceUntilIdle()
        assertEquals(1, h.count("work_phone_start"), "개인도 서버에 시작을 보낸다(팀 없이 시작 — Phase A)")
        assertEquals(NowText.workStarted, now.workNotice)
        assertEquals(1, h.count("my_work_state"), "시작 뒤 내 근무를 다시 읽는다")
        assertEquals(0, h.count("team_status_board"), "개인은 현황이 없다")
        assertPersonKeyedWrites(h)
        h.assertClean()
    }

    @Test
    fun legacyTeamlessStaysBlockedLikeVersion9() = runTest {
        val h = PhoneHarness(this) { r ->
            when {
                r.path == "/rest/v1/memberships" -> Reply.Json("[]")
                r.rpcName == "app_user_directory" -> Reply.Json("[]")
                else -> null
            }
        }
        h.signIn()
        h.app.now.refresh()
        advanceUntilIdle()
        h.markRequests()
        assertFalse(h.app.now.isGroupMode)
        assertTrue(h.app.now.hasNoTeam)
        assertFalse(h.app.work.showsWorkControl)
        assertTrue(h.app.work.showsDisabledWorkControlForNoTeam)
        h.app.work.clockIn()
        advanceUntilIdle()
        assertEquals(0, h.count("work_phone_start"), "legacy 는 팀이 없으면 막는다(A-14)")
        assertEquals(NowText.workNeedsTeam, h.app.now.workNotice)
        assertEquals(0, h.count("my_work_state"), "legacy 는 새 RPC 를 부르지 않는다")
        h.assertClean()
    }

    @Test
    fun resumedStartSaysContinueAndElapsedRunsFromTheOldStart() = runTest {
        val server = PhoneGroupWorkServer()
        val h = rig(server)
        // 4분 전에 끝낸 세션을 서버가 되열었다(같은 id · 옛 started_at).
        server.start = Reply.Json("""{"status":"ok","session":{"id":"MWS-OPEN","started_at":"2026-09-17T01:20:00Z","origin":"phone"},"resumed":true,"check_after_seconds":9000}""")
        server.working = true
        h.app.work.clockIn()
        advanceUntilIdle()
        assertEquals(NowText.workResumed, h.app.now.workNotice)
        assertEquals("방금 끝낸 근무에 이어서 기록해요", h.app.now.workNotice)
        val card = assertNotNull(h.app.now.myCard(h.now()))
        assertEquals(SwiftISO8601.parse("2026-09-17T01:20:00Z"), card.sessionStartedAt, "경과는 옛 started_at 부터")
        val fetchedAt = assertNotNull(h.app.now.myWorkFetchedAt)
        assertEquals(13_500 + h.now().timeIntervalSince(fetchedAt).toInt(), card.todaySeconds, "서버 초 + 받은 뒤 흐른 시간")
        assertEquals("mws-open", h.app.now.phoneSession?.id)
        assertTrue(h.app.work.isMyWorkOpen)
        assertEquals(NowWorkOrigin.phone, h.app.work.myWorkOrigin, "출처는 my_work_state.open_session.source")
        h.assertClean()
    }

    @Test
    fun stopSendsTheMyWorkStateOpenSessionID() = runTest {
        val server = PhoneGroupWorkServer().apply {
            hasGroup = true
            working = true
            openID = "MWS-OPEN"
        }
        val h = rig(server)
        assertTrue(h.app.work.isMyWorkOpen)
        assertNull(h.app.now.phoneSession, "아직 폰 RPC 응답이 없다 — id 는 my_work_state 에서")
        server.working = false
        h.app.work.clockOut()
        advanceUntilIdle()
        val stop = h.appRequests.single { it.rpcName == "work_phone_stop" }
        assertEquals("mws-open", bodyOf(stop)["p_session_id"]!!.jsonPrimitive.content, "종료 세션 id = my_work_state.open_session.id(소문자)")
        assertEquals(NowText.workStopped, h.app.now.workNotice)
        assertEquals(0, h.appRequests.count { it.path.startsWith("/rest/v1/work_") }, "group 에서 work_* 직접 GET 0회")
        h.assertClean()
    }

    @Test
    fun noTeamStatusIsStillDecodedForPrePhaseAServers() = runTest {
        val server = PhoneGroupWorkServer()
        val h = rig(server)
        server.start = Reply.Json("""{"status":"no_team"}""")
        h.app.work.clockIn()
        advanceUntilIdle()
        assertEquals(1, h.count("work_phone_start"))
        // 〔WP-19〕 그룹 화면 문이 열린 group 이라 '그룹' 낱말(DV-09) — 뜻은 같다(소속이 있어야 시작).
        assertEquals("그룹에 들어가면 근무를 시작할 수 있어요", h.app.now.workNotice, "Phase A 전 서버의 no_team 은 그 뜻으로 말한다")
        assertEquals(NowText.workNeeds(group = true), h.app.now.workNotice)
        h.assertClean()
    }

    @Test
    fun personWorkFlagTrueAndFalseKeepTheSamePhoneWriteKeys() = runTest {
        val shapes = mutableListOf<List<Pair<String?, Set<String>>>>()
        for (flag in listOf(true, false)) {
            val server = PhoneGroupWorkServer().apply {
                hasGroup = true
                personWork = flag
            }
            val h = rig(server)
            assertEquals(flag, h.app.context.serverGate.state.gates.personWorkKeys, "features.person_work 를 그대로 읽는다(◇41)")
            h.app.work.clockIn()
            advanceUntilIdle()
            server.working = true
            h.clockShift += 61.0
            h.app.work.appDidBecomeActive()
            advanceUntilIdle()
            h.app.now.refresh()
            advanceUntilIdle()
            h.app.work.clockOut()
            advanceUntilIdle()
            val sent = h.appRequests.filter { it.rpcName?.startsWith("work_phone_") == true }
            assertEquals(listOf("work_phone_start", "work_phone_touch", "work_phone_stop"), sent.map { it.rpcName }, "person_work=$flag")
            assertPersonKeyedWrites(h)
            shapes += sent.map { it.rpcName to bodyOf(it).keys }
            h.assertClean()
        }
        assertEquals(shapes[0], shapes[1], "person_work 참/거짓이 폰 근무 쓰기 모양을 바꾸지 않는다(폰은 사람 단위 RPC 만)")
        assertEquals(listOf<Pair<String?, Set<String>>>("work_phone_start" to emptySet(), "work_phone_touch" to emptySet(), "work_phone_stop" to setOf("p_session_id")), shapes[0])
    }
}
