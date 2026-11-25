// 계약: server-contract.md §3-2 team_mine · §5-1 team · §13-6 A·B · §13-7 · checkcore-group-layer.md §1-3 · §4-2 (g1)
// 〔판 10 · WP-03〕 그룹 소속 스토어: legacy team_mine 같은 모양 · group 0/1/5 그룹 · 계정별 고른 그룹 · 사라진 고른 그룹 → 첫 그룹/개인 + 한 줄 ·
// team 신호 → 다시 읽기(합치기) · legacy PGRST202 → memberships · group 에서 memberships 0회 · requests_out · 로그아웃 비움.
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.session.ServerGateRecheckReason
import com.yehsung.aingcheck.core.session.SessionPrefsKeys
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.testkit.mock.PhoneForbiddenCalls
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class GroupsStoreTest {
    private fun row(id: String, name: String, role: String = "member"): String =
        """{"team_id":"$id","name":"$name","role":"$role","visibility":"public","join_policy":"open","admin_managed":false,""" +
            """"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-11-01T00:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,""" +
            """"pending_requests":0,"chat_unread":0,"invite_by_members":false}"""

    private fun mine(mode: String, rows: List<String>, requestsOut: String = "[]"): Reply =
        Reply.Json("""{"status":"ok","mode":"$mode","teams":[${rows.joinToString(",")}],"requests_out":$requestsOut}""")

    private fun groupsOf(n: Int): List<String> = (1..n).map { row("g-$it", "그룹$it") }

    /** 하네스 + 스토어(group 이면 지난 실행의 app_bootstrap 저장본을 심어 로그인 직후부터 group 으로 선다). */
    private suspend fun TestScope.make(
        mode: TestServerMode,
        teamMine: () -> Reply?,
        user: String = StoreHarness.ME,
        extra: (RecordedRequest) -> Reply? = { null },
    ): Pair<StoreHarness, GroupsStore> {
        val h = StoreHarness(this) { r -> if (r.rpcName == ServerModeFixtures.TEAM_MINE) teamMine() else extra(r) }
        h.serverMode = mode
        if (mode == TestServerMode.group) {
            h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$user","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        }
        val store = GroupsStore(h.context, h.storeScope)
        h.signIn(user)
        return h to store
    }

    private fun StoreHarness.memberships(): Int = server.requests.count { it.path == "/rest/v1/memberships" }
    private fun StoreHarness.teamMines(): Int = server.requests.count { it.rpcName == ServerModeFixtures.TEAM_MINE }

    // ---------------------------------------------------------------- legacy

    @Test
    fun legacyTeamMineSameShapeIsUsedAndGroupUiStaysClosed(): Unit = runTest {
        val (h, store) = make(TestServerMode.legacy, { mine("legacy", listOf(row("team-1", "아잉 데모팀", role = "owner"))) })
        assertTrue(store.hasLoaded)
        assertEquals(listOf("team-1"), store.groups.map { it.teamId })
        assertEquals("team-1", store.selectedGroupID)
        assertEquals("아잉 데모팀", store.selectedGroup?.name)
        assertEquals("아잉 데모팀", h.session.profile?.teamName, "옛 칸 — 나 탭 legacy 팀 줄이 그대로 읽는다")
        assertFalse(store.isOpen, "legacy = 그룹 화면 문 닫힘")
        assertEquals(0, h.memberships(), "team_mine 이 답하면 옛 길 없음")
        assertEquals(1, h.teamMines(), "로그인 직후 한 번(세션이 읽는다 — 스토어가 또 부르지 않는다)")
        h.assertClean()
    }

    @Test
    fun legacyMissingFunctionFallsBackToMembership(): Unit = runTest {
        val (h, store) = make(TestServerMode.legacy, { null }) // 하네스 기본 = 함수 없음(PGRST202)
        assertEquals(listOf("team-1"), store.groups.map { it.teamId })
        assertEquals("아잉 데모팀", store.selectedGroup?.name)
        assertEquals(40L, store.selectedGroup?.weeklyGoalHours)
        assertEquals(1, h.memberships(), "legacy PGRST202 → memberships 한 번")
        // 앞으로 올 때 다시 읽는다 — 같은 접기.
        store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(2, h.teamMines())
        assertEquals(2, h.memberships())
        h.assertClean()
    }

    @Test
    fun legacySelectionChangeRaisesNoNotice(): Unit = runTest {
        var rows = listOf(row("team-1", "옛팀"))
        val (h, store) = make(TestServerMode.legacy, { mine("legacy", rows) })
        rows = listOf(row("team-2", "새팀"))
        store.handleTeamSignal()
        advanceUntilIdle()
        assertEquals("team-2", store.selectedGroupID)
        assertNull(store.notice, "legacy 에서는 그룹이 보이지 않는다 — 한 줄도 없다")
        h.assertClean()
    }

    // ---------------------------------------------------------------- group

    @Test
    fun groupModeZeroOneAndFiveGroups(): Unit = runTest {
        for (n in listOf(0, 1, 5)) {
            val (h, store) = make(TestServerMode.group, { mine("group", groupsOf(n)) })
            assertTrue(store.isOpen, "group · groups_ui")
            assertEquals(n, store.groups.size)
            assertEquals((1..n).map { "g-$it" }, store.groups.map { it.teamId }, "서버 순서(처음 든 그룹 먼저)")
            if (n == 0) {
                assertTrue(store.isPersonal)
                assertNull(store.selectedGroupID, "그룹이 없으면 개인")
            } else {
                assertFalse(store.isPersonal)
                assertEquals("g-1", store.selectedGroupID, "기본 = 처음 든 그룹")
            }
            assertEquals(0, h.memberships(), "group 에서 memberships 0회")
            assertEquals(emptyList(), PhoneForbiddenCalls.violations(h.server.requests, TestServerMode.group), "n=$n")
            h.assertClean()
        }
    }

    @Test
    fun groupModeMissingTeamMineNeverTouchesMemberships(): Unit = runTest {
        var reply: Reply? = mine("group", groupsOf(2))
        val (h, store) = make(TestServerMode.group, { reply })
        reply = Reply.Json(ServerModeFixtures.teamMineMissingBody, 404)
        store.refresh()
        advanceUntilIdle()
        assertTrue(store.lastRefreshFailed)
        assertEquals(listOf("g-1", "g-2"), store.groups.map { it.teamId }, "실패는 앞 값 유지")
        assertEquals(0, h.memberships())
        assertEquals(emptyList(), PhoneForbiddenCalls.violations(h.server.requests, TestServerMode.group))
        h.assertClean()
    }

    @Test
    fun selectionIsPerAccountOnThisDevice(): Unit = runTest {
        val other = "00000000-0000-4000-8000-0000000000aa"
        var current = StoreHarness.ME
        val (h, store) = make(TestServerMode.group, {
            if (current == StoreHarness.ME) mine("group", groupsOf(3)) else mine("group", listOf(row("o-1", "남1"), row("o-2", "남2")))
        })
        assertTrue(store.select("g-2"))
        assertEquals("g-2", store.selectedGroupID)
        assertFalse(store.select("o-1"), "내 목록에 없는 그룹")
        assertEquals("g-2", h.prefs.getString(SessionPrefsKeys.selectedGroup(StoreHarness.ME)))

        // 다른 계정 — 앞 계정이 고른 값이 새지 않는다(기본 = 처음 든 그룹).
        h.session.signOut()
        advanceUntilIdle()
        store.reset()
        assertEquals(emptyList(), store.groups)
        current = other
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$other","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        h.signInAs(other)
        assertEquals("o-1", store.selectedGroupID)

        // 다시 처음 계정 — 이 기기에 남긴 그 계정의 고른 그룹.
        h.session.signOut()
        advanceUntilIdle()
        store.reset()
        current = StoreHarness.ME
        h.signInAs(StoreHarness.ME)
        assertEquals("g-2", store.selectedGroupID)
        assertEquals("그룹2", h.session.profile?.teamName, "옛 칸도 고른 그룹")
        h.assertClean()
    }

    @Test
    fun vanishedSelectionFallsBackToFirstGroupThenPersonalWithOneLine(): Unit = runTest {
        var rows = groupsOf(3)
        val (h, store) = make(TestServerMode.group, { mine("group", rows) })
        assertTrue(store.select("g-2"))
        // 실시간 team(내보내짐) → 다시 읽기 → g-2 가 사라졌다.
        rows = listOf(row("g-1", "그룹1"), row("g-3", "그룹3"))
        store.handleTeamSignal()
        advanceUntilIdle()
        assertEquals("g-1", store.selectedGroupID, "사라지면 처음 든 그룹")
        assertEquals("‘그룹2’ 그룹에서 나가게 됐어요 · ‘그룹1’ 그룹을 보여 드려요", store.notice)
        assertNull(h.prefs.getString(SessionPrefsKeys.selectedGroup(StoreHarness.ME)), "사라진 저장본은 지운다")
        store.dismissNotice()
        assertNull(store.notice)
        // 그룹이 모두 사라지면 개인.
        rows = emptyList()
        store.handleTeamSignal()
        advanceUntilIdle()
        assertTrue(store.isPersonal)
        assertNull(store.selectedGroupID)
        assertEquals("‘그룹1’ 그룹에서 나가게 됐어요 · 개인으로 돌아왔어요", store.notice)
        h.assertClean()
    }

    /**
     * 켜는 날 방송(app_config) → 서버 문 재확인 → 다시 읽기: 옛 팀은 보관되고(§6-3 S1) 소마 그룹이 선다. 문이 열린 뒤에 읽어도 이것은 '그룹에서
     * 나가게 됐어요'가 아니다 — 79명 모두에게 엉뚱한 한 줄이 뜨지 않게.
     */
    @Test
    fun switchDayTransitionRaisesNoNotice(): Unit = runTest {
        var mode = "legacy"
        var rows = listOf(row("team-1", "아잉 데모팀"))
        val (h, store) = make(TestServerMode.legacy, { mine(mode, rows) })
        assertEquals("team-1", store.selectedGroupID)
        assertFalse(store.isOpen)

        h.serverMode = TestServerMode.group
        mode = "group"
        rows = listOf(row("soma", "소마"))
        h.session.recheckServerGate(ServerGateRecheckReason.appConfig)?.join()
        store.serverGateDidChange()
        advanceUntilIdle()
        assertTrue(store.isOpen, "방송 뒤 문이 열렸다")
        assertEquals("soma", store.selectedGroupID, "새 목록의 처음 든 그룹")
        assertNull(store.notice, "모드가 바뀐 날의 목록 바뀜은 나가게 된 것이 아니다")
        h.assertClean()
    }

    @Test
    fun teamSignalsWhileReadingCoalesceIntoOneMoreRead(): Unit = runTest {
        var gate: CompletableDeferred<Unit>? = null
        val (h, store) = make(TestServerMode.group, {
            val g = gate
            if (g == null) mine("group", groupsOf(1)) else Reply.Gate(g, mine("group", groupsOf(2)))
        })
        val before = h.teamMines()
        gate = CompletableDeferred()
        store.handleTeamSignal()
        runCurrent()
        assertTrue(store.isRefreshing)
        store.handleTeamSignal()
        store.handleTeamSignal()
        val g = gate!!
        gate = null
        g.complete(Unit)
        advanceUntilIdle()
        assertEquals(before + 2, h.teamMines(), "도는 바퀴 하나 + 끝난 뒤 한 번(신호 둘을 합친다)")
        assertFalse(store.isRefreshing)
        assertEquals(1, store.groups.size, "마지막 바퀴의 답")
        h.assertClean()
    }

    @Test
    fun requestsOutAreExposed(): Unit = runTest {
        val (h, store) = make(TestServerMode.group, {
            mine("group", emptyList(), requestsOut = """[{"request_id":"r-1","team_id":"g-9","name":"기다리는 그룹","created_at":"2026-12-01T03:00:00+00:00"}]""")
        })
        assertEquals(listOf("g-9"), store.requestsOut.map { it.teamId })
        assertEquals("기다리는 그룹", store.requestsOut.single().name)
        h.assertClean()
    }

    @Test
    fun resetOnSignOutClearsEverything(): Unit = runTest {
        var rows = groupsOf(2)
        val (h, store) = make(TestServerMode.group, { mine("group", rows) })
        assertTrue(store.select("g-2"))
        rows = groupsOf(1)
        store.handleTeamSignal()
        advanceUntilIdle()
        assertTrue(store.notice != null)
        h.session.signOut()
        advanceUntilIdle()
        store.reset()
        assertEquals(emptyList(), store.groups)
        assertNull(store.selectedGroupID)
        assertNull(store.notice)
        assertFalse(store.hasLoaded)
        assertNull(store.refresh(), "로그아웃이면 읽지 않는다")
        h.assertClean()
    }
}
