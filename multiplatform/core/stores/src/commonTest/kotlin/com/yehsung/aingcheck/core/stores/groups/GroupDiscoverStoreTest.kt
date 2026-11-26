// 계약: server-contract.md §3-2 team_public_list · team_join_public · team_request_cancel · §3-11 report_target · §13-6 J · §13-7 (g1) · WBS WP-07 시험(쪽 넘김 ·
//       입력 멈춤 · 들어가기 · 신고 키 · 그물 · legacy 새 RPC 0회) · 가정 A-27
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.assertGroupClean
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.body
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.calls
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.make
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.mine
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.row
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.status
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class GroupDiscoverStoreTest {
    private fun item(id: String, name: String, policy: String = "open"): String =
        """{"team_id":"$id","name":"$name","member_count":4,"join_policy":"$policy","weekly_goal_hours":30,"created_at":"2026-12-01T00:00:00+00:00"}"""

    private fun page(items: List<String>, next: String? = null): Reply =
        Reply.Json("""{"status":"ok","items":[${items.joinToString(",")}],"next":${next ?: "null"}}""")

    /** 쪽 넘김: next 를 받은 꼴 그대로 p_after 로(글자 · 수) · next 가 없으면 끝 · 겹친 줄은 한 번. */
    @Test
    fun pagingFollowsNextIntoAfter(): Unit = runTest {
        val pages = ArrayDeque(
            listOf(
                page(listOf(item("p-1", "하나"), item("p-2", "둘")), next = "\"1764547200000000:p-2\""),
                page(listOf(item("p-2", "둘"), item("p-3", "셋")), next = "42"),
                page(listOf(item("p-4", "넷"))),
            ),
        )
        val (h, groups) = make(route = { r -> if (r.rpcName == "team_public_list") pages.removeFirst() else null })
        val store = GroupDiscoverStore(groups)
        store.appear()
        advanceUntilIdle()
        assertEquals(listOf("p-1", "p-2"), store.items.map { it.teamId })
        assertTrue(store.hasMore)
        assertEquals("{}", h.calls("team_public_list")[0].bodyText, "검색어 · 상한 · 커서는 서버 기본값(키 없음)")
        store.loadMore()
        advanceUntilIdle()
        assertEquals(JsonPrimitive("1764547200000000:p-2"), body(h.calls("team_public_list")[1])["p_after"])
        assertEquals(listOf("p-1", "p-2", "p-3"), store.items.map { it.teamId }, "겹친 p-2 는 한 번")
        store.loadMore()
        advanceUntilIdle()
        assertEquals(JsonPrimitive(42), body(h.calls("team_public_list")[2])["p_after"], "수 커서도 받은 꼴 그대로")
        assertEquals(listOf("p-1", "p-2", "p-3", "p-4"), store.items.map { it.teamId })
        assertFalse(store.hasMore)
        assertNull(store.loadMore(), "끝")
        assertEquals(3, h.calls("team_public_list").size)
        assertNull(store.appear(), "한 번 읽었으면 다시 뜰 때 또 읽지 않는다")
        h.assertGroupClean()
    }

    /** 입력 멈춤 검색: 0.4초 안의 입력은 마지막 하나만 · 앞뒤 공백만 다르면 다시 묻지 않는다 · 비우면 p_query 키가 빠진다. */
    @Test
    fun searchIsDebouncedAndTrimmed(): Unit = runTest {
        val (h, groups) = make(route = { r -> if (r.rpcName == "team_public_list") page(listOf(item("p-1", "아잉"))) else null })
        val store = GroupDiscoverStore(groups)
        store.appear()
        advanceUntilIdle()
        store.queryChanged("아")
        advanceTimeBy(150)
        store.queryChanged("아잉")
        advanceTimeBy(150)
        store.queryChanged("아잉 ") // 자른 값이 같다 — 시계를 다시 맞추지 않는다(멈춤은 '아잉'을 친 때부터)
        advanceTimeBy(249)
        runCurrent()
        assertEquals(1, h.calls("team_public_list").size, "멈춘 지 0.4초 전엔 안 묻는다")
        advanceTimeBy(2)
        runCurrent()
        advanceUntilIdle()
        assertEquals(2, h.calls("team_public_list").size)
        assertEquals(JsonPrimitive("아잉"), body(h.calls("team_public_list")[1])["p_query"])
        assertEquals("아잉", store.loadedQuery)
        store.queryChanged(" 아잉")
        advanceUntilIdle()
        assertEquals(2, h.calls("team_public_list").size, "자른 값이 같다")
        store.queryChanged("  ")
        advanceUntilIdle()
        assertEquals("{}", h.calls("team_public_list")[2].bodyText)
        assertNull(store.loadedQuery)
        h.assertGroupClean()
    }

    /** 검색어가 바뀐 뒤 늦게 온 앞 쪽 답은 버린다. */
    @Test
    fun staleSearchPageIsDropped(): Unit = runTest {
        val gate = CompletableDeferred<Unit>()
        val (h, groups) = make(route = { r ->
            if (r.rpcName != "team_public_list") null
            else if (body(r)["p_query"]?.jsonPrimitive?.content == "옛") Reply.Gate(gate, page(listOf(item("old", "옛 그룹"))))
            else page(listOf(item("new", "새 그룹")))
        })
        val store = GroupDiscoverStore(groups)
        store.queryChanged("옛")
        advanceTimeBy(401)
        runCurrent()
        store.queryChanged("새")
        advanceTimeBy(401)
        runCurrent()
        advanceUntilIdle()
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf("new"), store.items.map { it.teamId })
        assertEquals("새", store.loadedQuery)
        h.assertGroupClean()
    }

    @Test
    fun notEnabledAndFailure(): Unit = runTest {
        val replies = ArrayDeque(listOf(status("not_enabled"), Reply.Offline, page(listOf(item("p-1", "하나"))), Reply.missingFunction))
        val (h, groups) = make(route = { r -> if (r.rpcName == "team_public_list") replies.removeFirst() else null })
        val store = GroupDiscoverStore(groups)
        store.appear()
        advanceUntilIdle()
        assertTrue(store.notEnabled)
        store.reload()
        advanceUntilIdle()
        assertTrue(store.loadFailed)
        store.reload()
        advanceUntilIdle()
        assertFalse(store.loadFailed)
        assertFalse(store.notEnabled)
        assertEquals(1, store.items.size)
        store.reload()
        advanceUntilIdle()
        assertTrue(store.notEnabled, "함수 없음도 '아직'")
        h.assertGroupClean()
    }

    /** 줄 상태: 든 그룹 · 내가 낸 요청(requests_out) · 들어가기. 들어가기 → requested → [요청 거두기] → 다시 들어가기. */
    @Test
    fun rowStatesJoinRequestedAndCancel(): Unit = runTest {
        val joinReplies = ArrayDeque(listOf(status("requested", ""","team_id":"p-3"""")))
        val (h, groups) = make(
            teamMine = {
                mine(
                    listOf(row("p-1", "하나")),
                    requestsOut = """[{"request_id":"r-2","team_id":"p-2","name":"둘","created_at":"2026-12-01T00:00:00+00:00"}]""",
                )
            },
            route = { r ->
                when (r.rpcName) {
                    "team_public_list" -> page(listOf(item("p-1", "하나"), item("p-2", "둘", "approval"), item("p-3", "셋", "approval")))
                    "team_join_public" -> joinReplies.removeFirst()
                    "team_request_cancel" -> status("ok")
                    else -> null
                }
            },
        )
        val store = GroupDiscoverStore(groups)
        store.appear()
        advanceUntilIdle()
        val (one, two, three) = store.items
        assertEquals(PublicGroupRowState.Member, store.rowState(one))
        assertEquals(PublicGroupRowState.Requested, store.rowState(two), "앱을 다시 켜도 requests_out 으로 '승인 기다리는 중'")
        assertEquals(PublicGroupRowState.Joinable, store.rowState(three))
        assertNull(store.join(one), "든 그룹은 부르지 않는다")

        store.join(three)
        assertEquals(PublicGroupRowState.Joining, store.rowState(three))
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"p-3"}""", h.calls("team_join_public").single().bodyText)
        assertEquals(PublicGroupRowState.Requested, store.rowState(three), "소속 다시 읽기 전에도")
        assertEquals(GroupListText.requested, store.rowNotices["p-3"])

        store.cancelRequest(two)
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"p-2"}""", h.calls("team_request_cancel").single().bodyText)
        assertEquals(PublicGroupRowState.Joinable, store.rowState(two), "낡은 requests_out 이 줄을 되살리지 않는다")
        assertNull(store.notice, "거둔 것은 줄이 말한다")
        h.assertGroupClean()
    }

    /** 서버 줄 칸(초안 G04): requested → '승인 기다리는 중'(requests_out 이 비어도) · 거둔 뒤엔 되살리지 않음 · is_member → 든 그룹 · 가린 이름. */
    @Test
    fun serverRowFlagsDriveRowState(): Unit = runTest {
        val (h, groups) = make(
            teamMine = { mine(listOf(row("g-1", "그룹1"))) },
            route = { r ->
                when (r.rpcName) {
                    "team_public_list" -> Reply.Json(
                        """{"status":"ok","items":[""" +
                            """{"team_id":"p-1","name":"하나","join_policy":"approval","requested":true,"is_member":false},""" +
                            """{"team_id":"p-2","name":"둘","is_member":true,"requested":false},""" +
                            """{"team_id":"p-3","name":null,"name_hidden":true,"is_member":false,"requested":false}],"next":null}""",
                    )
                    "team_request_cancel" -> status("ok")
                    else -> null
                }
            },
        )
        val store = GroupDiscoverStore(groups)
        store.appear()
        advanceUntilIdle()
        val (one, two, three) = store.items
        assertEquals(PublicGroupRowState.Requested, store.rowState(one), "requests_out 이 비어도 줄의 requested")
        assertEquals(PublicGroupRowState.Member, store.rowState(two), "소속 다시 읽기가 못 따라와도 줄의 is_member")
        assertNull(store.join(two), "든 그룹은 부르지 않는다")
        assertEquals(PublicGroupRowState.Joinable, store.rowState(three))
        assertEquals(GroupListText.hiddenName, GroupListText.name(three.name, three.nameHidden))
        store.cancelRequest(one)
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"p-1"}""", h.calls("team_request_cancel").single().bodyText)
        assertEquals(PublicGroupRowState.Joinable, store.rowState(one), "거둔 뒤엔 낡은 줄 칸이 되살리지 않는다")
        assertEquals(0, h.calls("team_join_public").size)
        h.assertGroupClean()
    }

    /** 공개 목록 들어가기 ok → 소속 다시 읽기 · 그 그룹 고르기 · 위 한 줄 · '내 근무 보이기'(A-27). 막힘은 그 줄 아래. */
    @Test
    fun joinOkAdoptsAndRefusalsStayOnRow(): Unit = runTest {
        var joined = false
        val joinReplies = ArrayDeque(listOf(status("full"), status("ok", ""","team_id":"p-2"""")))
        val (h, groups) = make(
            teamMine = { mine(listOf(row("g-1", "그룹1")) + if (joined) listOf(row("p-2", "둘", showWork = true)) else emptyList()) },
            route = { r ->
                when (r.rpcName) {
                    "team_public_list" -> page(listOf(item("p-1", "하나"), item("p-2", "둘")))
                    "team_join_public" -> joinReplies.removeFirst().also { if (body(r)["p_team_id"]!!.jsonPrimitive.content == "p-2") joined = true }
                    else -> null
                }
            },
        )
        val store = GroupDiscoverStore(groups)
        store.appear()
        advanceUntilIdle()
        store.join(store.items[0])
        advanceUntilIdle()
        assertEquals(GroupListText.full, store.rowNotices["p-1"])
        assertEquals(PublicGroupRowState.Joinable, store.rowState(store.items[0]))
        store.join(store.items[1])
        advanceUntilIdle()
        assertEquals("p-2", groups.selectedGroupID)
        assertEquals(PublicGroupRowState.Member, store.rowState(store.items[1]))
        assertEquals("‘둘’ 그룹에 들어왔어요", store.notice)
        assertEquals("p-2", assertNotNull(store.showWork).teamID)
        h.assertGroupClean()
    }

    /** 그룹 이름 신고: report_target 본문은 p_kind · p_reason · p_team_id 셋만(기본값 있는 넷 중 값 있는 것만 — §13-6 J). */
    @Test
    fun reportTeamNameSendsOnlyPresentKeys(): Unit = runTest {
        val reports = ArrayDeque(listOf(status("ok", ""","report_id":"rep-1""""), status("rate_limit"), Reply.missingFunction))
        val (h, groups) = make(route = { r ->
            when (r.rpcName) {
                "team_public_list" -> page(listOf(item("p-1", "이상한 이름")))
                "report_target" -> reports.removeFirst()
                else -> null
            }
        })
        val store = GroupDiscoverStore(groups)
        store.appear()
        advanceUntilIdle()
        val target = store.items.single()
        // 〔다듬기 3〕 '기타'가 아니면 직접 적기는 싣지 않는다(키 셋 그대로).
        assertTrue(store.report(target, ContentReportReason.inappropriate, "숨은 글"))
        advanceUntilIdle()
        val b = body(h.calls("report_target").single())
        assertEquals(setOf("p_kind", "p_reason", "p_team_id"), b.keys)
        assertEquals("team_name", b["p_kind"]!!.jsonPrimitive.content)
        assertEquals("inappropriate", b["p_reason"]!!.jsonPrimitive.content)
        assertEquals("p-1", b["p_team_id"]!!.jsonPrimitive.content)
        assertEquals("신고를 받았어요 · 운영자가 확인해요", store.notice)
        assertFalse(store.noticeIsError)
        assertFalse(store.report(target, ContentReportReason.spam))
        advanceUntilIdle()
        assertEquals("오늘은 더 신고할 수 없어요", store.notice)
        assertTrue(store.noticeIsError)
        assertFalse(store.report(target, ContentReportReason.other))
        advanceUntilIdle()
        assertFalse(store.reportAvailable, "함수 없는 서버 — 신고 단추를 숨긴다")
        assertEquals("잠시 뒤 다시 시도해 주세요", store.notice)
        assertFalse(store.report(target, ContentReportReason.other))
        assertEquals(3, h.calls("report_target").size, "함수 없는 서버에 또 보냈다")
        h.assertGroupClean()
    }

    /** 〔다듬기 3〕 '기타' 직접 적기: 실린다(앞뒤 공백 자름) · 200자를 넘기면 보내지 않고 '자세한 내용은 200자까지예요'(자르지 않는다) · invalid 는 '지금은 할 수 없어요'. */
    @Test
    fun reportOtherDetailIsCarriedAndOverflowIsNotSent(): Unit = runTest {
        val reports = ArrayDeque(listOf(status("ok", ""","report_id":"rep-1""""), status("invalid")))
        val (h, groups) = make(route = { r ->
            when (r.rpcName) {
                "team_public_list" -> page(listOf(item("p-1", "이상한 이름")))
                "report_target" -> reports.removeFirst()
                else -> null
            }
        })
        val store = GroupDiscoverStore(groups)
        store.appear()
        advanceUntilIdle()
        val target = store.items.single()
        assertFalse(store.report(target, ContentReportReason.other, "가".repeat(201)))
        assertEquals(0, h.calls("report_target").size, "200자를 넘긴 글을 보냈다")
        assertEquals("자세한 내용은 200자까지예요", store.notice)
        assertTrue(store.report(target, ContentReportReason.other, "  광고 이름이에요 "))
        val b = body(h.calls("report_target").single())
        assertEquals(setOf("p_kind", "p_reason", "p_team_id", "p_detail"), b.keys)
        assertEquals("other", b["p_reason"]!!.jsonPrimitive.content)
        assertEquals("광고 이름이에요", b["p_detail"]!!.jsonPrimitive.content)
        assertFalse(store.report(target, ContentReportReason.other, ""))
        assertFalse("p_detail" in body(h.calls("report_target").last()), "빈 직접 적기인데 키를 실었다")
        assertEquals("지금은 할 수 없어요", store.notice)
        h.assertGroupClean()
    }

    @Test
    fun legacyMakesNoCalls(): Unit = runTest {
        val (h, groups) = make(mode = TestServerMode.legacy)
        val store = GroupDiscoverStore(groups)
        assertFalse(store.isOpen)
        store.appear()
        store.queryChanged("아잉")
        advanceUntilIdle()
        store.reload()
        advanceUntilIdle()
        assertEquals(0, h.server.requests.count { it.rpcName in GroupScreensTestKit.newGroupRpcs })
        h.assertClean()
    }

    @Test
    fun suspendedMakesNoCalls(): Unit = runTest {
        val (h, groups) = make(bootstrap = GroupScreensTestKit.groupBootstrap(suspended = true))
        val store = GroupDiscoverStore(groups)
        assertFalse(store.isOpen)
        store.appear()
        advanceUntilIdle()
        assertEquals(0, h.calls("team_public_list").size)
        h.assertGroupClean()
    }
}
