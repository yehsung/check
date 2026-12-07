// 계약: server-contract.md §3-2 team_mine · §5-1 team 본문 `{v, team_id, change, user_id}` · 인계 .claude/phone-1024/HANDOFF-B43-B49-core-to-mac-1206.md §2
// 〔판 14 · B43 · #d_oyD6razea9xz〕 내보내짐 · 해산 한 줄(어느 화면이든 한 번): 까닭은 team 본문 · 놓쳤으면 '나가게 됐어요' · 다른 기기에서 내가 나감 · 이 기기에서
// 내가 나가기 · 해산은 띄우지 않음(실패한 나가기는 거둠) · legacy 꼴 목록 · 로그아웃은 까닭을 버림 · 신호보다 먼저 떠난 읽기가 까닭을 지우지 않음.
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.net.realtime.TeamChangeSignal
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

@OptIn(ExperimentalCoroutinesApi::class)
class GroupDepartureNoticeTest {
    private val me = StoreHarness.ME

    private fun row(id: String, name: String, role: String = "member"): String =
        """{"team_id":"$id","name":"$name","role":"$role","visibility":"public","join_policy":"open","admin_managed":false,""" +
            """"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-11-01T00:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,""" +
            """"pending_requests":0,"chat_unread":0,"invite_by_members":false}"""

    private fun mine(rows: List<String>, mode: String = "group"): Reply =
        Reply.Json("""{"status":"ok","mode":"$mode","teams":[${rows.joinToString(",")}],"requests_out":[]}""")

    private val dawn = row("g-1", "새벽반", role = "owner")
    private val lunch = row("g-2", "점심반")

    private suspend fun TestScope.make(teamMine: () -> Reply?, extra: (RecordedRequest) -> Reply? = { null }): Pair<StoreHarness, GroupsStore> {
        val h = StoreHarness(this) { r -> if (r.rpcName == ServerModeFixtures.TEAM_MINE) teamMine() else extra(r) }
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$me","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        val groups = GroupsStore(h.context, h.storeScope)
        h.signIn(me)
        return h to groups
    }

    private suspend fun TestScope.reread(groups: GroupsStore) {
        groups.handleTeamSignal()
        advanceUntilIdle()
    }

    @Test
    fun kickedDisbandedAndMissedSignalEachPickTheirLine() = runTest {
        var rows = listOf(dawn, lunch)
        val (h, groups) = make({ mine(rows) })
        assertNull(groups.departureNotice, "처음 읽기는 말이 없다")

        // 내보내짐(나) → '나가게 됐어요'. 대문자 id 도 같은 사람 · 같은 그룹.
        groups.noteTeamChange(TeamChangeSignal("G-2", TeamChangeSignal.kicked, me.uppercase()))
        rows = listOf(dawn)
        reread(groups)
        assertEquals("‘점심반’ 그룹에서 나가게 됐어요", groups.departureNotice)
        groups.dismissDepartureNotice()

        // 해산(user_id 없음 · 그룹원 모두) → '해산됐어요'.
        rows = listOf(dawn, lunch)
        reread(groups)
        groups.noteTeamChange(TeamChangeSignal("g-2", TeamChangeSignal.disbanded, null))
        rows = listOf(dawn)
        reread(groups)
        assertEquals("‘점심반’ 그룹이 해산됐어요", groups.departureNotice)
        groups.dismissDepartureNotice()

        // 신호를 놓쳤다(백그라운드 · 끊김) → 까닭을 모르니 '나가게 됐어요'.
        rows = listOf(dawn, lunch)
        reread(groups)
        rows = listOf(dawn)
        reread(groups)
        assertEquals("‘점심반’ 그룹에서 나가게 됐어요", groups.departureNotice)
        h.assertClean()
    }

