// 계약: server-contract.md §3-2 team_mine(최대 5 · 처음 든 그룹 먼저 · pending_requests · chat_unread) · team_request_cancel · §13-7 requests_out (g1) ·
//       WBS WP-07 '내 그룹 목록'(역할 배지 · 그룹장·부그룹장에게 가입 요청 수 · 안 읽은 글 · 고르기)
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.assertGroupClean
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.calls
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.make
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.mine
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.row
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.status
import com.yehsung.aingcheck.core.wire.models.GroupSummary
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
class GroupListStoreTest {
    @Test
    fun rowsShowRoleBadgePendingForManagersAndUnreadOnlyWhenChatOpen() {
        val groups = listOf(
            GroupSummary("a", name = "가", role = "owner", visibility = "public", memberCount = 3, weeklyGoalHours = 40, pendingRequests = 2, chatUnread = 4),
            GroupSummary("b", name = "나", role = "deputy", visibility = "private", joinPolicy = "approval", pendingRequests = 1, chatUnread = 0),
            GroupSummary("c", name = "다", role = "member", pendingRequests = 9, chatUnread = 1, adminManaged = true),
            GroupSummary("d", name = null, role = "mystery"),
        )
        val rows = GroupListRules.rows(groups, selectedID = "b", chatOpen = true)
        assertEquals(listOf("a", "b", "c", "d"), rows.map { it.teamID }, "서버 순서(처음 든 그룹 먼저)")
        assertEquals(listOf("그룹장", "부그룹장", null, null), rows.map { it.roleBadge }, "모르는 역할 = 그룹원(배지 없음)")
        assertEquals(listOf("가입 요청 2", "가입 요청 1", null, null), rows.map { it.pendingRequests }, "그룹장 · 부그룹장에게만")
        assertEquals(listOf("새 글 4", null, "새 글 1", null), rows.map { it.chatUnread })
        assertEquals(listOf(false, true, false, false), rows.map { it.isSelected })
        assertEquals(listOf("공개", "비공개", null, null), rows.map { it.visibilityBadge })
        assertEquals("승인제", rows[1].approvalBadge)
        assertEquals("운영자 관리", rows[2].operatorBadge)
        assertEquals("3명 · 주 40시간", rows[0].detail)
        assertEquals(GroupListText.hiddenName, rows[3].name)
        val closedChat = GroupListRules.rows(groups, selectedID = null, chatOpen = false)
        assertTrue(closedChat.all { it.chatUnread == null }, "대화방 문이 닫혀 있으면 안 읽은 글을 그리지 않는다")
    }

    @Test
    fun appearRefreshesSelectAndCancelRequest(): Unit = runTest {
        val (h, groups) = make(
            teamMine = {
                mine(
                    listOf(row("g-1", "그룹1"), row("g-2", "그룹2")),
                    requestsOut = """[{"request_id":"r-9","team_id":"g-9","name":"기다리는 그룹","created_at":"2026-12-01T00:00:00+00:00"}]""",
                )
            },
            route = { r -> if (r.rpcName == "team_request_cancel") status("ok") else null },
        )
        val store = GroupListStore(groups)
        val before = h.calls("team_mine").size
        store.appear()
        advanceUntilIdle()
        assertEquals(before + 1, h.calls("team_mine").size, "화면이 뜨면 한 번 다시 읽는다(가입 요청 수 · 안 읽은 글)")
        assertTrue(store.select("g-2"))
        assertEquals("g-2", groups.selectedGroupID)
        assertTrue(store.rows()[1].isSelected)
        assertEquals("기다리는 그룹", GroupListRules.requestName(groups.requestsOut.single()))
        store.cancelRequest("g-9")
        assertTrue(store.isCancelling("g-9"))
        advanceUntilIdle()
        assertFalse(store.isCancelling("g-9"))
        assertEquals(GroupListText.requestCancelled, store.notice?.message)
        assertEquals("""{"p_team_id":"g-9"}""", h.calls("team_request_cancel").single().bodyText)
        store.code = "abcd-1234"
        assertEquals("ABCD1234", store.normalizedCode)
        h.assertGroupClean()
    }

    @Test
    fun legacyMakesNoCalls(): Unit = runTest {
        val (h, groups) = make(mode = TestServerMode.legacy)
        val store = GroupListStore(groups)
        assertNull(store.appear())
        assertNull(store.cancelRequest("g-9"))
        advanceUntilIdle()
        assertEquals(0, h.server.requests.count { it.rpcName in GroupScreensTestKit.newGroupRpcs })
        h.assertClean()
    }

    @Test
    fun teamsLimitComesFromServer(): Unit = runTest {
        val (_, five) = make()
        assertEquals(5L, five.teamsLimit)
        val (_, three) = make(bootstrap = GroupScreensTestKit.groupBootstrap(teamsMax = 3))
        assertEquals(3L, three.teamsLimit)
        assertEquals("그룹은 3개까지 들 수 있어요", GroupListText.joinFailure("limit_teams", three.teamsLimit))
    }
}
