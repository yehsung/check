// 계약: server-contract.md §3-2 team_mine · §4 · §13-6 A·B · §13-7 · checkcore-group-layer.md §1-3 · §4-2 (g1)
// 〔판 10 · WP-03〕 SessionStore.refreshProfile — team_mine 합본(legacy 만 옛 길로 접음) · 옛 칸이 고른 그룹에서 끌려 나옴 · 늦은 답 · 고르기 저장.
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.session.SessionFixtures.membershipOK
import com.yehsung.aingcheck.core.session.SessionFixtures.registerOK
import com.yehsung.aingcheck.core.session.SessionFixtures.releaseOK
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.testkit.mock.PhoneForbiddenCalls
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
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
class SessionProfileGroupsTest {
    /** team_mine 한 줄(legacy 도 같은 모양 — §13-6 B: invite 는 그룹원 모두에게, link 는 ◇38 주소). */
    private fun row(id: String, name: String, goal: Int = 40, role: String = "member"): String =
        """{"team_id":"$id","name":"$name","role":"$role","visibility":"public","join_policy":"open","admin_managed":false,""" +
            """"member_count":3,"member_cap":50,"weekly_goal_hours":$goal,"joined_at":"2026-11-01T00:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},""" +
            """"invite":{"code":"ABCD1234","expires_at":null,"max_uses":null,"uses":0,"link":"https://aing-check.vercel.app/g/ABCD1234"},""" +
            """"pending_requests":0,"chat_unread":0,"invite_by_members":true}"""

    private fun mine(mode: String, vararg rows: String, requestsOut: String = "[]"): Reply =
        Reply.Json("""{"status":"ok","mode":"$mode","teams":[${rows.joinToString(",")}],"requests_out":$requestsOut}""")

    private class Server(var teamMine: Reply? = null, var memberships: Reply = membershipOK)

