// 〔다음 판 12-05〕 대화 목록 30일 — 대표 "모바일 앱에서 24시간 지난 대화방은 표시를 안해버리는데 이것도 해결해줘".
// 원인: 목록이 24시간 머리(message_history_with_pokes — 서버가 p_hours 를 1~24 로 자른다)만으로 줄을 세웠다. 고침: message_threads(30일)로 머리에 없는 상대 줄을 더한다.
// 비교 기준선은 언제나 다른 입력이다(memory comparison-baseline-must-differ): 같은 상대가 머리에 있음/없음 · 함수 있음/없음 · 스로틀 안/당겨서 새로고침.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class NextMessageThreads30dTest {
    private val peerA = "11111111-aaaa-4aaa-8aaa-00000000000a"
    private val peerB = "11111111-aaaa-4aaa-8aaa-00000000000b"
    private val peerC = "11111111-aaaa-4aaa-8aaa-00000000000c"
    private val day = 86_400L

    private fun threadRow(
        peer: String?, name: String, body: String?, epochSeconds: Long, id: String = "last-$peer",
        mine: Boolean = false, photo: Boolean = false,
    ): String {
        fun q(v: String?) = v?.let { "\"$it\"" } ?: "null"
        // unread 3 — 목록이 이 수를 옮기면(점 · 개수 · 배지) 시험이 잡는다.
        return """{"peer_user_id":${q(peer)},"peer_display_name":"$name","peer_avatar_url":null,"last_message_id":"$id","last_body":${q(body)},""" +
            """"last_has_photo":$photo,"last_is_mine":$mine,"last_epoch_ms":${epochSeconds * 1000},"unread":3,"can_send":true,"from_deleted":false,"peer_deleted":false}"""
    }

    private fun pageRow(id: String, peer: String, epochSeconds: Long): String =
        """{"id":"$id","from_user":"$peer","to_user":"${StoreHarness.ME}","body":"옛 말 $id","is_megaphone":false,"is_mine":false,""" +
            """"created_epoch_ms":${epochSeconds * 1000},"created_epoch_us":${epochSeconds * 1_000_000},"read_by_peer":null,"unread_for_me":true}"""

    @Test
    fun conversationsOlderThanADayStayListedAsReadRows() = runTest {
        val server = MessagesServer()
        server.received("h-1", peerA, at = 10, name = "오늘 사람")
        val base = server.base
        server.threads = Reply.Json(
            "[" + listOf(
                threadRow(peerA, "오늘 사람", "안녕", base + 10, id = "h-1"),
                threadRow(peerB, "사흘 전 사람", "사흘 전 말", base - 3 * day),
                threadRow(peerC, "사진 사람", null, base - 5 * day, photo = true),
                threadRow(null, "상대 없음", "버린다", base - 6 * day),
                threadRow(peerB, "사흘 전 사람", "더 옛 말", base - 9 * day, id = "older-b"),
            ).joinToString(",") + "]",
        )
        val h = StoreHarness(this) { server.route(it) }
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.listDidAppear()
        advanceUntilIdle()

        val body = h.storeRequests.first { it.rpcName == "message_threads" }.bodyText
        assertTrue(body.contains("\"p_limit\":200"), body)
        val rows = store.threadItems(h.now())
        assertEquals(listOf(peerA, peerB, peerC), rows.map { it.peerUserID }, "하루 지난 대화가 목록에서 빠졌다(또는 같은 사람이 두 줄 · 상대 없는 줄이 섰다)")
        val b = rows.first { it.peerUserID == peerB }
        assertEquals("사흘 전 사람", b.peerName)
        assertEquals("사흘 전 말", b.previewText, "같은 상대의 둘째 줄(더 옛 말)이 이겼다")
        assertFalse(b.isUnread, "30일 줄의 서버 안 읽음 수를 옮겼다(점은 24시간 머리가 정한다)")
        assertNull(b.countBadge)
        assertTrue(b.timeText.isNotEmpty())
        assertEquals("📷 사진", rows.first { it.peerUserID == peerC }.previewText, "사진만 보낸 마지막 말이 빈 미리보기로 섰다")
        assertFalse(peerB in store.unreadCountsByPeer || peerC in store.unreadCountsByPeer, "30일 줄이 탭 배지에 셌다")
        assertFalse(peerB in store.sortUnreadPeerIDs)
        assertEquals("사흘 전 사람", store.peerName(peerB), "명부에 없는 30일 상대의 이름을 모른다")
        assertEquals(MessageNoticeText.storeExpiry, store.listExpiryNotice, "30일 목록을 받았는데 목록 아래가 '24시간' 문장이다")
        h.assertClean()
    }

    @Test
    fun headRowWinsOverTheThirtyDayRowForTheSamePeer() = runTest {
        val server = MessagesServer()
        server.received("h-1", peerA, at = 10, body = "머리 말")
        val base = server.base
        server.threads = Reply.Json("[" + threadRow(peerA, "상대", "낡은 말", base - 2 * day, id = "stale") + "]")
        val h = StoreHarness(this) { server.route(it) }
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.listDidAppear()
        advanceUntilIdle()
        val rows = store.threadItems(h.now())
        assertEquals(listOf(peerA), rows.map { it.peerUserID })
        assertEquals("머리 말", rows.single().previewText, "24시간 머리보다 30일 줄이 이겼다")
        assertTrue(rows.single().isUnread, "머리의 안 읽음이 사라졌다")
    }

    @Test
    fun pokeOnlyPeerInTheThirtyDayListStandsOnce() = runTest {
        val server = MessagesServer()
        server.poke("p-1", peerB, at = 20)
        val base = server.base
        server.threads = Reply.Json("[" + threadRow(peerB, "상대", "옛 말", base - 2 * day) + "]")
        val h = StoreHarness(this) { server.route(it) }
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.listDidAppear()
        advanceUntilIdle()
        val rows = store.threadItems(h.now())
        assertEquals(listOf(peerB), rows.map { it.peerUserID }, "찌르기 줄과 30일 줄이 같은 사람을 두 줄로 세웠다")
        assertTrue(rows.single().previewIsPoke, "더 최근인 찌르기 대신 30일 줄의 옛 말이 섰다")
    }

    @Test
    fun openingAThirtyDayConversationLoadsItsFirstOlderPageOnce() = runTest {
        val server = MessagesServer()
        server.received("h-1", peerA, at = 10)
        val base = server.base
        server.threads = Reply.Json("[" + threadRow(peerB, "사흘 전 사람", "사흘 전 말", base - 3 * day) + "]")
        val h = StoreHarness(this) { r ->
            if (r.rpcName == "message_page") Reply.Json("[" + pageRow("old-2", peerB, base - 3 * day) + "," + pageRow("old-1", peerB, base - 4 * day) + "]")
            else server.route(r)
        }
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.listDidAppear()
        advanceUntilIdle()

        store.conversationDidAppear(peerB, "t1")
        advanceUntilIdle()
        assertEquals(1, h.count("message_page"), "30일 줄에서 연 대화가 빈 채로 섰다(지난 쪽을 안 받았다)")
        val body = h.storeRequests.last { it.rpcName == "message_page" }.bodyText
        assertTrue(body.contains("\"p_peer\":\"$peerB\"") && body.contains("\"p_before_us\":null"), body)
        assertEquals(listOf("old-1", "old-2"), store.conversationMessages(peerB).map { it.id })
        assertEquals("사흘 전 사람", store.conversationHeader(peerB).title, "대화 머리가 상대 이름을 모른다")
        assertFalse(peerB in store.unreadCountsByPeer, "지난 쪽의 받은 말이 안 읽음으로 셌다")
        h.assertClean()
    }

    // 총괄 12-05: 서버 `message_threads` 는 받은 확성기를 마지막 글로 센다 — 그 줄이 대화 줄로 서면 안 된다(아이폰과 같은 거름).
    //   기준선: 같은 상대 · 같은 시각인데 마지막 글이 보통 말이면 선다 · 내가 보낸 말이 📢 로 시작해도 선다(확성기는 받은 줄만 거른다).
    @Test
    fun receivedMegaphoneAsTheLastLineDoesNotStandAsAConversation() = runTest {
        val server = MessagesServer()
        server.received("h-1", peerA, at = 10)
        val base = server.base
        server.threads = Reply.Json(
            "[" + listOf(
                threadRow(peerB, "확성기 보낸 사람", "📢 오늘 7시 센터 모임!", base - 2 * day, id = "mega-1"),
                threadRow(peerC, "보통 사람", "내일 봬요", base - 2 * day),
                threadRow("11111111-aaaa-4aaa-8aaa-00000000000d", "내가 먼저 쓴 사람", "📢 이건 내가 쓴 보통 말", base - 3 * day, mine = true),
            ).joinToString(",") + "]",
        )
        val h = StoreHarness(this) { server.route(it) }
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.listDidAppear()
        advanceUntilIdle()
        val peers = store.threadItems(h.now()).map { it.peerUserID }
        assertFalse(peerB in peers, "받은 확성기가 대화 줄로 섰다")
        assertTrue(peerC in peers, "기준선: 보통 말은 선다")
        assertTrue("11111111-aaaa-4aaa-8aaa-00000000000d" in peers, "내가 보낸 말까지 확성기로 걸렀다")
    }

    @Test
    fun missingFunctionKeepsTheTwentyFourHourListAndStopsAsking() = runTest {
        val server = MessagesServer()
        server.received("h-1", peerA, at = 10)
        server.missing += "message_threads"
        val h = StoreHarness(this) { server.route(it) }
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.listDidAppear()
        advanceUntilIdle()
        assertEquals(listOf(peerA), store.threadItems(h.now()).map { it.peerUserID })
        assertEquals(false, store.archivedThreadsAvailable)
        assertEquals(MessageNoticeText.expiry, store.listExpiryNotice, "함수 없는 서버인데 30일 문장을 보였다")
        assertFalse(store.historyFailed, "함수 없음을 실패로 그렸다")
        store.refreshNow()
        advanceUntilIdle()
        assertEquals(1, h.count("message_threads"), "없는 함수를 또 불렀다")
    }

    @Test
    fun throttledBetweenRefreshesButPullToRefreshAsksAgain() = runTest {
        val server = MessagesServer()
        server.received("h-1", peerA, at = 10)
        val base = server.base
        server.threads = Reply.Json("[" + threadRow(peerB, "상대", "옛 말", base - 2 * day) + "]")
        val h = StoreHarness(this) { server.route(it) }
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" })
        store.listDidAppear()
        advanceUntilIdle()
        assertEquals(1, h.count("message_threads"))
        // 대화를 열면 이력은 다시 받지만 30일 목록은 60초 안이라 묻지 않는다.
        store.conversationDidAppear(peerA, "t1")
        advanceUntilIdle()
        assertTrue(h.count("message_history_with_pokes") >= 2, "기준선: 대화 열기는 이력을 다시 받는다")
        assertEquals(1, h.count("message_threads"), "스로틀 안에서 30일 목록을 또 물었다")
        store.conversationDidDisappear("t1")

        // 실패는 지난 줄을 그대로 둔다(줄이 깜빡이지 않게).
        server.threads = Reply.Json("""{"message":"boom"}""", 500)
        store.refreshNow()
        advanceUntilIdle()
        assertEquals(2, h.count("message_threads"), "당겨서 새로고침이 30일 목록을 다시 묻지 않았다")
        assertTrue(store.threadItems(h.now()).any { it.peerUserID == peerB }, "한 번 실패했다고 30일 줄을 지웠다")
        assertEquals(true, store.archivedThreadsAvailable)
    }
}