    @Test
    fun leavingElsewhereOrSomeoneElsesKickSaysNothingWrong() = runTest {
        var rows = listOf(dawn, lunch)
        val (h, groups) = make({ mine(rows) })
        // 남이 내보내졌다 · 남이 나갔다 — 내 목록은 그대로(그룹원 수만 바뀜). 까닭을 적지 않는다.
        groups.noteTeamChange(TeamChangeSignal("g-2", TeamChangeSignal.kicked, "someone-else"))
        groups.noteTeamChange(TeamChangeSignal("g-2", TeamChangeSignal.left, "someone-else"))
        reread(groups)
        assertNull(groups.departureNotice, "목록이 그대로면 말이 없다")

        // 다른 기기에서 내가 나갔다(left ∧ 나) → 띄우지 않는다.
        groups.noteTeamChange(TeamChangeSignal("g-2", TeamChangeSignal.left, me))
        rows = listOf(dawn)
        reread(groups)
        assertNull(groups.departureNotice, "다른 기기에서 내가 나감")

        // 그 까닭은 한 번 쓰고 버린다 — 다시 들었다가 빠지면(신호 놓침) 그때는 남의 일이다.
        rows = listOf(dawn, lunch)
        reread(groups)
        rows = listOf(dawn)
        reread(groups)
        assertEquals("‘점심반’ 그룹에서 나가게 됐어요", groups.departureNotice)
        h.assertClean()
    }

    /** 남의 일(다른 그룹원이 나감 · 내보내짐)은 내 까닭을 바꾸지 않는다. 내 id 는 대소문자를 가리지 않는다. */
    @Test
    fun someoneElsesEventsDoNotColourMyLineAndMyIdIgnoresCase() = runTest {
        var rows = listOf(dawn, lunch)
        val (h, groups) = make({ mine(rows) })
        // 남이 나갔다 → 적지 않는다. 그 뒤 신호를 놓친 채 내가 빠지면 '나가게 됐어요'(다른 기기에서 내가 나간 것으로 삼키지 않는다).
        groups.noteTeamChange(TeamChangeSignal("g-2", TeamChangeSignal.left, "someone-else"))
        rows = listOf(dawn)
        reread(groups)
        assertEquals("‘점심반’ 그룹에서 나가게 됐어요", groups.departureNotice, "남의 나감을 내 나감으로 삼켰다")
        groups.dismissDepartureNotice()

        // 해산이 적힌 뒤 남이 내보내졌다는 신호가 와도 해산 그대로.
        rows = listOf(dawn, lunch)
        reread(groups)
        groups.noteTeamChange(TeamChangeSignal("g-2", TeamChangeSignal.disbanded, null))
        groups.noteTeamChange(TeamChangeSignal("g-2", TeamChangeSignal.kicked, "someone-else"))
        rows = listOf(dawn)
        reread(groups)
        assertEquals("‘점심반’ 그룹이 해산됐어요", groups.departureNotice, "남의 내보내짐이 해산을 덮었다")
        groups.dismissDepartureNotice()

        // 다른 기기에서 내가 나감 — 서버가 대문자 id 를 보내도 나다.
        rows = listOf(dawn, lunch)
        reread(groups)
        groups.noteTeamChange(TeamChangeSignal("G-2", TeamChangeSignal.left, me.uppercase()))
        rows = listOf(dawn)
        reread(groups)
        assertNull(groups.departureNotice, "대문자 id 의 나를 남으로 봤다")
        h.assertClean()
    }

    @Test
    fun aReadThatLeftBeforeTheSignalDoesNotEatTheReason() = runTest {
        var rows = listOf(dawn, lunch)
        val (h, groups) = make({ mine(rows) })
        groups.noteTeamChange(TeamChangeSignal("g-2", TeamChangeSignal.disbanded, null))
        reread(groups) // 신호보다 먼저 떠난 읽기 — 아직 점심반이 있다
        assertNull(groups.departureNotice)
        rows = listOf(dawn)
        reread(groups)
        assertEquals("‘점심반’ 그룹이 해산됐어요", groups.departureNotice, "빠지는 읽기에서 적어 둔 까닭을 쓴다")
        h.assertClean()
    }

