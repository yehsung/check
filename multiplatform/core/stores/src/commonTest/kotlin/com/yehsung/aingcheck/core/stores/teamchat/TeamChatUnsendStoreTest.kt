// 계약: .claude/feature-survey-1218/deferred/server/A06-chat-unsend-contract.md §2 · §3
// 〔판 16 다음 · 미룬 A06〕 대화방 내 글 10분 안 지우기 스토어: 문(스위치) · 내 글만 · 10분 안만 · 지운 뒤 그 자리 '지운 글이에요'(사진 · 반응 비움) ·
// too_late 한 줄 · not_enabled 면 문 닫힘 · 자리표엔 다시 [지우기] 없음.
package com.yehsung.aingcheck.core.stores.teamchat

import com.yehsung.aingcheck.core.rules.text.ChatUnsendText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class TeamChatUnsendStoreTest {
    private val me = StoreHarness.ME

    private val group =
        """{"team_id":"$TEAM_A","name":"우리 팀","role":"member","visibility":"public","join_policy":"open","admin_managed":false,""" +
            """"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,""" +
            """"pending_requests":0,"chat_unread":0,"invite_by_members":false}"""

    private fun person(id: String): String =
        """{"user_id":"$id","display_name":"${if (id == me) "나" else "가나"}","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

    // 시험 시계 = 2026-09-17 05:05:00Z(StoreFixtures demo) — 글 시각은 그 앞으로 둔다.
    private fun msg(id: Long, from: String, at: String, body: String = "글 $id"): String =
        """{"message_id":$id,"from":${person(from)},"from_deleted":false,"body":"$body","photo":null,"created_at":"$at",""" +
            """"hidden":false,"hidden_kind":null,"reactions":[{"key":"like","count":1,"mine":true}]}"""

    private fun page(vararg items: String): Reply = Reply.Json("""{"status":"ok","items":[${items.joinToString(",")}],"next":null}""")

    private val bootOn = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"chat_unsend\":true")

    private class Env(val h: StoreHarness, val store: TeamChatStore) {
        fun all(rpc: String): List<RecordedRequest> = h.server.requests.filter { it.rpcName == rpc }
        fun row(id: Long): TeamChatRowModel = store.rows(TEAM_A).single { it.messageID == id }
    }

    private suspend fun TestScope.make(bootstrap: String = bootOn, route: (RecordedRequest) -> Reply? = { null }): Env {
        val h = StoreHarness(this) { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> Reply.Json("""{"status":"ok","mode":"group","teams":[$group],"requests_out":[]}""")
                ServerModeFixtures.APP_BOOTSTRAP -> Reply.Json(bootstrap)
                "team_chat_mark_read" -> Reply.Json("""{"status":"ok"}""")
                "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[]}""")
                "team_chat_page" -> page(
                    msg(1, me, "2026-09-17T05:04:00Z"),
                    msg(2, me, "2026-09-17T04:50:00Z"),
                    msg(3, OTHER, "2026-09-17T05:04:30Z"),
                )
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
        store.open(TEAM_A)
        advanceUntilIdle()
        return Env(h, store)
    }

    // 없으면: 남의 글 · 10분 지난 글 · 스위치 꺼진 날에도 [지우기]가 서서 누르면 not_found · too_late · not_enabled 만 받는다.
    @Test
    fun onlyMyRecentMessagesWithTheSwitchOnOfferDelete(): Unit = runTest {
        val on = make()
        assertTrue(on.store.canUnsend(TEAM_A, on.row(1)), "내 글 · 1분 전")
        assertFalse(on.store.canUnsend(TEAM_A, on.row(2)), "내 글 · 15분 전")
        assertFalse(on.store.canUnsend(TEAM_A, on.row(3)), "남의 글")
        on.h.assertClean()
        val off = make(bootstrap = ServerModeFixtures.appBootstrapGroup)
        assertFalse(off.store.canUnsend(TEAM_A, off.row(1)), "스위치 꺼짐")
        assertNull(off.store.unsend(TEAM_A, 1))
        advanceUntilIdle()
        assertEquals(0, off.all("team_chat_unsend").size)
        off.h.assertClean()
    }

    // 없으면: 지운 뒤에도 본문 · 반응이 남거나(다음 신호까지) · 자리표에 또 [지우기]가 선다.
    @Test
    fun deletingTurnsTheRowIntoThePlaceholderRightAway(): Unit = runTest {
        val e = make(route = { r ->
            if (r.rpcName == "team_chat_unsend") Reply.Json("""{"status":"ok","message_id":1,"changed":true,"body":"지운 글이에요"}""") else null
        })
        e.store.unsend(TEAM_A, 1)
        advanceUntilIdle()
        val sent = e.all("team_chat_unsend").single()
        val body = SwiftJson.parse(sent.bodyText).jsonObject
        assertEquals(TEAM_A, body["p_team_id"]!!.jsonPrimitive.content)
        assertEquals(1L, body["p_message_id"]!!.jsonPrimitive.long)
        assertEquals(ChatUnsendText.placeholder, e.row(1).body)
        assertEquals(null, e.row(1).photo)
        assertTrue(e.store.messages.single { it.messageId == 1L }.reactions.isEmpty(), "반응도 지운다")
        assertFalse(e.store.canUnsend(TEAM_A, e.row(1)), "자리표엔 다시 [지우기]가 없다")
        assertNull(e.store.notice)
        e.h.assertClean()
    }

    // 없으면: 10분 경계를 넘긴 글이 말없이 그대로 있거나 · 스위치가 꺼진 뒤에도 [지우기]가 남는다.
    @Test
    fun tooLateSaysSoAndNotEnabledClosesTheDoor(): Unit = runTest {
        var status = "too_late"
        val e = make(route = { r ->
            if (r.rpcName == "team_chat_unsend") Reply.Json(if (status == "too_late") """{"status":"too_late","minutes":10}""" else """{"status":"$status"}""") else null
        })
        e.store.unsend(TEAM_A, 1)
        advanceUntilIdle()
        assertEquals(ChatUnsendText.tooLate, e.store.notice)
        assertEquals("글 1", e.row(1).body, "그대로")
        status = "not_enabled"
        e.store.unsend(TEAM_A, 1)
        advanceUntilIdle()
        assertTrue(e.store.unsendDoorClosed)
        assertFalse(e.store.canUnsend(TEAM_A, e.row(1)))
        e.h.assertClean()
    }

    companion object {
        const val TEAM_A = "11111111-1111-4111-8111-111111111111"
        const val OTHER = "22222222-2222-4222-8222-222222222222"
    }
}
