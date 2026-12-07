// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §2-1 · §2-6 · 아이폰 인계 .claude/phone-1024/HANDOFF-A46-ios-1206.md §2 · §3
// 〔판 13 · A46〕 그룹장 · 부그룹장 대화방 글 가리기 스토어: 문(스위치) · 사람(그룹장 · 부그룹장 · 소마 아님) · 내 글도 · 부그룹장 ↔ 그룹장 글 ·
// 가린 뒤 답의 hidden_kind 대로 자리표 · 다시 보이기 뒤 team_chat_items([id]) · 거절 까닭 한 줄 · admin_hidden 이면 운영자 자리표 · 404/not_enabled 문 닫힘.
package com.yehsung.aingcheck.core.stores.teamchat

import com.yehsung.aingcheck.core.rules.text.TeamChatHideText
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class TeamChatHideStoreTest {
    private val me = StoreHarness.ME

    private fun group(role: String, adminManaged: Boolean = false): String =
        """{"team_id":"$TEAM_A","name":"우리 팀","role":"$role","visibility":"public","join_policy":"open","admin_managed":$adminManaged,""" +
            """"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,""" +
            """"pending_requests":0,"chat_unread":0,"invite_by_members":false}"""

    private fun person(id: String, name: String): String =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

    private fun msg(id: Long, from: String = OTHER, hidden: Boolean = false, hiddenKind: String? = null, body: String = "글 $id"): String =
        """{"message_id":$id,"from":${person(from, if (from == me) "나" else "가나")},"from_deleted":false,""" +
            """"body":${if (hidden) "null" else "\"$body\""},"photo":null,"created_at":"2026-12-01T00:00:0${id % 10}Z",""" +
            """"hidden":$hidden,"hidden_kind":${hiddenKind?.let { "\"$it\"" } ?: "null"},"reactions":[]}"""

    private fun page(vararg items: String): Reply = Reply.Json("""{"status":"ok","items":[${items.joinToString(",")}],"next":null}""")

    private fun hideOK(id: Long, hidden: Boolean, kind: String?): Reply =
        Reply.Json("""{"status":"ok","message_id":$id,"hidden":$hidden,"changed":true,"hidden_kind":${kind?.let { "\"$it\"" } ?: "null"}}""")

    private fun boardMember(id: String, role: String): String =
        """{"user_id":"$id","display_name":"이름","avatar_url":null,"character":"fox","status_message":null,""" +
            """"role":"$role","center":null,"focus_mode":false,"badge":null,"work":{"visible":true,"is_working":false}}"""

    private fun board(vararg members: String): Reply = Reply.Json(
        """{"status":"ok","team":{"team_id":"$TEAM_A","name":"우리 팀","weekly_goal_hours":40,"member_count":${members.size},"my_role":"deputy"},""" +
            """"members":[${members.joinToString(",")}]}""",
    )

    private val bootOn = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"team_chat_hide\":true")

    private class Env(val h: StoreHarness, val store: TeamChatStore) {
        fun body(r: RecordedRequest): JsonObject = SwiftJson.parse(r.bodyText).jsonObject
        fun all(rpc: String): List<RecordedRequest> = h.server.requests.filter { it.rpcName == rpc }
        fun count(rpc: String): Int = all(rpc).size
        fun row(id: Long): TeamChatRowModel = store.rows(TEAM_A).single { it.messageID == id }
    }

    private suspend fun TestScope.make(
        role: String = "owner",
        adminManaged: Boolean = false,
        bootstrap: String = bootOn,
        route: (RecordedRequest) -> Reply? = { null },
    ): Env {
        val h = StoreHarness(this) { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE ->
                    Reply.Json("""{"status":"ok","mode":"group","teams":[${group(role, adminManaged)}],"requests_out":[]}""")
                ServerModeFixtures.APP_BOOTSTRAP -> Reply.Json(bootstrap)
                "team_chat_mark_read" -> Reply.Json("""{"status":"ok"}""")
                "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[]}""")
                else -> route(r)
            }
        }
        h.serverMode = com.yehsung.aingcheck.testkit.mock.TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$me","bootstrap":$bootstrap}""")
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        store.coalesceSeconds = 1.0
        h.signIn(me)
        groups.refresh()
        advanceUntilIdle()
        return Env(h, store)
    }

    // ---------------------------------------------------------------- 문 · 사람

    // 없으면: 스위치가 꺼진 날 · 그룹원 · 운영자 관리 그룹(소마)에도 [가리기]가 서서 누르면 not_enabled · forbidden 만 받는다.
    @Test
    fun onlyStaffOfAnOrdinaryGroupWithTheSwitchOnGetsTheMenu(): Unit = runTest {
        data class Case(val role: String, val adminManaged: Boolean, val boot: String, val expected: Boolean)
        val cases = listOf(
            Case("owner", false, bootOn, true),
            Case("deputy", false, bootOn, true),
            Case("member", false, bootOn, false),
            Case("owner", true, bootOn, false),
            Case("owner", false, ServerModeFixtures.appBootstrapGroup, false),
        )
        for (c in cases) {
            val e = make(role = c.role, adminManaged = c.adminManaged, bootstrap = c.boot, route = { r ->
                when (r.rpcName) {
                    "team_chat_page" -> page(msg(1), msg(2, from = me), msg(3, hidden = true, hiddenKind = "leader"))
                    // 부그룹장은 방을 열 때 명단을 받는다(가나 = 그룹원).
                    "team_status_board" -> board(boardMember(me, "deputy"), boardMember(OTHER, "member"))
                    else -> null
                }
            })
            e.store.open(TEAM_A)
            advanceUntilIdle()
            assertEquals(c.expected, e.store.canHide(TEAM_A, e.row(1)), "남의 글 [가리기] — $c")
            assertEquals(c.expected, e.store.canHide(TEAM_A, e.row(2)), "내 글도 [가리기] — $c")
            assertEquals(c.expected, e.store.canUnhide(TEAM_A, e.row(3)), "그룹장 가림 자리표 [다시 보이기] — $c")
            assertFalse(e.store.canHide(TEAM_A, e.row(3)), "가린 글은 또 못 가린다 — $c")
            assertFalse(e.store.canUnhide(TEAM_A, e.row(1)), "안 가린 글엔 [다시 보이기]가 없다 — $c")
            if (!c.expected) {
                assertNull(e.store.setHidden(TEAM_A, 1, true))
                advanceUntilIdle()
                assertEquals(0, e.count("team_chat_hide"), "메뉴가 없는 사람은 묻지도 않는다 — $c")
            }
            e.h.assertClean()
        }
    }

    // 없으면: 그룹장 · 부그룹장이 가린 글이 '운영자가 가린 글이에요'로 보이거나 · 운영자 가림 자리표에 [다시 보이기]가 서서 admin_hidden 만 받는다.
    @Test
    fun leaderPlaceholderSaysSoAndAdminPlaceholderOffersNothing(): Unit = runTest {
        val e = make(route = { r ->
            if (r.rpcName == "team_chat_page") page(msg(1, hidden = true, hiddenKind = "leader"), msg(2, hidden = true, hiddenKind = "admin"), msg(3, hidden = true))
            else null
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertEquals(TeamChatHideText.leaderHiddenBody, e.row(1).body)
        assertTrue(e.row(1).hiddenByLeader)
        for (id in listOf(2L, 3L)) {
            assertEquals(TeamChatText.hiddenBody, e.row(id).body, "운영자 · 칸 없음은 지금 글 그대로($id)")
            assertFalse(e.row(id).hiddenByLeader)
            assertFalse(e.store.canUnhide(TEAM_A, e.row(id)))
        }
        assertFalse(e.row(1).canReport, "가린 자리표엔 신고가 없다")
        // 〔판 14 · 아이폰과 맞추기〕 그룹장이 가린 자리표엔 [차단]도 없다(아이폰 1.0.24). 운영자 가림 자리표는 예전 그대로 [차단]만.
        assertFalse(e.row(1).canBlock, "그룹장 가림 자리표 — [차단] 없음")
        assertTrue(e.row(2).canBlock, "운영자 가림 자리표 — [차단] 그대로")
        e.h.assertClean()
    }

    // ---------------------------------------------------------------- 가리기

    // 없으면: 가린 뒤에도 본문이 그대로 남거나(다음 신호까지) · p_hidden 이 안 실려 서버 기본값에 기대거나 · 답을 기다리는 동안 또 눌러 두 번 간다.
    @Test
    fun hidingTurnsTheRowIntoThePlaceholderFromTheAnswer(): Unit = runTest {
        val gate = CompletableDeferred<Unit>()
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(msg(5, from = me), msg(4))
                "team_chat_hide" -> Reply.Gate(gate, hideOK(4, true, "leader"))
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertNotNull(e.store.setHidden(TEAM_A, 4, true))
        runCurrent()
        assertFalse(e.store.canHide(TEAM_A, e.row(4)), "답을 기다리는 글은 메뉴를 잠근다")
        assertNull(e.store.setHidden(TEAM_A, 4, true))
        val body = e.body(e.all("team_chat_hide").single())
        assertEquals(TEAM_A, body["p_team_id"]!!.jsonPrimitive.content)
        assertEquals(4L, body["p_message_id"]!!.jsonPrimitive.long)
        assertEquals("true", body["p_hidden"]!!.jsonPrimitive.content)
        gate.complete(Unit)
        advanceUntilIdle()
        val row = e.row(4)
        assertTrue(row.isHidden)
        assertTrue(row.hiddenByLeader)
        assertEquals(TeamChatHideText.leaderHiddenBody, row.body)
        assertTrue(e.store.canUnhide(TEAM_A, row))
        assertEquals(TeamChatHideText.hidden, e.store.notice)
        assertFalse(e.store.noticeIsError)
        e.h.assertClean()
    }

    // 없으면: 이미 운영자가 가린 글을 그룹장이 가리면(답 hidden_kind:'admin') '그룹장이 가린 글이에요' + [다시 보이기]가 서서 누르면 admin_hidden 만 받는다.
    @Test
    fun answerKindDecidesThePlaceholder(): Unit = runTest {
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(msg(5, from = me))
                "team_chat_hide" -> Reply.Json("""{"status":"ok","message_id":5,"hidden":true,"changed":false,"hidden_kind":"admin"}""")
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertTrue(e.store.canHide(TEAM_A, e.row(5)), "내 글도 가릴 수 있다")
        e.store.setHidden(TEAM_A, 5, true)
        advanceUntilIdle()
        assertEquals(TeamChatText.hiddenBody, e.row(5).body)
        assertFalse(e.store.canUnhide(TEAM_A, e.row(5)))
        e.h.assertClean()
    }

    // ---------------------------------------------------------------- 다시 보이기

    // 없으면: 다시 보이게 해도 자리표가 그대로라 방을 다시 열 때까지 글이 안 돌아오거나 · 방 전체를 다시 받는다.
    @Test
    fun unhidingRefetchesThatOneMessage(): Unit = runTest {
        val e = make(route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(msg(9, hidden = true, hiddenKind = "leader"), msg(8))
                "team_chat_hide" -> hideOK(9, false, null)
                "team_chat_items" -> Reply.Json("""{"status":"ok","items":[${msg(9, body = "되살아난 글")}]}""")
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        val pages = e.count("team_chat_page")
        assertNotNull(e.store.setHidden(TEAM_A, 9, false))
        advanceUntilIdle()
        assertEquals("false", e.body(e.all("team_chat_hide").single())["p_hidden"]!!.jsonPrimitive.content)
        val items = e.all("team_chat_items").single()
        assertEquals(listOf(9L), e.body(items)["p_ids"]!!.jsonArray.map { it.jsonPrimitive.long }, "그 글 하나만")
        assertEquals(pages, e.count("team_chat_page"), "방을 다시 받지 않는다")
        assertFalse(e.row(9).isHidden)
        assertEquals("되살아난 글", e.row(9).body)
        assertEquals(TeamChatHideText.unhidden, e.store.notice)
        e.h.assertClean()
    }

    // ---------------------------------------------------------------- 거절 · 문

    // 없으면: 서버가 거절해도 무엇 때문인지 말하지 않거나 · 운영자가 가린 글을 그룹장 자리표로 둔 채 [다시 보이기]를 계속 세운다.
    @Test
    fun refusalsSayWhyAndAdminHiddenTurnsIntoTheAdminPlaceholder(): Unit = runTest {
        data class Case(val status: String, val hide: Boolean, val text: String)
        val cases = listOf(
            Case("forbidden", true, TeamChatHideText.forbiddenHide),
            Case("forbidden", false, TeamChatHideText.forbiddenUnhide),
            Case("admin_decided", true, TeamChatHideText.adminDecided),
            Case("admin_hidden", false, TeamChatHideText.adminHidden),
            Case("not_found", true, TeamChatHideText.notFound),
            Case("suspended", true, TeamChatHideText.suspended),
            Case("invalid", true, TeamChatHideText.failedHide),
            Case("invalid", false, TeamChatHideText.failedUnhide),
        )
        for (c in cases) {
            val target = if (c.hide) msg(3) else msg(3, hidden = true, hiddenKind = "leader")
            val e = make(route = { r ->
                when (r.rpcName) {
                    "team_chat_page" -> page(target)
                    "team_chat_hide" -> Reply.Json("""{"status":"${c.status}"}""")
                    else -> null
                }
            })
            e.store.open(TEAM_A)
            advanceUntilIdle()
            e.store.setHidden(TEAM_A, 3, c.hide)
            advanceUntilIdle()
            assertEquals(c.text, e.store.notice, "$c")
            assertTrue(e.store.noticeIsError)
            assertEquals(!c.hide, e.row(3).isHidden, "거절이면 그대로 — $c")
            if (c.status == "admin_hidden") {
                assertFalse(e.row(3).hiddenByLeader, "운영자 가림으로 바꾼다")
                assertEquals(TeamChatText.hiddenBody, e.row(3).body)
                assertFalse(e.store.canUnhide(TEAM_A, e.row(3)), "메뉴가 사라진다")
            } else if (!c.hide) {
                assertTrue(e.store.canUnhide(TEAM_A, e.row(3)), "다시 할 수 있다 — $c")
            }
            assertEquals(0, e.count("team_chat_items"))
            e.h.assertClean()
        }
    }

    // 없으면: 서버를 되돌린 날(함수 없음 404) · 스위치를 끈 날(not_enabled) [가리기]가 계속 서서 누를 때마다 실패한다.
    @Test
    fun missingFunctionOrNotEnabledClosesTheMenuForThisLogin(): Unit = runTest {
        for (answer in listOf<Reply>(Reply.missingFunction, Reply.Json("""{"status":"not_enabled"}"""))) {
            val e = make(route = { r ->
                when (r.rpcName) {
                    "team_chat_page" -> page(msg(2))
                    "team_chat_hide" -> answer
                    else -> null
                }
            })
            e.store.open(TEAM_A)
            advanceUntilIdle()
            e.store.setHidden(TEAM_A, 2, true)
            advanceUntilIdle()
            assertEquals(TeamChatHideText.closed, e.store.notice, "$answer")
            assertFalse(e.store.hideOn)
            assertFalse(e.store.canHide(TEAM_A, e.row(2)))
            assertFalse(e.row(2).isHidden)
            assertNull(e.store.setHidden(TEAM_A, 2, true))
            advanceUntilIdle()
            assertEquals(1, e.count("team_chat_hide"))
            e.store.reset()
            assertFalse(e.store.hideDoorClosed, "로그아웃이 문을 되연다")
            e.h.assertClean()
        }
    }

    // ---------------------------------------------------------------- 부그룹장 ↔ 그룹장 글

    // 없으면: 부그룹장에게 그룹장 글의 [가리기]가 서서 누르면 forbidden 만 받는다(명단을 아는데도) · 명단을 모를 때 메뉴가 아예 안 선다.
    @Test
    fun deputyGetsNoHideOnTheOwnersPostOnceTheRosterIsKnown(): Unit = runTest {
        val e = make(role = "deputy", route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(msg(1, from = OWNER), msg(2, from = OTHER), msg(3, from = OWNER, hidden = true, hiddenKind = "leader"))
                "team_status_board" -> board(boardMember(OWNER, "owner"), boardMember(me, "deputy"), boardMember(OTHER, "member"))
                else -> null
            }
        })
        e.store.open(TEAM_A)
        advanceUntilIdle()
        assertEquals(1, e.count("team_status_board"), "부그룹장이 방을 열면 명단을 한 번 받는다")
        assertFalse(e.store.canHide(TEAM_A, e.row(1)), "그룹장 글")
        assertFalse(e.store.canUnhide(TEAM_A, e.row(3)), "그룹장 글 자리표")
        assertTrue(e.store.canHide(TEAM_A, e.row(2)), "그룹원 글")
        e.h.assertClean()

        // 명단을 모르면(받지 못함) 세운다 — 서버 forbidden 한 줄.
        val unknown = make(role = "deputy", route = { r ->
            when (r.rpcName) {
                "team_chat_page" -> page(msg(1, from = OWNER))
                "team_status_board" -> Reply.Json("""{"status":"not_member"}""")
                else -> null
            }
        })
        unknown.store.open(TEAM_A)
        advanceUntilIdle()
        assertTrue(unknown.store.canHide(TEAM_A, unknown.row(1)))
        unknown.h.assertClean()

        // 그룹장은 명단을 받지 않는다(가릴 수 없는 글이 없다).
        val owner = make(role = "owner", route = { r -> if (r.rpcName == "team_chat_page") page(msg(1, from = OTHER)) else null })
        owner.store.open(TEAM_A)
        advanceUntilIdle()
        assertEquals(0, owner.count("team_status_board"))
        owner.h.assertClean()
    }

    private companion object {
        const val TEAM_A = "11111111-1111-4111-8111-111111111111"
        const val OTHER = "22222222-2222-4222-8222-222222222222"
        const val OWNER = "33333333-3333-4333-8333-333333333333"
    }
}