    @Test
    fun leavingOrDisbandingOnThisDeviceSaysNothingAndAFailedLeaveIsWithdrawn() = runTest {
        var rows = listOf(dawn, lunch)
        var leaveReply = "error"
        val (h, groups) = make({ mine(rows) }) { r ->
            when (r.rpcName) {
                "team_leave" -> {
                    if (leaveReply == "ok") rows = rows - lunch
                    Reply.Json("""{"status":"$leaveReply"}""")
                }
                "team_disband" -> {
                    rows = rows - dawn
                    Reply.Json("""{"status":"ok","purge_at":"2026-12-14T03:00:00+00:00"}""")
                }
                else -> null
            }
        }
        // 실패한 나가기 — 적었던 것을 거둔다. 그 뒤 남이 내보내면 한 줄이 선다.
        GroupSettingsStore(groups, "g-2").leave()
        advanceUntilIdle()
        assertEquals(listOf("g-1", "g-2"), groups.groups.map { it.teamId }, "전제: 나가지 못했다")
        rows = listOf(dawn)
        reread(groups)
        assertEquals("‘점심반’ 그룹에서 나가게 됐어요", groups.departureNotice, "실패한 나가기는 적어 두지 않는다")
        groups.dismissDepartureNotice()

        // 이 기기에서 나가기 — 그 자리 '…에서 나왔어요'가 말했다.
        rows = listOf(dawn, lunch)
        reread(groups)
        leaveReply = "ok"
        GroupSettingsStore(groups, "g-2").leave()
        advanceUntilIdle()
        assertEquals(listOf("g-1"), groups.groups.map { it.teamId }, "전제: 나갔다")
        assertNull(groups.departureNotice, "이 기기에서 내가 나감")

        // 그 표시는 한 번 쓰고 버린다 — 다시 들었다가 남이 내보내면(신호 놓침) 그때는 한 줄이 선다.
        rows = listOf(dawn, lunch)
        reread(groups)
        rows = listOf(dawn)
        reread(groups)
        assertEquals("‘점심반’ 그룹에서 나가게 됐어요", groups.departureNotice, "앞의 내 나감 표시가 남아 있다")
        groups.dismissDepartureNotice()

        // 이 기기에서 해산 — 서버 신호(해산)가 와도 띄우지 않는다.
        groups.noteTeamChange(TeamChangeSignal("g-1", TeamChangeSignal.disbanded, null))
        GroupSettingsStore(groups, "g-1").disband()
        advanceUntilIdle()
        assertEquals(emptyList(), groups.groups.map { it.teamId }, "전제: 해산했다")
        assertNull(groups.departureNotice, "이 기기에서 내가 해산")
        h.assertClean()
    }

    @Test
    fun legacyShapedListAndSignOutDoNotRaiseTheLine() = runTest {
        var reply = mine(listOf(dawn, lunch))
        val (h, groups) = make({ reply })
        // 되돌리는 날: legacy 꼴 목록에서 그룹이 다 빠진 것처럼 보인다 — 내 그룹의 끝이 아니다.
        groups.noteTeamChange(TeamChangeSignal("g-2", TeamChangeSignal.disbanded, null))
        reply = mine(listOf(row("team-1", "아잉 데모팀")), mode = "legacy")
        reread(groups)
        assertNull(groups.departureNotice, "legacy 꼴 목록")

        // 로그아웃은 적어 둔 까닭 · 한 줄을 버린다. 다시 들어와 빠져도 옛 까닭(해산)을 쓰지 않는다.
        reply = mine(listOf(dawn, lunch))
        reread(groups)
        groups.noteTeamChange(TeamChangeSignal("g-2", TeamChangeSignal.disbanded, null))
        h.session.signOut()
        groups.reset() // 폰 조립의 로그아웃 사슬(PhoneAppModel — PhoneGroupsWiringTest.signOutChainResetsTheGroupsStore 가 잰다)
        advanceUntilIdle()
        assertNull(groups.departureNotice)
        h.signIn(me)
        advanceUntilIdle()
        assertNull(groups.departureNotice, "로그인 직후 읽기는 말이 없다")
        reply = mine(listOf(dawn))
        reread(groups)
        assertEquals("‘점심반’ 그룹에서 나가게 됐어요", groups.departureNotice, "로그아웃 앞 까닭(해산)은 버렸다")
        h.assertClean()
    }

    @Test
    fun dismissOnlyClearsTheLineItWasShownFor() = runTest {
        var rows = listOf(dawn, lunch)
        val (h, groups) = make({ mine(rows) })
        rows = listOf(dawn)
        reread(groups)
        val first = groups.departureNotice
        assertEquals("‘점심반’ 그룹에서 나가게 됐어요", first)
        groups.dismissDepartureNotice("‘다른반’ 그룹이 해산됐어요")
        assertEquals(first, groups.departureNotice, "앞 글의 4초가 새 글을 지우지 않는다")
        groups.dismissDepartureNotice(first)
        assertNull(groups.departureNotice)
        // 이름이 없으면 이름 없는 말.
        assertEquals("그룹에서 나가게 됐어요", GroupsText.removedNotice(null))
        assertEquals("그룹이 해산됐어요", GroupsText.disbandedNotice(""))
        h.assertClean()
    }
}
