// 계약: .claude/mobile-dev-1217/reply-1218/CONTRACT-reply-server.md §0 · §1 · 글 STRINGS-reply.md
// 〔판 16 다음 · 답장〕 1:1 답장 스토어: 문(chat_reply) · [답장] 세우는 글 · 띠(세움 · 바꿈 · ✕) · 보내기에 p_reply_to(답장일 때만 키) ·
// 보내면 띠가 내려가고 보내는 중 말풍선이 원글을 안다 · reply_unavailable 면 띠는 내린 채 글은 칸으로 + '원래 글에 답할 수 없어요' · 다시 보내면 보통 글.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.ChatReplyText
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
class MessageReplyStoreTest {
    private val peer = "peer-a"
    private val bootOn = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"chat_reply\":true")

    private class Rig(val h: StoreHarness, val store: MessagesStore, val server: ReachServer) {
        fun sendBodies(): List<String> = h.storeRequests.filter { it.rpcName == "send_message" }.map { it.bodyText }
        fun entry(id: String): MessageEntry = store.history.single { it.id == id }
    }

    private suspend fun TestScope.rig(bootstrap: String = bootOn): Rig {
        val server = ReachServer().apply {
            this.bootstrap = bootstrap
            rows += ReachServer.Row("m-theirs", peer, at = 400, mine = false, canSend = true)
            rows += ReachServer.Row("m-mine", peer, at = 300, mine = true, canSend = true)
        }
        val h = StoreHarness(this) { r -> server.route(r) }
        h.serverMode = com.yehsung.aingcheck.testkit.mock.TestServerMode.group
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.appDidBecomeActive()
        store.conversationDidAppear(peer, "t-$peer")
        advanceUntilIdle()
        return Rig(h, store, server)
    }

    // 없으면: 스위치가 꺼진 날에도 [답장]이 서거나 · 띠가 서서 서버가 무시할 p_reply_to 를 싣는다.
    @Test
    fun theSwitchGatesTheMenuAndTheStrip(): Unit = runTest {
        val off = rig(bootstrap = ServerModeFixtures.appBootstrapGroup)
        assertFalse(off.store.replyOn)
        assertFalse(off.store.canReply(off.entry("m-theirs")))
        off.store.startReply(peer, off.store.quote(off.entry("m-theirs")))
        assertNull(off.store.replyDraft(peer), "문이 닫혔는데 띠가 섰다")
        val on = rig()
        assertTrue(on.store.canReply(on.entry("m-theirs")))
        assertTrue(on.store.canReply(on.entry("m-mine")))
        on.store.startReply(peer, on.store.quote(on.entry("m-mine")))
        assertEquals(ChatReplyText.toMe, ChatReplyText.label(on.store.replyDraft(peer)!!), "내 글이면 '나에게 답장'")
        on.store.startReply(peer, on.store.quote(on.entry("m-theirs")))
        assertEquals("m-theirs", on.store.replyDraft(peer)?.messageID, "다른 글에 또 누르면 띠가 바뀐다")
        on.store.cancelReply(peer)
        assertNull(on.store.replyDraft(peer))
    }

    // 없으면: 답장인데 p_reply_to 가 안 실리거나 · 보통 글에 p_reply_to:null 이 실려 바이트가 바뀌거나 · 보낸 뒤에도 띠가 남는다.
    @Test
    fun sendingCarriesTheOriginalAndDropsTheStrip(): Unit = runTest {
        val r = rig()
        r.store.startReply(peer, r.store.quote(r.entry("m-theirs")))
        r.store.setDraft("좋아요", peer)
        assertTrue(r.store.sendDraft(peer, isComposing = false))
        // 누른 그 순간(왕복 전) — 띠는 내려가고 자리 말풍선이 원글을 쥔다.
        assertNull(r.store.replyDraft(peer), "보냈는데 띠가 남았다")
        assertEquals("m-theirs", r.store.pendingOutgoing.lastOrNull()?.replyTo?.messageID, "보내는 중 말풍선이 원글을 모른다")
        advanceUntilIdle()
        assertTrue(r.sendBodies().single().contains("\"p_reply_to\":\"m-theirs\""), r.sendBodies().single())
        r.store.setDraft("그냥 글", peer)
        r.store.sendDraft(peer, isComposing = false)
        advanceUntilIdle()
        assertFalse(r.sendBodies().last().contains("p_reply_to"), "보통 글에 답장 키가 실렸다: ${r.sendBodies().last()}")
    }

    // 없으면: 답할 수 없는 원글인데 글이 사라지거나(칸이 빈다) · 띠가 남아 다시 보내도 같은 거절을 받는다.
    @Test
    fun replyUnavailableKeepsTheTextAndDropsTheStrip(): Unit = runTest {
        val r = rig()
        r.server.sendReply = Reply.Json("""{"status":"reply_unavailable"}""")
        r.store.startReply(peer, r.store.quote(r.entry("m-theirs")))
        r.store.setDraft("좋아요", peer)
        r.store.sendDraft(peer, isComposing = false)
        advanceUntilIdle()
        assertEquals("좋아요", r.store.draft(peer), "쓴 글이 칸으로 안 돌아왔다")
        assertNull(r.store.replyDraft(peer), "답할 수 없는 원글인데 띠가 남았다")
        assertEquals(ChatReplyText.unavailable, r.store.sendNotices[peer])
        assertTrue(r.store.pendingOutgoing.none { it.peerUserID == peer }, "자리 말풍선이 남았다")
        // 망 실패면 느낌표 줄이 원글을 쥔 채 남는다 — [다시 보내기]가 같은 답장으로 간다. 띠는 내려간 그대로.
        r.server.sendReply = Reply.Offline
        r.store.startReply(peer, r.store.quote(r.entry("m-theirs")))
        r.store.sendDraft(peer, isComposing = false)
        advanceUntilIdle()
        val failed = r.store.pendingOutgoing.single { it.peerUserID == peer }
        assertEquals("m-theirs", failed.replyTo?.messageID, "망 실패인데 답장을 잃었다")
        r.server.sendReply = Reply.Json("""{"status":"ok"}""")
        assertTrue(r.store.resendFailed(failed.id))
        advanceUntilIdle()
        assertTrue(r.sendBodies().last().contains("\"p_reply_to\":\"m-theirs\""), r.sendBodies().last())
        // 다른 거절이면 글과 함께 띠도 돌아온다.
        r.server.sendReply = Reply.Json("""{"status":"target_focused"}""")
        r.store.startReply(peer, r.store.quote(r.entry("m-theirs")))
        r.store.setDraft("또", peer)
        r.store.sendDraft(peer, isComposing = false)
        advanceUntilIdle()
        assertEquals("m-theirs", r.store.replyDraft(peer)?.messageID, "거절된 글만 돌아오고 띠를 잃었다")
    }
}
