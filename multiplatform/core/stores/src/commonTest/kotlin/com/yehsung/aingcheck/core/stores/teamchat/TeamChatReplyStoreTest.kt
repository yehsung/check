// 계약: .claude/mobile-dev-1217/reply-1218/CONTRACT-reply-server.md §1 · §2
// 〔판 16 다음 · 답장〕 대화방 답장 스토어: 문 · 가린 글엔 [답장] 없음 · p_reply_to 는 숫자 · reply_to 를 줄에 옮김(가린 줄은 null) ·
// reply_unavailable 면 글은 칸에 그대로 · 띠는 내리고 한 줄 · 함수가 p_reply_to 를 모르면(옛 서버) 한 번 키 없이 다시 — 대화방을 숨기지 않는다.
package com.yehsung.aingcheck.core.stores.teamchat

import com.yehsung.aingcheck.core.rules.text.ChatReplyText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class TeamChatReplyStoreTest {
    private val me = StoreHarness.ME

    private val group =
        """{"team_id":"$TEAM_A","name":"우리 팀","role":"member","visibility":"public","join_policy":"open","admin_managed":false,""" +
            """"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,""" +
            """"pending_requests":0,"chat_unread":0,"invite_by_members":false}"""

    private fun person(id: String): String =
        """{"user_id":"$id","display_name":"${if (id == me) "나" else "가나"}","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

    private fun msg(id: Long, from: String, at: String, body: String = "글 $id", hidden: Boolean = false, replyTo: String = "null"): String =
        """{"message_id":$id,"from":${person(from)},"from_deleted":false,"body":"$body","photo":null,"created_at":"$at",""" +
            """"hidden":$hidden,"hidden_kind":null,"reactions":[],"reply_to":$replyTo}"""

    private val quoted = """{"message_id":3,"user_id":"$OTHER","name":"가나","mine":false,"kind":"text","preview":"글 3","gone":false}"""

    private val bootOn = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"chat_reply\":true")

    private class Env(val h: StoreHarness, val store: TeamChatStore) {
        fun sends(): List<String> = h.server.requests.filter { it.rpcName == "team_chat_send" }.map { it.bodyText }
        fun row(id: Long): TeamChatRowModel = store.rows(TEAM_A).single { it.messageID == id }
    }

    private suspend fun TestScope.make(bootstrap: String = bootOn, send: (RecordedRequest) -> Reply? = { null }): Env {
        val h = StoreHarness(this) { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> Reply.Json("""{"status":"ok","mode":"group","teams":[$group],"requests_out":[]}""")
                ServerModeFixtures.APP_BOOTSTRAP -> Reply.Json(bootstrap)
                "team_chat_mark_read" -> Reply.Json("""{"status":"ok"}""")
                "team_chat_unread" -> Reply.Json("""{"status":"ok","items":[]}""")
                "team_chat_page" -> Reply.Json(
                    """{"status":"ok","items":[${msg(1, me, "2026-09-17T05:04:00Z", replyTo = quoted)},""" +
                        """${msg(2, OTHER, "2026-09-17T05:03:00Z", hidden = true, replyTo = quoted)},${msg(3, OTHER, "2026-09-17T05:02:00Z")}],"next":null}""",
                )
                "team_chat_send" -> send(r) ?: Reply.Json("""{"status":"ok","message_id":9,"created_at":"2026-09-17T05:05:00Z"}""")
                else -> null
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

    // 없으면: 받은 답장이 보통 글로 보이거나 · 가린 글 자리표에 원글이 새거나 · 가린 글에 [답장]이 선다.
    @Test
    fun rowsCarryTheQuoteButHiddenRowsDoNot(): Unit = runTest {
        val e = make()
        assertEquals("3", e.row(1).replyTo?.messageID)
        assertEquals("가나님에게 답장", ChatReplyText.label(e.row(1).replyTo!!))
        assertNull(e.row(2).replyTo, "가린 글에 원글이 남았다")
        assertTrue(e.store.canReply(e.row(3)))
        assertFalse(e.store.canReply(e.row(2)), "가린 글에 [답장]")
        val off = make(bootstrap = ServerModeFixtures.appBootstrapGroup)
        assertFalse(off.store.canReply(off.row(3)), "스위치 꺼짐")
        assertEquals("3", off.row(1).replyTo?.messageID, "받은 답장은 문과 상관없이 그린다")
    }

    // 없으면: 그룹 원글 id 가 글자로 실려 서버가 거절하거나 · ok 뒤에도 띠가 남는다.
    @Test
    fun sendingCarriesANumericReplyID(): Unit = runTest {
        val e = make()
        e.store.startReply(TEAM_A, e.store.quote(e.row(3)))
        e.store.setDraft("좋아요", TEAM_A)
        assertTrue(e.store.send(TEAM_A))
        advanceUntilIdle()
        assertTrue(e.sends().single().contains("\"p_reply_to\":3"), e.sends().single())
        assertNull(e.store.replyDraft(TEAM_A))
        assertEquals("", e.store.draft(TEAM_A))
    }

    // 없으면: 답할 수 없는 원글인데 쓴 글이 지워지거나 띠가 남는다.
    @Test
    fun replyUnavailableKeepsTheTextAndSaysSo(): Unit = runTest {
        val e = make(send = { Reply.Json("""{"status":"reply_unavailable"}""") })
        e.store.startReply(TEAM_A, e.store.quote(e.row(3)))
        e.store.setDraft("좋아요", TEAM_A)
        e.store.send(TEAM_A)
        advanceUntilIdle()
        assertEquals("좋아요", e.store.draft(TEAM_A))
        assertNull(e.store.replyDraft(TEAM_A))
        assertEquals(ChatReplyText.unavailable, e.store.notice)
        assertTrue(e.store.gateOpen && !e.store.serverUnavailable, "대화방을 숨겼다")
    }

    // 없으면: p_reply_to 를 모르는 옛 서버(PGRST202)에서 대화방이 '쓸 수 없음'으로 숨는다.
    @Test
    fun anOldServerGetsThePlainSendOnce(): Unit = runTest {
        val e = make(send = { r -> if (r.bodyText.contains("p_reply_to")) Reply.missingFunction else null })
        e.store.startReply(TEAM_A, e.store.quote(e.row(3)))
        e.store.setDraft("좋아요", TEAM_A)
        e.store.send(TEAM_A)
        advanceUntilIdle()
        assertEquals(2, e.sends().size)
        assertFalse(e.sends().last().contains("p_reply_to"))
        assertFalse(e.store.serverUnavailable, "옛 서버라고 대화방을 숨겼다")
        assertEquals("", e.store.draft(TEAM_A), "보통 글로는 나갔다")
    }

    private companion object {
        const val TEAM_A = "11111111-1111-4111-8111-111111111111"
        const val OTHER = "22222222-2222-4222-8222-222222222222"
    }
}
