// 계약: server-contract.md §13 ◇38(초대 링크 = https://aing-check.vercel.app/g/<코드> 하나) · ◇39(켜기 전 team_preview = not_enabled · 숨김 계정은
//       Phase B 부터 로그인 뒤 미리보기) · §13-6 A(legacy 동안 옛 길) · WBS WP-13 · A-30
// 〔판 10 · WP-13〕 폰 앱 모델의 초대 링크 · 그룹 라우트: 로그아웃(실행 복원 · 로그인 화면)에도 링크를 쥐고 → 로그인 뒤 서버 문 재확인을 기다려 → 문이 열렸으면
// 들어가기 시트, 닫혔으면 지금 탭(무소속 = 판 9 합류 카드에 코드 · 팀이 있으면 '곧 열려요' 한 줄). 그룹 라우트는 문이 닫혀 있으면 지금 탭으로 접는다.
// 계약: server-contract.md §13-7 (team_preview team.id · team.is_member — 11-26 서버 안정화 더함) — WP-22: 링크로 연 시트도 같은 규칙(ok + is_member →
//   '이미 든 그룹이에요 [열기]'를 서버 id 로 · 들어가기 0회).
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.session.SessionPhase
import com.yehsung.aingcheck.core.stores.groups.GroupAlreadyMember
import com.yehsung.aingcheck.core.stores.groups.GroupJoinStore
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.feature.phone.routing.PhoneNavRequest
import com.yehsung.aingcheck.feature.phone.routing.PhoneRouteTarget
import com.yehsung.aingcheck.feature.phone.routing.PhoneTab
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneInviteLinkTest {
    private val code = "K7Q2M9XA"
    private val invite = PhoneRouteTarget.GroupInvite(code)

    /** 로그인 폼(`/auth/v1/token` password) 한 번 — 로그아웃 화면에서 들어오는 길. */
    private suspend fun PhoneHarness.formSignIn() {
        tokenReply = Reply.Json("""{"access_token":"${jwt(PhoneHarness.ME, "form")}","refresh_token":"r1","user":{"id":"${PhoneHarness.ME}"}}""")
        app.session.signIn("me@example.invalid", "pw")
    }

    /**
     * 로그인 화면에서 받은 링크는 버리지 않는다(다른 링크는 버린다) → 로그인 → **서버 문 재확인 뒤** 들어가기 시트. 로그인 전 `client_release` 는 판 정보뿐이라
     * (일반 쪽 = legacy) 재확인을 기다리지 않으면 판 9 길(지금 탭)로 접힌다 — 숨김 계정 Phase B 와 같은 모양(◇39).
     */
    @Test
    fun signedOutInviteIsHeldThroughSignInAndOpensAfterTheGateCheck() = runTest {
        val h = PhoneHarness(this)
        h.app.start()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, h.app.session.phase)
        assertTrue(h.app.handleOpenRoute(invite), "로그아웃이어도 초대 링크는 쥔다")
        assertEquals(code, h.app.pendingInviteCode)
        assertFalse(h.app.handleOpenRoute(PhoneRouteTarget.Message("p-9")), "다른 링크는 여전히 버린다(로그인 화면 뒤에 남의 대화가 열리지 않게)")
        assertFalse(h.app.handleOpenRoute(PhoneRouteTarget.GroupInvite("")), "빈 코드는 쥐지 않는다")
        assertEquals(code, h.app.pendingInviteCode)
        assertEquals(emptyList(), h.app.router.drainRequests())
        assertFalse(h.app.groups.isOpen, "로그인 전 문은 닫혀 있다(client_release 에 모드가 없다)")

        h.serverMode = TestServerMode.group
        h.formSignIn()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.app.session.phase)
        assertTrue(h.app.groups.isOpen)
        assertNull(h.app.pendingInviteCode, "연 링크는 비운다")
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(invite)), h.app.router.drainRequests())
        assertEquals(PhoneTab.now, h.app.router.selectedTab)
        assertEquals(0, h.server.requests.count { it.rpcName == "lookup_team_by_code" || it.rpcName == "join_team" }, "group 에서 옛 길 0회")
        h.assertClean()
    }

    /** 실행 복원 중에 온 초대 링크는 복원이 로그아웃으로 끝나도 남는다(다른 링크는 버린다 — 기준선). 가입이 그 칸으로 합류해 보면 지운다. */
    @Test
    fun inviteSurvivesALaunchThatEndsSignedOutUntilSignUpUsesIt() = runTest {
        val h = PhoneHarness(this)
        assertEquals(SessionPhase.Launching, h.app.session.phase)
        assertTrue(h.app.handleOpenRoute(invite))
        assertTrue(h.app.handleOpenRoute(PhoneRouteTarget.Message("p-9")))
        h.app.start()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, h.app.session.phase)
        assertNull(h.app.pendingLaunchRoute, "다른 링크는 버린다")
        assertEquals(code, h.app.pendingInviteCode, "초대 링크는 남는다")
        // 가입 화면이 초대 칸으로 합류를 해 봤다(SignUpStore.onInviteCodeUsed → 조립) — 로그인 뒤 시트가 또 뜨지 않는다.
        h.app.dropPendingInvite()
        h.serverMode = TestServerMode.group
        h.formSignIn()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.app.session.phase)
        assertEquals(emptyList(), h.app.router.drainRequests())
    }

    /**
     * 켜기 전(legacy): 새 RPC 0회 · 지금 탭을 열고 판 9 합류 카드 칸에 코드를 채운다. 무소속이면 카드가 서므로 한 줄 없음, 팀이 있으면 '곧 열려요' 한 줄(A-30).
     * 소속을 아직 모르면 한 줄을 띄우지 않는다(무소속 카드가 곧 설 수 있다). 뒤로 가면 한 줄은 지우고 칸의 코드는 둔다.
     */
    @Test
    fun legacyInviteFillsTheOldJoinCardOrShowsTheSoonLine() = runTest {
        var memberships = PhoneHarness.MEMBERSHIP
        val h = PhoneHarness(this) { r -> if (r.method == "GET" && r.path == "/rest/v1/memberships") Reply.Json(memberships) else null }
        h.signIn()
        assertFalse(h.app.groups.isOpen)
        h.app.openRoute(invite)
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.Now)), h.app.router.drainRequests())
        val now = h.app.now
        assertEquals(code, now.inviteLinkCode)
        assertEquals(code, now.teamJoin.form.teamCode.value, "판 9 합류 카드 칸에 채운다")
        assertNull(now.inviteLinkNotice, "소속을 아직 모르면 한 줄을 띄우지 않는다")
        // 팀이 있다 → 카드가 안 선다 → '곧 열려요'.
        now.refresh()
        advanceUntilIdle()
        assertFalse(now.blocksWorkForNoTeam)
        assertEquals(NowText.inviteLinkSoon, now.inviteLinkNotice)
        assertEquals("초대 링크는 곧 열려요", NowText.inviteLinkSoon, "문이 닫힌 동안의 줄 — '그룹' 낱말 없음(DV-09)")
        // 무소속 → 카드가 코드를 들고 선다 → 한 줄 없음.
        memberships = "[]"
        now.refresh()
        advanceUntilIdle()
        assertTrue(now.blocksWorkForNoTeam)
        assertNull(now.inviteLinkNotice)
        assertEquals(code, now.teamJoin.form.teamCode.value)
        // 뒤로 가면 한 줄의 근거(링크)는 지운다 — 칸에 채운 코드는 그대로.
        now.appDidEnterBackground()
        assertNull(now.inviteLinkCode)
        assertEquals(code, now.teamJoin.form.teamCode.value)
        assertEquals(0, h.server.requests.count { it.rpcName == "team_preview" || it.rpcName == "team_join" }, "legacy 에서 새 그룹 RPC 0회")
    }

    /** 그룹 라우트는 그룹 화면 문이 닫혀 있으면 지금 탭으로 접고(legacy), 열려 있으면 그대로 연다. 대화방은 대화방 문까지 — 그룹 문만 열렸으면 그 그룹 상세. */
    @Test
    fun groupRoutesFoldToNowWhileTheGateIsClosed() = runTest {
        val routes = listOf(PhoneRouteTarget.Groups, PhoneRouteTarget.Group("t-1"), PhoneRouteTarget.GroupRequests("t-1"), PhoneRouteTarget.TeamChat("t-1"))
        val legacy = PhoneHarness(this)
        legacy.signIn()
        for (route in routes) {
            legacy.app.openRoute(route)
            assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.Now)), legacy.app.router.drainRequests(), "$route")
        }

        val group = PhoneHarness(this)
        group.serverMode = TestServerMode.group
        group.signIn()
        assertTrue(group.app.groups.isOpen && group.app.groups.chatOpen)
        for (route in routes + invite) {
            group.app.openRoute(route)
            assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(route)), group.app.router.drainRequests(), "$route")
            assertEquals(route.tab, group.app.router.selectedTab)
        }
        assertNull(group.app.now.inviteLinkCode, "문이 열렸으면 판 9 카드에 채우지 않는다")

        // 그룹 문은 열렸는데 대화방 문(team_chat)이 닫혔다 → 그 그룹 상세로.
        val noChat = PhoneHarness(this) { r ->
            if (r.rpcName == ServerModeFixtures.APP_BOOTSTRAP) Reply.Json(ServerModeFixtures.appBootstrapGroup.replace("\"team_chat\":true", "\"team_chat\":false")) else null
        }
        noChat.serverMode = TestServerMode.group
        noChat.signIn()
        assertTrue(noChat.app.groups.isOpen)
        assertFalse(noChat.app.groups.chatOpen)
        noChat.app.openRoute(PhoneRouteTarget.TeamChat("t-1"))
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(PhoneRouteTarget.Group("t-1"))), noChat.app.router.drainRequests())
    }

    /**
     * 〔WP-22〕 이미 든 그룹의 링크(만료된 코드여도 서버는 그룹원에게 ok + is_member): 링크가 여는 시트(조립은 이 코드로 [GroupJoinStore] 를 만든다 —
     * androidApp GroupJoinEntry)가 들어가기 대신 '이미 든 그룹이에요 [열기]'를 서버 id 로 세운다. 이름 · 내 목록으로 짐작하지 않고, 들어가기는 0회.
     */
    @Test
    fun signedInInviteToMyOwnGroupShowsAlreadyMember() = runTest {
        val h = PhoneHarness(this)
        h.serverMode = TestServerMode.group
        h.route = { r ->
            if (r.rpcName == "team_preview") {
                Reply.Json("""{"status":"ok","team":{"id":"TEAM-1","is_member":true,"name":"아잉 데모팀","member_count":3,"weekly_goal_hours":40,"join_policy":"open","visibility":"public"}}""")
            } else {
                null
            }
        }
        h.signIn()
        assertTrue(h.app.handleOpenRoute(invite))
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(invite)), h.app.router.drainRequests())
        val sheet = GroupJoinStore(h.app.groups, invite.code)
        sheet.appear()
        advanceUntilIdle()
        assertEquals(GroupAlreadyMember("team-1"), sheet.alreadyMember, "서버 id(소문자로)로 연다")
        assertFalse(sheet.canJoin)
        assertEquals(1, h.count("team_preview"))
        assertEquals(0, h.count("team_join"))
        assertEquals(0, h.count(ServerModeFixtures.TEAM_MINE), "내 목록이 이미 그 그룹을 안다 — 다시 읽지 않는다")
        h.assertClean()
    }

    /** 로그인한 채 받은 링크(앱이 떠 있을 때 — 가장 흔한 길)는 바로 연다(쥐지 않는다). */
    @Test
    fun signedInInviteOpensRightAway() = runTest {
        val h = PhoneHarness(this)
        h.serverMode = TestServerMode.group
        h.signIn()
        assertTrue(h.app.handleOpenRoute(invite))
        assertNull(h.app.pendingInviteCode)
        assertEquals(listOf<PhoneNavRequest>(PhoneNavRequest.Open(invite)), h.app.router.drainRequests())
    }
}
