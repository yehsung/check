// 계약: server-contract.md §3-3 my_work_state · §13-6 A·L (g1) · WBS WP-06 '나 탭 기록' · AI-03
// 〔판 10 · WP-06〕 나 탭 기록 group 모드: 진행 중 세션 = my_work_state(팀 현황 GET 넷 0회) · 목표 = 고른 그룹 1인당 목표 · 공유 Codex 비율을 부르지 않고 1.0 ·
// legacy 때 저장한 비율은 group 첫 계산에서 버린다. legacy 쪽(비율 · 팀 현황)은 MeStoreLifecycleTest 가 판 9 그대로 잰다.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.testkit.mock.PhoneForbiddenCalls
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MeStoreRecordsGroupTest {
    private val sessions = MeFixtures.fixture("rest.work_sessions.get@limit=5000.json")
    private val settings = MeFixtures.fixture("rest.profiles.get@token_usage_collect.json")
    private val daily = """[{"day":"2026-09-15","device_id":"mac-1","claude_total":100,"codex_total":10,"codex_utc_total":10,"codex_account":1000},
                            {"day":"2026-09-16","device_id":"mac-1","claude_total":200,"codex_total":0,"codex_utc_total":0,"codex_account":null}]"""

    /** 나: 폰에서 03:05Z 부터 근무 중(데모 시각 05:05Z — 2시간째) · 신호 신선. */
    private fun myWork(stale: Boolean = false) =
        """{"status":"ok","server_now":"2026-09-17T05:05:00Z","week_start":"2026-09-14","open_session":{"id":"MWS-1","started_at":"2026-09-17T03:05:00Z","source":"phone"},""" +
            """"today_seconds":7200,"week_seconds":7200,"presence":"working","stale":$stale}"""

    private fun harness(scope: kotlinx.coroutines.test.TestScope, stale: Boolean = false) = MeHarness(scope) { r ->
        when {
            r.method == "GET" && r.path == "/rest/v1/work_sessions" -> MeReply.Json(sessions)
            r.method == "GET" && r.path == "/rest/v1/profiles" -> MeReply.Json(settings)
            r.method == "GET" && r.path == "/rest/v1/token_usage_device_daily" -> MeReply.Json(daily)
            r.rpcName == "my_work_state" -> MeReply.Json(myWork(stale))
            else -> null
        }
    }.apply { serverMode = TestServerMode.group }

    @Test
    fun groupRecordsUseMyWorkStateGroupGoalAndNoShareRatio() = runTest {
        val h = harness(this)
        // legacy 때 저장한 공유 비율 — group 첫 계산에서 버린다.
        h.prefs.putString("aing.me.codexShareRatio.user-1", "0.25")
        h.signIn()
        advanceUntilIdle()
        assertTrue(h.sessionStore.serverGate.state.isGroupMode)

        h.store.launch { h.store.loadRecords() }
        advanceUntilIdle()
        assertTrue(h.store.recordsState.hasLoaded)
        assertEquals(1, h.server.count("my_work_state"), "진행 중 세션 = my_work_state")
        assertEquals(0, h.server.count("token_usage_board"), "group 은 공유 Codex 비율을 부르지 않는다(AI-03)")
        assertNull(h.store.tokenShareRatio)
        assertNull(h.prefs.getString("aing.me.codexShareRatio.user-1"), "옛 저장 비율은 버린다")
        // 비율 1.0: 계정 버킷 1000 을 그대로 — claude 100 + Codex 1000 + 다음 날 claude 200.
        assertEquals(1_300L, h.store.tokenGrid.totalTokens)
        assertEquals(SwiftISO8601.parse("2026-09-17T03:05:00Z")!!.timeIntervalSince1970, h.store.rhythmLiveStart, "진행 중 세션 시작이 리듬에 얹힌다")
        assertEquals(40L * 3600, assertNotNull(h.store.retroForDisplay).goalSeconds, "목표 = 고른 그룹(team-1) 1인당 40시간")
        assertNotNull(MeText.retroChip(assertNotNull(h.store.retroForDisplay)), "그룹이 있으면 목표 칩이 선다")
        assertFalse(h.store.isPersonalRecords)
        val old = h.server.requests.filter { (it.method == "GET" && it.path.startsWith("/rest/v1/work_statuses")) || it.path == "/rest/v1/memberships" }
        assertEquals(emptyList(), old.map { it.key }, "팀 현황 GET 넷 · 멤버십 끼워 읽기 0회")
        assertEquals(emptyList(), PhoneForbiddenCalls.violations(h.server.requests, TestServerMode.group), "group 그물")
        h.assertClean()
    }

    // 없으면: group 모드 개인(그룹 0개)의 나 탭 회고가 판 9 무소속 기본 목표 60시간으로 '목표의 N%' 칩을 그린다 — 지금 탭 개인 카드 · 위젯은 목표 없이
    //         시간만 말하는데 나 탭만 지어낸 목표를 말한다.
    @Test
    fun personalRecordsHaveNoGoal() = runTest {
        val h = harness(this)
        h.teamMineBody = """{"status":"ok","mode":"group","requests_out":[],"teams":[]}"""
        h.signIn()
        advanceUntilIdle()
        assertTrue(h.sessionStore.serverGate.state.isGroupMode)
        assertTrue(h.sessionStore.profile?.groupsLoaded == true && h.sessionStore.profile?.groups.isNullOrEmpty(), "소속을 읽었고 그룹이 없다")
        assertTrue(h.store.isPersonalRecords)

        h.store.launch { h.store.loadRecords() }
        advanceUntilIdle()
        assertTrue(h.store.recordsState.hasLoaded)
        val stored = assertNotNull(h.store.retro, "지난주 세션이 있다")
        assertEquals(0L, stored.goalSeconds, "계산부터 목표 없이(지어낸 60시간 없음)")
        val retro = assertNotNull(h.store.retroForDisplay)
        assertEquals(0L, retro.goalSeconds)
        assertFalse(retro.metGoal, "목표가 없으면 '달성'도 없다")
        assertNull(MeText.retroChip(retro), "목표 없는 회고는 % 칩이 없다 — 시간만")
        assertEquals(MeText.retroHeadline(retro), com.yehsung.aingcheck.core.rules.format.MenuBarStatusFormatter.hoursMinutes(retro.totalSeconds))
        assertEquals(1, h.server.count("my_work_state"), "개인도 내 근무는 my_work_state")
        assertEquals(emptyList(), PhoneForbiddenCalls.violations(h.server.requests, TestServerMode.group), "group 그물")
        h.assertClean()
    }

    @Test
    fun staleOpenSessionIsNotCountedToNow() = runTest {
        val h = harness(this, stale = true)
        h.signIn()
        advanceUntilIdle()
        h.store.launch { h.store.loadRecords() }
        advanceUntilIdle()
        assertTrue(h.store.recordsState.hasLoaded)
        assertNull(h.store.rhythmLiveStart, "끊긴 세션은 now 까지 세지 않는다")
        assertEquals(emptyList(), PhoneForbiddenCalls.violations(h.server.requests, TestServerMode.group))
        h.assertClean()
    }
}
