// 계약: server-contract.md §3-2 team_preview · team_join · team_request_cancel · §13-2 ◇39 · §13-7 (g1) · WBS WP-07 시험(미리보기 6 status · 들어가기 10 status ·
//       입력 멈춤 · 그물: group 모의에서 join_team 0회 · legacy 새 RPC 0회) · 가정 A-27
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.assertGroupClean
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.body
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.calls
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.make
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.mine
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.row
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.status
import com.yehsung.aingcheck.core.session.ServerGateRecheckReason
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.wire.models.GroupPreview
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class GroupJoinStoreTest {
    private val okPreview =
        status("ok", ""","team":{"name":"아잉 개발","member_count":7,"weekly_goal_hours":40,"join_policy":"open","visibility":"public"}""")

    /** 미리보기 6 status(+ 함수 없음 · 모르는 낱말 · 가린 이름). */
    @Test
    fun previewSixStatuses(): Unit = runTest {
        val cases = linkedMapOf<Reply, String?>(
            okPreview to null,
            status("not_found") to GroupListText.notFound,
            status("expired") to GroupListText.expired,
            status("used_up") to GroupListText.usedUp,
            status("full") to GroupListText.full,
            status("not_enabled") to GroupListText.joinNotEnabled,
            Reply.missingFunction to GroupListText.joinNotEnabled,
            status("who_knows") to GroupListText.notFound,
        )
        for ((reply, failure) in cases) {
            val (h, groups) = make(route = { r -> if (r.rpcName == "team_preview") reply else null })
            val store = GroupJoinStore(groups, initialCode = "abcd-1234")
            store.appear()
            advanceUntilIdle()
            val req = h.calls("team_preview").single()
            assertEquals("ABCD1234", body(req)["p_code"]!!.jsonPrimitive.content, "정규화(대문자 · 하이픈 제거)")
            val auth = req.headers.entries.first { it.key.equals("Authorization", ignoreCase = true) }.value.first()
            assertTrue(auth.startsWith("Bearer hdr."), "로그인한 앱 안 — 사람 토큰으로(◇39 Phase B 숨김 계정)")
            assertEquals(failure, store.previewFailure, "$reply")
            if (failure == null) {
                val preview = assertNotNull(store.preview)
                assertEquals("그룹 아잉 개발 · 7명 · 주 40시간", GroupListText.previewLine(preview))
                assertNull(GroupListText.previewPolicy(preview))
                assertTrue(store.canJoin)
            } else {
                assertNull(store.preview)
                assertFalse(store.canJoin)
            }
            h.assertGroupClean()
        }
    }

    @Test
    fun hiddenNameAndApprovalPolicyLines() {
        val hidden = GroupPreview(name = null, memberCount = 12, weeklyGoalHours = 60, joinPolicy = "approval", nameHidden = true)
        assertEquals("이름을 가린 그룹 · 12명 · 주 60시간", GroupListText.previewLine(hidden))
        assertEquals("승인을 받아야 들어가요 · 요청을 보내면 그룹장이 받아 줘요", GroupListText.previewPolicy(hidden))
        val partial = GroupPreview(name = "반쪽")
        assertEquals("그룹 반쪽", GroupListText.previewLine(partial), "빠진 칸은 그 조각만 뺀다")
    }

    /** 입력 멈춤: 0.5초 안에 바뀐 세 글은 마지막 하나만 묻는다. 정규화가 같으면 다시 묻지 않는다. */
    @Test
    fun previewIsDebounced(): Unit = runTest {
        val (h, groups) = make(route = { r -> if (r.rpcName == "team_preview") okPreview else null })
        val store = GroupJoinStore(groups)
        store.codeChanged("A")
        advanceTimeBy(200)
        store.codeChanged("AB")
        advanceTimeBy(200)
        store.codeChanged("abcd 1234")
        advanceTimeBy(499)
        runCurrent()
        assertEquals(0, h.calls("team_preview").size, "멈춘 지 0.5초 전")
        advanceTimeBy(2)
        runCurrent()
        advanceUntilIdle()
        assertEquals(listOf("ABCD1234"), h.calls("team_preview").map { body(it)["p_code"]!!.jsonPrimitive.content })
        store.codeChanged("ABCD-1234") // 정규화 같음
        advanceUntilIdle()
        assertEquals(1, h.calls("team_preview").size)
        assertNotNull(store.preview, "같은 코드면 미리보기를 지우지 않는다")
        store.codeChanged("")
        advanceUntilIdle()
        assertNull(store.preview)
        assertEquals(1, h.calls("team_preview").size, "빈 칸은 묻지 않는다")
        h.assertGroupClean()
    }

    /** 늦게 온 앞 코드의 답은 버린다(마지막 입력 우선). */
    @Test
    fun latePreviewOfOldCodeIsDropped(): Unit = runTest {
        val gate = CompletableDeferred<Unit>()
        val (h, groups) = make(route = { r ->
            if (r.rpcName != "team_preview") null
            else if (body(r)["p_code"]!!.jsonPrimitive.content == "OLDCODE1") Reply.Gate(gate, okPreview)
            else status("not_found")
        })
        val store = GroupJoinStore(groups, initialCode = "OLDCODE1")
        store.appear()
        runCurrent()
        store.codeChanged("NEWCODE1")
        advanceTimeBy(600)
        runCurrent()
        gate.complete(Unit)
        advanceUntilIdle()
        assertNull(store.preview, "앞 코드의 ok 가 늦게 와도 버린다")
        assertEquals(GroupListText.notFound, store.previewFailure)
        h.assertGroupClean()
    }

    /** 들어가기 10 status. */
    @Test
    fun joinTenStatuses(): Unit = runTest {
        data class Case(val reply: Reply, val check: (GroupJoinStore, GroupsStore) -> Unit)
        val cases = linkedMapOf(
            "ok" to Case(status("ok", ""","team_id":"g-2"""")) { s, g ->
                assertEquals(GroupJoinOutcome.Joined("g-2"), s.outcome)
                assertEquals("‘아잉 개발’ 그룹에 들어왔어요", s.resultMessage)
                assertEquals("g-2", g.selectedGroupID, "들어간 그룹을 고른다")
                val line = assertNotNull(s.showWork, "A-27 — 들어갈 때마다")
                assertEquals("g-2", line.teamID)
                assertFalse(s.canJoin)
            },
            "requested" to Case(status("requested", ""","team_id":"g-2"""")) { s, g ->
                assertEquals(GroupJoinOutcome.Requested("g-2"), s.outcome)
                assertEquals(GroupListText.requested, s.resultMessage)
                assertEquals("g-1", g.selectedGroupID)
                assertNull(s.showWork)
                assertFalse(s.canJoin, "요청을 보냈으면 단추를 끈다 — [요청 거두기]만")
            },
            "already_member" to Case(status("already_member", ""","team_id":"g-2"""")) { s, g ->
                assertEquals(GroupListText.alreadyMember, s.resultMessage)
                assertEquals("g-2", g.selectedGroupID, "그 그룹으로 바꾼다")
            },
            "not_found" to Case(status("not_found")) { s, _ -> assertEquals(GroupListText.notFound, s.resultMessage) },
            "expired" to Case(status("expired")) { s, _ -> assertEquals(GroupListText.expired, s.resultMessage) },
            "used_up" to Case(status("used_up")) { s, _ -> assertEquals(GroupListText.usedUp, s.resultMessage) },
            "full" to Case(status("full")) { s, _ -> assertEquals(GroupListText.full, s.resultMessage) },
            "limit_teams" to Case(status("limit_teams")) { s, _ -> assertEquals("그룹은 5개까지 들 수 있어요", s.resultMessage) },
            "suspended" to Case(status("suspended")) { s, _ -> assertEquals(GroupListText.joinSuspended, s.resultMessage) },
            "not_enabled" to Case(status("not_enabled")) { s, _ -> assertEquals(GroupListText.joinNotEnabled, s.resultMessage) },
            "offline" to Case(Reply.Offline) { s, _ -> assertEquals(GroupListText.network, s.resultMessage) },
            "missing" to Case(Reply.missingFunction) { s, _ -> assertEquals(GroupListText.joinNotEnabled, s.resultMessage) },
        )
        for ((name, case) in cases) {
            var joined = false
            val (h, groups) = make(
                teamMine = { mine(listOf(row("g-1", "그룹1")) + if (joined) listOf(row("g-2", "아잉 개발")) else emptyList()) },
                route = { r ->
                    when (r.rpcName) {
                        "team_preview" -> okPreview
                        "team_join" -> {
                            if (name == "ok" || name == "already_member") joined = true
                            case.reply
                        }
                        else -> null
                    }
                },
            )
            val store = GroupJoinStore(groups, initialCode = "ABCD1234")
            store.appear()
            advanceUntilIdle()
            store.join()
            advanceUntilIdle()
            assertEquals("ABCD1234", body(h.calls("team_join").single())["p_code"]!!.jsonPrimitive.content, name)
            assertFalse(store.isJoining)
            case.check(store, groups)
            h.assertGroupClean()
        }
    }

    /** requested → [요청 거두기] → team_request_cancel(p_team_id) → 결과를 지우고 한 줄 · 소속 다시 읽기. */
    @Test
    fun requestedThenCancel(): Unit = runTest {
        val cancelReplies = ArrayDeque(listOf(status("ok")))
        val (h, groups) = make(route = { r ->
            when (r.rpcName) {
                "team_preview" -> okPreview
                "team_join" -> status("requested", ""","team_id":"g-2"""")
                "team_request_cancel" -> cancelReplies.removeFirst()
                else -> null
            }
        })
        val store = GroupJoinStore(groups, initialCode = "ABCD1234")
        store.appear()
        advanceUntilIdle()
        store.join()
        advanceUntilIdle()
        assertIs<GroupJoinOutcome.Requested>(store.outcome)
        val mines = h.calls("team_mine").size
        store.cancelRequest()
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"g-2"}""", h.calls("team_request_cancel").single().bodyText)
        assertNull(store.outcome)
        assertEquals(GroupListText.requestCancelled, store.cancelNotice?.message)
        assertEquals(mines + 1, h.calls("team_mine").size, "requests_out 이 빠지게 다시 읽는다")
        assertTrue(store.canJoin, "다시 요청할 수 있다")
        h.assertGroupClean()
    }

    @Test
    fun cancelNotFoundAndFailure(): Unit = runTest {
        val cancelReplies = ArrayDeque(listOf(status("not_enabled"), status("not_found")))
        val (h, groups) = make(route = { r ->
            when (r.rpcName) {
                "team_preview" -> okPreview
                "team_join" -> status("requested", ""","team_id":"g-2"""")
                "team_request_cancel" -> cancelReplies.removeFirst()
                else -> null
            }
        })
        val store = GroupJoinStore(groups, initialCode = "ABCD1234")
        store.appear()
        advanceUntilIdle()
        store.join()
        advanceUntilIdle()
        store.cancelRequest()
        advanceUntilIdle()
        assertEquals(GroupListText.cancelFailed, store.cancelNotice?.message)
        assertIs<GroupJoinOutcome.Requested>(store.outcome, "거두지 못했으면 요청 보냄 그대로")
        store.cancelRequest()
        advanceUntilIdle()
        assertEquals(GroupListText.requestGone, store.cancelNotice?.message)
        assertNull(store.outcome)
        h.assertGroupClean()
    }

    /** legacy: 문이 닫혀 있다 — team_preview · team_join 0회, 옛 lookup_team_by_code · join_team 도 부르지 않는다. */
    @Test
    fun legacyMakesNoCalls(): Unit = runTest {
        val (h, groups) = make(mode = TestServerMode.legacy)
        val store = GroupJoinStore(groups, initialCode = "ABCD1234")
        store.appear()
        advanceUntilIdle()
        store.codeChanged("EFGH5678")
        advanceUntilIdle()
        assertNull(store.join())
        assertEquals(GroupListText.joinNotEnabled, store.previewFailure)
        assertEquals(0, h.server.requests.count { it.rpcName in GroupScreensTestKit.newGroupRpcs })
        assertEquals(0, h.server.requests.count { it.rpcName == "join_team" || it.rpcName == "lookup_team_by_code" })
        h.assertClean()
    }

    /** 링크로 연 시트가 켜는 날 전(문 닫힘)에 떴다가 문이 열리면(app_config → 서버 문 재확인) 다시 미리본다. 닫힌 동안은 0회. */
    @Test
    fun gateOpeningRetriesPreview(): Unit = runTest {
        var boot = ServerModeFixtures.appBootstrapLegacy
        val (h, groups) = make(mode = TestServerMode.legacy, route = { r ->
            when (r.rpcName) {
                "app_bootstrap" -> Reply.Json(boot)
                "team_preview" -> okPreview
                else -> null
            }
        })
        val store = GroupJoinStore(groups, initialCode = "ABCD1234")
        store.appear()
        advanceUntilIdle()
        assertEquals(GroupListText.joinNotEnabled, store.previewFailure)
        assertEquals(0, h.calls("team_preview").size)
        boot = ServerModeFixtures.appBootstrapGroup
        h.session.recheckServerGate(ServerGateRecheckReason.appConfig)?.join()
        advanceUntilIdle()
        assertTrue(groups.isOpen)
        store.appear()
        advanceUntilIdle()
        assertNotNull(store.preview)
        assertNull(store.previewFailure)
        assertEquals(1, h.calls("team_preview").size)
        h.assertClean()
    }

    @Test
    fun suspendedMakesNoCalls(): Unit = runTest {
        val (h, groups) = make(bootstrap = GroupScreensTestKit.groupBootstrap(suspended = true))
        val store = GroupJoinStore(groups, initialCode = "ABCD1234")
        store.appear()
        advanceUntilIdle()
        assertEquals(GroupListText.joinSuspended, store.previewFailure)
        assertNull(store.join())
        assertEquals(0, h.calls("team_preview").size + h.calls("team_join").size)
        h.assertGroupClean()
    }
}
