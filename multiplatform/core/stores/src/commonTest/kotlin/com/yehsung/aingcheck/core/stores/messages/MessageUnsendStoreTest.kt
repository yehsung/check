// 계약: .claude/feature-survey-1218/deferred/server/A06-chat-unsend-contract.md §2 · §3 · §4
// 〔판 16 다음 · 미룬 A06〕 1:1 내 글 10분 안 지우기 스토어: 문(스위치) · 내 글만 · 10분 안만 · 지운 뒤 그 자리 '지운 글이에요' · too_late 는
// 입력줄 위 한 줄 · not_enabled 면 문 닫힘 · 실시간 'message_update' 면 열린 대화를 다시 읽는다.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.ChatUnsendText
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.messages.withPhoto
import com.yehsung.aingcheck.core.wire.models.MessagePhotoAttachment
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MessageUnsendStoreTest {
    private val peer = "peer-a"
    private val bootOn = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"chat_unsend\":true")

    private class Rig(val h: StoreHarness, val store: MessagesStore) {
        /** 참이면 이력 다시 읽기를 [gate] 가 열릴 때까지 붙잡는다(지운 직후 모습을 보려고). */
        var holdHistory = false
        val gate = CompletableDeferred<Unit>()
        fun all(rpc: String): List<RecordedRequest> = h.storeRequests.filter { it.rpcName == rpc }
        fun entry(id: String): MessageEntry = store.history.single { it.id == id }
    }

    /** 시험 시계 = ReachServer.base + 600 — at 300 은 5분 전 · at -300 은 15분 전. */
    private suspend fun TestScope.rig(bootstrap: String = bootOn, unsend: (RecordedRequest) -> Reply? = { null }): Rig {
        val server = ReachServer().apply {
            this.bootstrap = bootstrap
            rows += ReachServer.Row("m-new", peer, at = 300, mine = true, canSend = true)
            rows += ReachServer.Row("m-old", peer, at = -300, mine = true, canSend = true)
            rows += ReachServer.Row("m-theirs", peer, at = 400, mine = false, canSend = true)
        }
        var rig: Rig? = null
        val h = StoreHarness(this) { r ->
            when {
                r.rpcName == "message_unsend" -> unsend(r)
                r.rpcName == "message_history_with_pokes" && rig?.holdHistory == true -> server.route(r)?.let { Reply.Gate(rig!!.gate, it) }
                else -> server.route(r)
            }
        }
        h.serverMode = com.yehsung.aingcheck.testkit.mock.TestServerMode.group
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.appDidBecomeActive()
        store.conversationDidAppear(peer, "t-$peer")
        advanceUntilIdle()
        return Rig(h, store).also { rig = it }
    }

    // 없으면: 받은 글 · 10분 지난 글 · 스위치 꺼진 날에도 [지우기]가 서서 누르면 not_found · too_late · not_enabled 만 받는다.
    @Test
    fun onlyMyRecentMessagesWithTheSwitchOnOfferDelete(): Unit = runTest {
        val on = rig()
        assertTrue(on.store.canUnsend(on.entry("m-new")), "내 글 · 5분 전")
        assertFalse(on.store.canUnsend(on.entry("m-old")), "내 글 · 15분 전")
        assertFalse(on.store.canUnsend(on.entry("m-theirs")), "받은 글")
        on.h.assertClean()
        val off = rig(bootstrap = ServerModeFixtures.appBootstrapGroup)
        assertFalse(off.store.canUnsend(off.entry("m-new")), "스위치 꺼짐")
        assertNull(off.store.unsend(peer, "m-new"))
        advanceUntilIdle()
        assertEquals(0, off.all("message_unsend").size)
        off.h.assertClean()
    }

    // 없으면: 지운 뒤에도 말풍선이 원문 그대로 남거나(다음 다시 읽기까지) · 자리표에 또 [지우기]가 선다.
    @Test
    fun deletingTurnsTheBubbleIntoThePlaceholder(): Unit = runTest {
        val r = rig(unsend = { Reply.Json("""{"status":"ok","message_id":"m-new","changed":true,"body":"지운 글이에요"}""") })
        r.holdHistory = true
        r.store.unsend(peer, "m-new")
        advanceUntilIdle()
        val sent = r.all("message_unsend").single()
        assertEquals("m-new", SwiftJson.parse(sent.bodyText).jsonObject["p_message_id"]!!.jsonPrimitive.content)
        // 서버의 다시 읽기(목록 미리보기용)가 오기 전에 이미 자리표다.
        assertEquals(ChatUnsendText.placeholder, r.entry("m-new").body)
        assertFalse(r.store.canUnsend(r.entry("m-new")), "자리표엔 다시 [지우기]가 없다")
        assertEquals("말 m-old", r.entry("m-old").body, "다른 글은 그대로")
        assertTrue(r.store.unsendingIDs.isEmpty())
        r.gate.complete(Unit)
        advanceUntilIdle()
        r.h.assertClean()
    }

    // 없으면: 내가 지운 사진이 내 화면에 그대로 남고, 지운 글인데 [지우기]도 다시 선다.
    @Test
    fun deletingAPhotoTakesThePictureAwayToo(): Unit = runTest {
        val r = rig(unsend = { Reply.Json("""{"status":"ok","message_id":"m-new","changed":true,"body":"지운 글이에요"}""") })
        r.holdHistory = true
        r.store.absorbPhotoMeta(listOf(r.entry("m-new").wire.withPhoto(MessagePhotoAttachment("a/b.jpg", 800, 600), "바다")), peer)
        fun shown() = r.store.conversationMessages(peer).single { it.id == "m-new" }
        assertEquals(800L, shown().wire.photo?.width, "준비: 사진이 보이지 않는다")
        assertTrue(r.store.canUnsend(shown()))
        r.store.unsend(peer, "m-new")
        advanceUntilIdle()
        assertNull(shown().wire.photo, "지운 사진이 남았다")
        assertEquals(ChatUnsendText.placeholder, shown().body)
        assertFalse(r.store.canUnsend(shown()), "자리표엔 다시 [지우기]가 없다")
        assertNull(r.store.photoMeta[peer]?.get("m-new"), "지운 사진을 표에 들고 있다")
        r.gate.complete(Unit)
        advanceUntilIdle()
        r.h.assertClean()
    }

    // 없으면: 10분 경계를 넘긴 글이 말없이 그대로 있거나 · 스위치가 꺼진 뒤에도 [지우기]가 남는다.
    @Test
    fun tooLateSaysSoAndNotEnabledClosesTheDoor(): Unit = runTest {
        var status = "too_late"
        val r = rig(unsend = { Reply.Json(if (status == "too_late") """{"status":"too_late","minutes":10}""" else """{"status":"$status"}""") })
        r.store.unsend(peer, "m-new")
        advanceUntilIdle()
        assertEquals(ChatUnsendText.tooLate, r.store.sendNotices[peer])
        assertEquals("말 m-new", r.entry("m-new").body)
        status = "not_enabled"
        r.store.unsend(peer, "m-new")
        advanceUntilIdle()
        assertTrue(r.store.unsendDoorClosed)
        assertFalse(r.store.canUnsend(r.entry("m-new")))
        r.h.assertClean()
    }

    // 없으면: 상대가 글을 지워도 열어 둔 대화에 원문이 남는다(다음 새 글이 올 때까지).
    @Test
    fun theUpdateSignalReReadsTheOpenConversation(): Unit = runTest {
        val r = rig()
        val before = r.all("message_history_with_pokes").size
        r.store.realtimeMessageUpdate()
        advanceUntilIdle()
        assertTrue(r.all("message_history_with_pokes").size > before, "열린 대화를 다시 읽는다")
        r.h.assertClean()
    }
}
