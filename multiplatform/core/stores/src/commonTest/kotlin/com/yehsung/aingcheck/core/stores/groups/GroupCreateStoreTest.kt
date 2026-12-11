// 계약: server-contract.md §3-2 team_create · §1-1 · §1-2 · §13-5 · §13-6 A · ◇38 (g1) · WBS WP-07 시험(만들기 8 status · 모호한 실패에 같은 p_request_id ·
//       그물: group 모의에서 create_team 0회 · legacy 새 RPC 0회) · 가정 A-27
package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.assertGroupClean
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.body
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.calls
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.make
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.mine
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.row
import com.yehsung.aingcheck.core.stores.groups.GroupScreensTestKit.status
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class GroupCreateStoreTest {
    private val link = "https://aing-check.vercel.app/g/NEWCODE1"
    private val invite = """{"code":"NEWCODE1","expires_at":null,"max_uses":null,"uses":0,"link":"$link"}"""

    private fun ids(): () -> String {
        var n = 0
        return { "00000000-0000-4000-8000-00000000000${++n}" }
    }

    @Test
    fun okSharesServerCodeAndLinkRereadsSelectsAndShowsWorkLine(): Unit = runTest {
        var created = false
        val (h, groups) = make(
            teamMine = { mine(listOf(row("g-1", "그룹1")) + if (created) listOf(row("g-new", "새 그룹", role = "owner", invite = invite)) else emptyList()) },
            route = { r ->
                if (r.rpcName == "team_create") {
                    created = true
                    status("ok", ""","team_id":"g-new","invite_code":"NEWCODE1"""")
                } else {
                    null
                }
            },
        )
        val store = GroupCreateStore(groups, ids())
        store.name = "  새 그룹 \n"
        assertTrue(store.canSubmit)
        assertEquals(4, store.nameLength)
        val before = h.calls("team_mine").size
        store.submit()
        advanceUntilIdle()

        val req = h.calls("team_create").single()
        assertEquals(
            JsonObject(
                mapOf(
                    "p_name" to JsonPrimitive("새 그룹"),
                    "p_weekly_goal_hours" to JsonPrimitive(60),
                    "p_visibility" to JsonPrimitive("public"),
                    "p_join_policy" to JsonPrimitive("open"),
                    "p_request_id" to JsonPrimitive("00000000-0000-4000-8000-000000000001"),
                ),
            ),
            body(req),
            "이름은 앞뒤를 자르고 · 기본 목표 60 · 공개 · 열림 · 요청 id",
        )
        assertEquals(GroupCreated("g-new", "새 그룹", "NEWCODE1"), store.created)
        assertEquals(before + 1, h.calls("team_mine").size, "만든 뒤 소속을 다시 읽는다")
        assertEquals("g-new", groups.selectedGroupID, "만든 그룹을 고른다(지금 탭 · 순위 탭이 그 그룹을 본다)")
        assertEquals("NEWCODE1", store.inviteCode)
        assertEquals(link, store.inviteLink, "링크는 서버 값 그대로(◇38)")
        assertEquals("아잉체크 ‘새 그룹’ 그룹에 들어와요\n초대 코드: NEWCODE1\n$link", store.shareText)
        val line = assertNotNull(store.showWork)
        assertTrue(line.showWork)
        assertEquals(GroupListText.showWorkOn, line.text)
        assertEquals(GroupListText.turnOff, line.actionTitle)
        assertNull(store.pendingRequestID, "서버가 답했으니 id 는 버린다")
        assertFalse(store.canSubmit, "만든 뒤엔 다시 보내지 않는다")
        assertNull(store.submit())
        h.assertGroupClean()
    }

    @Test
    fun formValuesTravel(): Unit = runTest {
        val (h, groups) = make(route = { r -> if (r.rpcName == "team_create") status("name_invalid") else null })
        val store = GroupCreateStore(groups, ids())
        store.name = "회사"
        store.isPublic = false
        store.requiresApproval = true
        repeat(30) { store.stepGoal(-1) }
        assertEquals(30L, store.goalHours)
        repeat(500) { store.stepGoal(1) }
        assertEquals(168L, store.goalHours, "위 끝 168")
        repeat(500) { store.stepGoal(-1) }
        assertEquals(1L, store.goalHours, "아래 끝 1")
        store.stepGoal(39)
        store.submit()
        advanceUntilIdle()
        val b = body(h.calls("team_create").single())
        assertEquals("40", b["p_weekly_goal_hours"]!!.jsonPrimitive.content)
        assertEquals("private", b["p_visibility"]!!.jsonPrimitive.content)
        assertEquals("approval", b["p_join_policy"]!!.jsonPrimitive.content)
        h.assertGroupClean()
    }

    /** 만들기 8 status(ok 는 위) — 문구 · 만든 카드 없음 · 요청 id 를 버린다(서버가 답했다). */
    @Test
    fun eightStatuses(): Unit = runTest {
        val expected = linkedMapOf(
            "not_allowed" to GroupListText.createUnavailable,
            "limit_teams" to "그룹은 5개까지 들 수 있어요",
            "limit_created" to GroupListText.createLimitCreated,
            "limit_daily" to GroupListText.createLimitDaily,
            "name_invalid" to GroupListText.createNameInvalid,
            "suspended" to GroupListText.createSuspended,
            "not_enabled" to GroupListText.createNotEnabled,
            "brand_new_word" to GroupListText.createFailed,
        )
        for ((word, text) in expected) {
            val (h, groups) = make(route = { r -> if (r.rpcName == "team_create") status(word) else null })
            val store = GroupCreateStore(groups, ids())
            store.name = "그룹"
            store.submit()
            advanceUntilIdle()
            assertEquals(text, store.notice, word)
            assertNull(store.created, word)
            assertNull(store.showWork, word)
            assertNull(store.pendingRequestID, "$word: 서버가 답했으니 다음 시도는 새 id")
            assertFalse(store.isSubmitting)
            assertEquals("g-1", groups.selectedGroupID, "$word: 고른 그룹은 그대로")
            h.assertGroupClean()
        }
        // not_allowed 문구는 이메일 가입 이야기를 하지 않는다(§13-5).
        assertFalse(GroupListText.createUnavailable.contains("이메일"))
        assertFalse(GroupListText.createUnavailable.contains("구글"))
    }

    /** 결과를 모르는 실패(오프라인 · 5xx) → 같은 p_request_id 로 다시 보낸다. 서버가 답한 뒤의 새 시도는 새 id. */
    @Test
    fun ambiguousFailureRetriesWithSameRequestID(): Unit = runTest {
        val replies = ArrayDeque<Reply>(
            listOf(Reply.Offline, Reply.serverDown, status("name_invalid"), status("ok", ""","team_id":"g-new","invite_code":"C0DE0001"""")),
        )
        val (h, groups) = make(
            teamMine = { mine(listOf(row("g-1", "그룹1"), row("g-new", "새 그룹", role = "owner"))) },
            route = { r -> if (r.rpcName == "team_create") replies.removeFirst() else null },
        )
        var made = 0
        val store = GroupCreateStore(groups, newRequestID = { "req-${++made}" })
        store.name = "새 그룹"
        store.submit()
        advanceUntilIdle()
        assertEquals(GroupListText.createAmbiguous, store.notice)
        assertEquals("req-1", store.pendingRequestID, "결과를 모른다 — id 를 쥔다")
        store.name = "새 그룹 " // 칸을 만져도 쥔 id 는 그대로(서버가 이미 만들었으면 같은 id 가 그 그룹을 돌려준다)
        store.submit()
        advanceUntilIdle()
        assertEquals(GroupListText.createAmbiguous, store.notice, "503 도 결과 모름")
        store.submit()
        advanceUntilIdle()
        assertEquals(GroupListText.createNameInvalid, store.notice)
        assertNull(store.pendingRequestID)
        store.submit()
        advanceUntilIdle()
        val sent = h.calls("team_create").map { body(it)["p_request_id"]!!.jsonPrimitive.content }
        assertEquals(listOf("req-1", "req-1", "req-1", "req-2"), sent, "모호한 두 번은 같은 id, 서버가 답한 뒤엔 새 id")
        assertEquals(2, made)
        assertEquals("g-new", store.created?.teamID)
        assertEquals("C0DE0001", store.inviteCode)
        assertNull(store.inviteLink, "소속에 링크가 없으면 짓지 않는다")
        assertEquals("아잉체크 ‘새 그룹’ 그룹에 들어와요\n초대 코드: C0DE0001", store.shareText, "코드만")
        h.assertGroupClean()
    }

    /** 서버 거절(4xx — PostgREST 가 함수 트랜잭션을 되돌려 만든 것이 없다)은 결과를 안다 — id 를 버리고 다음 시도는 새 id. */
    @Test
    fun definiteServerRefusalDropsRequestID(): Unit = runTest {
        val replies = ArrayDeque<Reply>(
            listOf(Reply.Json("""{"code":"P0001","message":"boom"}""", 400), status("ok", ""","team_id":"g-new","invite_code":"C0DE0001"""")),
        )
        val (h, groups) = make(
            teamMine = { mine(listOf(row("g-1", "그룹1"), row("g-new", "새 그룹", role = "owner"))) },
            route = { r -> if (r.rpcName == "team_create") replies.removeFirst() else null },
        )
        var made = 0
        val store = GroupCreateStore(groups, newRequestID = { "req-${++made}" })
        store.name = "새 그룹"
        store.submit()
        advanceUntilIdle()
        assertEquals(GroupListText.createFailed, store.notice)
        assertNull(store.pendingRequestID, "서버가 거절했다 — 쥘 id 가 없다")
        store.submit()
        advanceUntilIdle()
        assertEquals(listOf("req-1", "req-2"), h.calls("team_create").map { body(it)["p_request_id"]!!.jsonPrimitive.content }, "새 시도 = 새 id")
        assertEquals("g-new", store.created?.teamID)
        h.assertGroupClean()
    }

    /**
     * `team_create.link`(서버 초안 G04 · ◇38)를 그대로 쓴다 — 소속 invite 가 비어도. 결과를 모르는 실패 뒤 칸을 고쳐 같은 id 로 보내 서버가 앞 시도의 그룹을
     * 돌려주면(replay) 카드 · 공유 글은 서버가 아는 이름이다(고친 이름으로 잘못 초대하지 않게).
     */
    @Test
    fun createLinkAndReplayedNameComeFromServer(): Unit = runTest {
        val link = "https://aing-check.vercel.app/g/C0DE0001"
        val replies = ArrayDeque<Reply>(
            listOf(Reply.Offline, status("ok", ""","team_id":"g-new","invite_code":"C0DE0001","link":"$link","replayed":true""")),
        )
        val (h, groups) = make(
            teamMine = { mine(listOf(row("g-1", "그룹1"), row("g-new", "처음 이름", role = "owner"))) },
            route = { r -> if (r.rpcName == "team_create") replies.removeFirst() else null },
        )
        val store = GroupCreateStore(groups, ids())
        store.name = "처음 이름"
        store.submit()
        advanceUntilIdle()
        assertEquals(GroupListText.createAmbiguous, store.notice)
        store.name = "고친 이름"
        store.submit()
        advanceUntilIdle()
        val sent = h.calls("team_create").map { body(it)["p_request_id"]!!.jsonPrimitive.content }
        assertEquals(2, sent.size)
        assertEquals(sent[0], sent[1], "결과를 모르면 같은 id")
        assertEquals(GroupCreated("g-new", "처음 이름", "C0DE0001", link), store.created, "앞 시도가 만든 그룹 — 서버 이름 · 서버 링크")
        assertEquals(link, store.inviteLink, "소속 invite 가 비어도 만들기 응답의 링크")
        assertEquals("아잉체크 ‘처음 이름’ 그룹에 들어와요\n초대 코드: C0DE0001\n$link", store.shareText)
        assertEquals("g-new", groups.selectedGroupID)
        h.assertGroupClean()
    }

    @Test
    fun nameRules() {
        assertEquals("아잉", GroupNameRules.trimmed(" ​아잉﻿　\n"))
        assertNull(GroupNameRules.problem("가".repeat(20)))
        assertEquals(GroupListText.nameTooLong, GroupNameRules.problem("가".repeat(21)))
        assertNull(GroupNameRules.problem("😀".repeat(20)), "이모지 하나 = 스칼라 하나(서버 char_length)")
        assertEquals(20, GroupNameRules.length("😀".repeat(20)))
        assertEquals(GroupListText.nameRequired, GroupNameRules.problem("   "))
        assertEquals(GroupListText.nameHasControl, GroupNameRules.problem("아\u0007잉"))
        assertEquals("a b", GroupNameRules.cleaned("  a b  "))
        assertNull(GroupNameRules.cleaned(""))
    }

    @Test
    fun invalidNameMakesNoRequest(): Unit = runTest {
        val (h, groups) = make()
        val store = GroupCreateStore(groups, ids())
        store.name = "가".repeat(21)
        assertFalse(store.canSubmit)
        assertNull(store.submit())
        assertEquals(GroupListText.nameTooLong, store.notice)
        assertEquals(0, h.calls("team_create").size)
        h.assertGroupClean()
    }

    /** can_create_team=false → 양식 대신 중립 한 줄, 부르지 않는다. */
    @Test
    fun cannotCreateShowsNeutralLineAndNeverCalls(): Unit = runTest {
        val (h, groups) = make(bootstrap = GroupScreensTestKit.groupBootstrap(canCreate = false))
        val store = GroupCreateStore(groups, ids())
        assertFalse(store.canCreate)
        assertFalse(store.formOpen)
        store.name = "그룹"
        assertNull(store.submit())
        assertEquals(GroupListText.createUnavailable, store.notice)
        assertEquals(0, h.calls("team_create").size)
        h.assertGroupClean()
    }

    @Test
    fun suspendedNeverCalls(): Unit = runTest {
        val (h, groups) = make(bootstrap = GroupScreensTestKit.groupBootstrap(suspended = true))
        val store = GroupCreateStore(groups, ids())
        assertFalse(store.formOpen, "정지면 입구가 꺼진다")
        store.name = "그룹"
        assertNull(store.submit())
        assertEquals(GroupListText.createSuspended, store.notice)
        assertEquals(0, h.calls("team_create").size)
        h.assertGroupClean()
    }

    /** legacy: 문이 닫혀 있다 — 새 RPC 0회(create_team 도 부르지 않는다 — 옛 팀 만들기는 지금 탭 판 9 카드 몫). */
    @Test
    fun legacyMakesNoNewGroupCalls(): Unit = runTest {
        val (h, groups) = make(mode = TestServerMode.legacy)
        val store = GroupCreateStore(groups, ids())
        assertFalse(store.formOpen)
        store.name = "그룹"
        assertNull(store.submit())
        assertEquals(GroupListText.createNotEnabled, store.notice)
        assertEquals(0, h.server.requests.count { it.rpcName in GroupScreensTestKit.newGroupRpcs })
        assertEquals(0, h.server.requests.count { it.rpcName == "create_team" })
        h.assertClean()
    }

    /** '이 그룹에 내 근무가 보여요 [끄기]' — team_set_my_prefs(show_work) 낙관 반영 · 실패면 되돌림. */
    @Test
    fun showWorkLineTogglesAndRevertsOnFailure(): Unit = runTest {
        val prefsReplies = ArrayDeque<Reply>(
            listOf(
                status("ok", ""","prefs":{"show_work":false,"notify_muted":false,"chat_muted":false,"celebrate":true}"""),
                status("not_member"),
                Reply.Offline,
            ),
        )
        val (h, groups) = make(
            teamMine = { mine(listOf(row("g-1", "그룹1"), row("g-new", "새 그룹", role = "owner"))) },
            route = { r ->
                when (r.rpcName) {
                    "team_create" -> status("ok", ""","team_id":"g-new","invite_code":"C0DE0001"""")
                    "team_set_my_prefs" -> prefsReplies.removeFirst()
                    else -> null
                }
            },
        )
        val store = GroupCreateStore(groups, ids())
        store.name = "새 그룹"
        store.submit()
        advanceUntilIdle()
        val line = assertNotNull(store.showWork)
        line.toggle()
        assertFalse(line.showWork, "낙관 반영")
        assertTrue(line.isSaving)
        advanceUntilIdle()
        assertFalse(line.showWork)
        assertEquals(GroupListText.showWorkOff, line.text)
        assertEquals(GroupListText.turnOn, line.actionTitle)
        val first = h.calls("team_set_my_prefs").single()
        assertEquals("""{"p_team_id":"g-new","p_patch":{"show_work":false}}""", first.bodyText, "키는 show_work 하나")

        line.toggle()
        advanceUntilIdle()
        assertFalse(line.showWork, "not_member — 되돌림")
        assertEquals(GroupListText.showWorkFailed, line.failure)
        line.toggle()
        advanceUntilIdle()
        assertFalse(line.showWork, "연결 실패 — 되돌림")
        assertEquals(3, h.calls("team_set_my_prefs").size)
        h.assertGroupClean()
    }
}