    private fun TestScope.signedIn(server: Server, mode: TestServerMode = TestServerMode.legacy, cachedGroupMode: Boolean = false): SessionHarness {
        val h = SessionHarness(this) { r: RecordedRequest ->
            when {
                r.rpcName == "client_release" -> releaseOK
                r.rpcName == "register_device_fcm" -> registerOK
                r.rpcName == ServerModeFixtures.TEAM_MINE -> server.teamMine
                r.path == "/rest/v1/memberships" -> server.memberships
                else -> null
            }
        }
        h.server.serverMode = mode
        h.seed(access = h.jwtIn(3600.0, "a"), refresh = "r0")
        if (cachedGroupMode) {
            // 지난 실행의 이 계정 app_bootstrap 저장본(group) — 로그인 직후 소속 읽기 전에 모드가 선다.
            h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"user-1","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        }
        return h
    }

    @Test
    fun legacyTeamMineSameShapeFillsGroupsAndDerivedTeamFields(): Unit = runTest {
        val server = Server(teamMine = mine("legacy", row("team-1", "아잉 데모팀", goal = 50, role = "owner")))
        val h = signedIn(server)
        h.store.launch()
        advanceUntilIdle()
        val profile = h.store.profile!!
        assertEquals(listOf("team-1"), profile.groups.map { it.teamId })
        assertEquals("team-1", profile.selectedGroupID, "기본 = 처음 든 그룹")
        assertTrue(profile.groupsLoaded)
        // 옛 칸(읽기 전용)은 고른 그룹에서 — 다른 스토어(지금 · 나 · 순위)가 그대로 컴파일 · 동작한다.
        assertEquals("team-1", profile.teamID)
        assertEquals("아잉 데모팀", profile.teamName)
        assertEquals(50L, profile.teamGoalHours)
        assertEquals("owner", profile.teamRole)
        assertEquals("https://aing-check.vercel.app/g/ABCD1234", profile.selectedGroup?.invite?.link, "서버 link 를 그대로 쥔다(◇38)")
        assertEquals(0, h.server.count("/rest/v1/memberships"), "team_mine 이 답하면 옛 길을 부르지 않는다")
        h.assertClean()
    }

    @Test
    fun legacyMissingTeamMineFoldsToMembershipWithOldValues(): Unit = runTest {
        val server = Server(teamMine = null) // 하네스 기본 = 함수 없음(404 · PGRST202)
        val h = signedIn(server)
        h.store.launch()
        advanceUntilIdle()
        val profile = h.store.profile!!
        assertEquals("테스트팀", profile.teamName)
        assertEquals(40L, profile.teamGoalHours)
        assertEquals("member", profile.teamRole)
        assertEquals(listOf("team-1"), profile.groups.map { it.teamId })
        assertEquals(1, h.server.count("/rest/v1/rpc/team_mine"))
        assertEquals(1, h.server.count("/rest/v1/memberships"), "legacy 함수 없음 → 옛 길 한 번")
        h.assertClean()
    }

    @Test
    fun legacyNotEnabledAlsoFoldsAndNoMembershipMeansPersonal(): Unit = runTest {
        val server = Server(teamMine = Reply.Json("""{"status":"not_enabled"}"""), memberships = Reply.Json("[]"))
        val h = signedIn(server)
        h.store.launch()
        advanceUntilIdle()
        val profile = h.store.profile!!
        assertTrue(profile.groupsLoaded)
        assertEquals(emptyList(), profile.groups)
        assertNull(profile.selectedGroupID, "그룹이 없으면 개인")
        assertNull(profile.teamID)
        assertEquals(1, h.server.count("/rest/v1/memberships"))
        h.assertClean()
    }

    @Test
    fun groupModeNeverFoldsToMembership(): Unit = runTest {
        val server = Server(teamMine = Reply.Json(ServerModeFixtures.teamMineMissingBody, 404))
        val h = signedIn(server, TestServerMode.group, cachedGroupMode = true)
        h.store.launch()
        advanceUntilIdle()
        assertTrue(h.store.serverGate.state.isGroupMode)
        assertFalse(h.store.profile!!.groupsLoaded, "group 에서 함수가 없으면 모름 — 옛 길로 접지 않는다")
        assertEquals(ProfileRefreshResult.Failed, h.store.refreshProfile())
        assertEquals(0, h.server.count("/rest/v1/memberships"), "group 에서 memberships 0회")
        assertEquals(emptyList(), PhoneForbiddenCalls.violations(h.server.requests, TestServerMode.group))
        h.assertClean()
    }

    @Test
    fun failureKeepsPreviousGroups(): Unit = runTest {
        val server = Server(teamMine = mine("group", row("g-a", "가"), row("g-b", "나")))
        val h = signedIn(server, TestServerMode.group, cachedGroupMode = true)
        h.store.launch()
        advanceUntilIdle()
        assertEquals(listOf("g-a", "g-b"), h.store.profile!!.groups.map { it.teamId })
        server.teamMine = Reply.Json("""{"message":"upstream"}""", 503)
        assertEquals(ProfileRefreshResult.Failed, h.store.refreshProfile())
        assertEquals(listOf("g-a", "g-b"), h.store.profile!!.groups.map { it.teamId }, "일시 실패는 앞 값을 지운다 — 깜박임")
        server.teamMine = Reply.Json("""{"status":"unauthorized"}""")
        assertEquals(ProfileRefreshResult.Failed, h.store.refreshProfile(), "모르는 status 도 모름")
        assertEquals("g-a", h.store.profile!!.selectedGroupID)
        h.assertClean()
    }

    @Test
    fun laterStartedReadWinsOverEarlierLateResponse(): Unit = runTest {
        val server = Server(teamMine = mine("group", row("g-a", "가")))
        val h = signedIn(server, TestServerMode.group, cachedGroupMode = true)
        h.store.launch()
        advanceUntilIdle()
        val gate = CompletableDeferred<Unit>()
        server.teamMine = Reply.Gate(gate, mine("group", row("g-old", "옛")))
        val first = async { h.store.refreshProfile() }
        runCurrent()
        server.teamMine = mine("group", row("g-new", "새"))
        val second = async { h.store.refreshProfile() }
        runCurrent()
        assertEquals(ProfileRefreshResult.Applied(VanishedSelection("g-a", "가", "g-new", "새")), second.await())
        gate.complete(Unit)
        assertEquals(ProfileRefreshResult.Skipped, first.await(), "먼저 떠나 늦게 온 답은 버린다")
        assertEquals(listOf("g-new"), h.store.profile!!.groups.map { it.teamId })
        h.assertClean()
    }

    @Test
    fun selectGroupPersistsPerAccountAndRejectsUnknown(): Unit = runTest {
        val server = Server(teamMine = mine("group", row("g-a", "가"), row("g-b", "나"), row("g-c", "다")))
        val h = signedIn(server, TestServerMode.group, cachedGroupMode = true)
        val applied = mutableListOf<String?>()
        h.store.onProfileApplied = { p, _ -> applied += p.selectedGroupID }
        h.store.launch()
        advanceUntilIdle()
        assertEquals("g-a", h.store.profile!!.selectedGroupID)
        assertNull(h.prefs.getString(SessionPrefsKeys.selectedGroup("user-1")), "기본(처음 든 그룹)은 적지 않는다")
        assertFalse(h.store.selectGroup("g-zzz"), "내 목록에 없는 그룹은 못 고른다")
        assertTrue(h.store.selectGroup("g-b"))
        assertEquals("g-b", h.store.profile!!.selectedGroupID)
        assertEquals("나", h.store.profile!!.teamName, "옛 칸도 고른 그룹을 따른다")
        assertEquals("g-b", h.prefs.getString(SessionPrefsKeys.selectedGroup("user-1")))
        assertFalse(SessionPrefsKeys.selectedGroup("user-1") in SessionPrefsKeys.userScopedKeys, "계정별 기기 값 — 로그아웃해도 남는다")
        // 다시 읽어도 고른 그룹 그대로.
        assertTrue(h.store.refreshProfile() is ProfileRefreshResult.Applied)
        assertEquals("g-b", h.store.profile!!.selectedGroupID)
        assertEquals(listOf<String?>("g-a", "g-b", "g-b"), applied.toList(), "적힐 때마다 고리(읽기 · 고르기 · 다시 읽기)")
        h.assertClean()
    }

    @Test
    fun storedSelectionSurvivesRelaunchAndVanishedStoredSelectionIsCleared(): Unit = runTest {
        val server = Server(teamMine = mine("group", row("g-a", "가"), row("g-b", "나")))
        val h = signedIn(server, TestServerMode.group, cachedGroupMode = true)
        h.prefs.putString(SessionPrefsKeys.selectedGroup("user-1"), "g-b")
        h.store.launch()
        advanceUntilIdle()
        assertEquals("g-b", h.store.profile!!.selectedGroupID, "지난 실행에 고른 그룹")

        // 다음 실행 — 그 사이 g-b 에서 내보내졌다.
        val next = SessionHarness(this, vault = h.vault, prefs = h.prefs) { r ->
            when {
                r.rpcName == "client_release" -> releaseOK
                r.rpcName == "register_device_fcm" -> registerOK
                r.rpcName == ServerModeFixtures.TEAM_MINE -> mine("group", row("g-a", "가"))
                else -> null
            }
        }
        next.server.serverMode = TestServerMode.group
        var vanished: VanishedSelection? = null
        next.store.onProfileApplied = { _, v -> if (v != null) vanished = v }
        next.store.launch()
        advanceUntilIdle()
        assertEquals("g-a", next.store.profile!!.selectedGroupID, "사라지면 처음 든 그룹")
        assertEquals(VanishedSelection("g-b", null, "g-a", "가"), vanished, "실행 직후엔 앞 목록이 없어 이름 모름")
        assertNull(h.prefs.getString(SessionPrefsKeys.selectedGroup("user-1")), "사라진 저장본은 지운다")
        next.assertClean()
    }

    @Test
    fun signOutDuringReadSkipsTheLateAnswer(): Unit = runTest {
        val server = Server(teamMine = mine("legacy", row("team-1", "아잉 데모팀")))
        val h = SessionHarness(this) { r ->
            when {
                r.rpcName == "client_release" -> releaseOK
                r.rpcName == "register_device_fcm" -> registerOK
                r.rpcName == ServerModeFixtures.TEAM_MINE -> server.teamMine
                r.rpcName == "unregister_device" -> Reply.Json("""{"status":"ok","removed":true}""")
                r.path == "/auth/v1/logout" -> Reply.Json("{}")
                else -> null
            }
        }
        h.seed(access = h.jwtIn(3600.0, "a"), refresh = "r0")
        h.store.launch()
        advanceUntilIdle()
        val gate = CompletableDeferred<Unit>()
        server.teamMine = Reply.Gate(gate, mine("legacy", row("team-2", "다른팀")))
        val late = async { h.store.refreshProfile() }
        runCurrent()
        h.store.signOut()
        gate.complete(Unit)
        assertEquals(ProfileRefreshResult.Skipped, late.await())
        assertNull(h.store.profile)
        advanceUntilIdle()
        h.assertClean()
    }
}
