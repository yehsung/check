// 계약: .claude/chat-asks-1206/server/REACTIONS-HIDE-contract.md §0 · §3-1 ~ §3-3 · 대표 결정 #d_3wiDGkXmO7pY("1대1 메세지에도 ㄱ")
// 〔판 13 · 반응〕 1:1 메시지 반응 스토어: 꺼진 조립 · 꺼진 스위치는 요청 0 · 이력이 올 때마다 받아 둔 최근 100개 읽기(화면 차례) · 지난 쪽은 그 쪽 id ·
// 바로 칠하고 답으로 바꿈 · 실패 되돌림 + 한 줄 · 404/not_enabled 문 닫힘 · 보낼 수 없는 사이는 못 닮 · 실시간 신호 합치기 · 닫으면 비움.
// 기준선은 늘 다르게(memory comparison-baseline-must-differ): 켬/끔 · 보낼 수 있음/없음 · ok/거절.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.ChatReactionKind
import com.yehsung.aingcheck.core.rules.text.ChatReactionText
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
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MessageReactionStoreTest {
    private val peer = "peer-a"
    private val other = "peer-b"

    private val bootOn = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"chat_reactions\":true")

    private class Rig(val h: StoreHarness, val server: ReachServer, val store: MessagesStore, val replies: Replies) {
        val reactions get() = store.reactions
        fun all(rpc: String): List<RecordedRequest> = h.storeRequests.filter { it.rpcName == rpc }
        fun body(r: RecordedRequest): JsonObject = SwiftJson.parse(r.bodyText).jsonObject
        fun askedIDs(r: RecordedRequest): List<String> = body(r)["p_ids"]!!.jsonArray.map { it.jsonPrimitive.content }
        fun open(peerID: String, token: String = "t-$peerID") = store.conversationDidAppear(peerID, token)
        fun close(peerID: String, token: String = "t-$peerID") = store.conversationDidDisappear(token)
        fun keys(id: String) = reactions.chips(id).map { Triple(it.kind.key, it.count, it.mine) }
    }

    private class Replies {
        /** message_reactions 답(받은 몸 → 답). 기본은 heart 2(내 것) 를 m1 에. */
        var read: (RecordedRequest) -> Reply = { Reply.Json("""{"status":"ok","items":[{"message_id":"m1","reactions":[{"key":"heart","count":2,"mine":true}]}]}""") }
        val react = ArrayDeque<Reply>()
        var page: String = "[]"
        fun route(r: RecordedRequest): Reply? = when (r.rpcName) {
            "message_reactions" -> read(r)
            "message_react" -> react.removeFirstOrNull() ?: Reply.Json("""{"status":"ok","changed":true,"reactions":[]}""")
            "message_page" -> Reply.Json(page)
            else -> null
        }
    }

    private suspend fun TestScope.rig(
        gate: Boolean = true,
        bootstrap: String? = bootOn,
        rows: Int = 3,
        canSend: Boolean = true,
    ): Rig {
        val server = ReachServer().apply {
            this.bootstrap = bootstrap
            for (i in 1..rows) this.rows += ReachServer.Row("m$i", peer, at = i.toLong(), mine = i % 2 == 0, canSend = canSend)
            this.rows += ReachServer.Row("x1", other, at = 0, mine = false, canSend = true)
        }
        val replies = Replies()
        val h = StoreHarness(this) { r -> replies.route(r) ?: server.route(r) }
        h.serverMode = com.yehsung.aingcheck.testkit.mock.TestServerMode.group
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" }, chatReactionsGate = gate)
        store.appDidBecomeActive()
        advanceUntilIdle()
        return Rig(h, server, store, replies)
    }

    // ---------------------------------------------------------------- 문

    // 없으면: Windows 동결 조립(같은 스토어 · 같은 대화 화면)이 반응을 묻고 칩을 그린다 · 운영 스위치가 꺼진 날에도 폰이 message_reactions 를 부른다.
    @Test
    fun frozenAssemblyOrSwitchOffAsksNothingAndCannotReact(): Unit = runTest {
        for ((gate, boot) in listOf(false to bootOn, true to ServerModeFixtures.appBootstrapGroup)) {
            val r = rig(gate = gate, bootstrap = boot)
            r.open(peer)
            advanceUntilIdle()
            assertEquals(0, r.all("message_reactions").size, "gate=$gate · 스위치 ${boot === bootOn}")
            assertFalse(r.reactions.canReact(peer, "m1", canSend = true))
            assertEquals(null, r.reactions.react(peer, "m1", "heart", canSend = true))
            advanceUntilIdle()
            assertEquals(0, r.all("message_react").size)
            assertEquals(emptyList(), r.keys("m1"))
            r.h.assertClean()
        }
        // 기준선: 켠 조립 · 켠 스위치 — 열면 묻고 칩이 선다.
        val on = rig()
        on.open(peer)
        advanceUntilIdle()
        assertEquals(1, on.all("message_reactions").size)
        assertEquals(listOf(Triple("heart", 2L, true)), on.keys("m1"))
        assertTrue(on.reactions.canReact(peer, "m1", on.store.canReactWith(peer)))
        on.h.assertClean()
    }

    // ---------------------------------------------------------------- 읽기

    // 없으면: 칩이 대화를 열 때 한 번만 맞고 24시간 다시 읽기 · 새 말 · 다시 이음 뒤에 낡는다(계약 §3-2 검증 메모의 아이폰 구멍) · 100개를 넘겨 invalid 를 받는다.
    @Test
    fun everyHistoryLoadReReadsTheLatestHundredHeldIDsOfTheOpenConversation(): Unit = runTest {
        val r = rig(rows = 105)
        r.replies.read = { req ->
            // 돌려주지 않은 말은 반응 없음 — m105 는 웃음 1(남의 것).
            assertEquals(peer, r.body(req)["p_peer"]!!.jsonPrimitive.content)
            Reply.Json("""{"status":"ok","items":[{"message_id":"M105","reactions":[{"key":"laugh","count":1,"mine":false},{"key":"rocket","count":3,"mine":false}]}]}""")
        }
        r.open(peer)
        advanceUntilIdle()
        val first = r.all("message_reactions")
        assertEquals(1, first.size)
        assertEquals((6..105).map { "m$it" }, r.askedIDs(first.single()), "화면 차례 최근 100개(다른 상대 x1 없음)")
        assertEquals(listOf(Triple("laugh", 1L, false)), r.keys("m105"), "대문자 id 도 알아보고 모르는 키는 그리지 않는다")
        assertEquals(emptyList(), r.keys("m104"))

        // 24시간 다시 읽기(앞으로 옴) — 이력이 오면 다시 읽어 칩이 따라온다(지워진 반응은 지운다).
        r.replies.read = { Reply.Json("""{"status":"ok","items":[]}""") }
        r.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(2, r.all("message_reactions").size)
        assertEquals(emptyList(), r.keys("m105"), "돌려주지 않은 말의 칩을 지운다")

        // 닫혀 있으면 이력이 와도 묻지 않는다.
        r.close(peer)
        r.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(2, r.all("message_reactions").size)
        r.h.assertClean()
    }

    // 없으면: 위로 올려 받은 지난 쪽의 말에 칩이 없다(그 쪽은 최근 100개 밖).
    @Test
    fun olderPageReadsThatPagesIDs(): Unit = runTest {
        val r = rig(rows = 1)
        val base = r.server.base
        fun pageRow(id: String, at: Long) = """{"id":"$id","from_user":"$peer","to_user":"${StoreHarness.ME}","body":"옛 말 $id","is_megaphone":false,"is_mine":false,""" +
            """"created_epoch_ms":${at * 1000},"created_epoch_us":${at * 1_000_000},"read_by_peer":true,"unread_for_me":false}"""
        r.replies.page = "[" + pageRow("old-2", base - 90_000) + "," + pageRow("old-1", base - 100_000) + "]"
        r.replies.read = { req ->
            if ("old-1" in r.askedIDs(req)) Reply.Json("""{"status":"ok","items":[{"message_id":"old-1","reactions":[{"key":"check","count":1,"mine":true}]}]}""")
            else Reply.Json("""{"status":"ok","items":[]}""")
        }
        r.open(peer)
        advanceUntilIdle()
        assertEquals(1, r.all("message_page").size, "한 쪽 남짓이라 열 때 지난 쪽을 받는다")
        val asked = r.all("message_reactions").map { r.askedIDs(it).toSet() }
        assertTrue(setOf("old-2", "old-1") in asked, "지난 쪽 id 를 따로 묻지 않았다: $asked")
        assertEquals(listOf(Triple("check", 1L, true)), r.keys("old-1"))
        r.h.assertClean()
    }

    // ---------------------------------------------------------------- 누르기

    // 없으면: 누른 뒤 답이 올 때까지 칩이 그대로다 · 내 반응을 다시 눌러도 p_on:true 를 보낸다 · 날아가는 동안 거듭 보낸다.
    @Test
    fun tapPaintsAtOnceTakesTheAnswerAndTogglesMineOff(): Unit = runTest {
        val r = rig()
        r.open(peer)
        advanceUntilIdle()
        assertEquals(listOf(Triple("heart", 2L, true)), r.keys("m1"))

        val gate = CompletableDeferred<Unit>()
        r.replies.react += Reply.Gate(gate, Reply.Json("""{"status":"ok","changed":true,"reactions":[{"key":"heart","count":1,"mine":false},{"key":"laugh","count":4,"mine":true}]}"""))
        r.store.reactions.react(peer, "M1", ChatReactionKind.Laugh.key, r.store.canReactWith(peer))
        runCurrent()
        assertEquals(listOf(Triple("heart", 1L, false), Triple("laugh", 1L, true)), r.keys("m1"), "바로 칠한다(내 하트 하나 빼고 웃음 하나)")
        assertFalse(r.reactions.canReact(peer, "m1", true), "답을 기다리는 동안 그 말은 잠긴다")
        r.store.reactions.react(peer, "m1", "heart", true)
        runCurrent()
        assertEquals(1, r.all("message_react").size)
        gate.complete(Unit)
        advanceUntilIdle()
        val sent = r.body(r.all("message_react").single())
        assertEquals("m1", sent["p_message_id"]!!.jsonPrimitive.content, "uuid 는 소문자로 보낸다")
        assertEquals("laugh", sent["p_key"]!!.jsonPrimitive.content)
        assertEquals("true", sent["p_on"]!!.jsonPrimitive.content)
        assertEquals(listOf(Triple("heart", 1L, false), Triple("laugh", 4L, true)), r.keys("m1"), "서버 답이 이긴다")

        // 내 반응을 다시 누르면 뗀다.
        r.replies.react += Reply.Json("""{"status":"ok","changed":true,"reactions":[{"key":"heart","count":1,"mine":false},{"key":"laugh","count":3,"mine":false}]}""")
        r.store.reactions.react(peer, "m1", "laugh", true)
        advanceUntilIdle()
        assertEquals("false", r.body(r.all("message_react").last())["p_on"]!!.jsonPrimitive.content)
        assertNull(r.reactions.mineKey("m1"))
        assertNull(r.reactions.notice)
        r.h.assertClean()
    }

    // 없으면: 거절된 반응이 칩에 남는다 · 왜 안 됐는지 말하지 않는다 · 함수 없는 서버에서 계속 누르게 둔다.
    @Test
    fun failuresRevertSayWhyAndMissingFunctionClosesTheDoor(): Unit = runTest {
        val r = rig()
        r.open(peer)
        advanceUntilIdle()
        val before = r.keys("m1")
        for ((reply, text) in listOf(
            Reply.Json("""{"status":"flood","retry_after_seconds":5}""") to ChatReactionText.flood,
            Reply.Json("""{"status":"not_found"}""") to ChatReactionText.notFound,
            Reply.serverDown to ChatReactionText.failedOn,
        )) {
            r.replies.react += reply
            r.store.reactions.react(peer, "m1", "wow", true)
            advanceUntilIdle()
            assertEquals(before, r.keys("m1"), "되돌린다: $text")
            assertEquals(text, r.reactions.notice?.text)
            assertEquals(peer, r.reactions.notice?.peerID)
        }
        // 떼기 실패는 '지우지 못했어요'.
        r.replies.react += Reply.Json("""{"status":"invalid_key"}""")
        r.store.reactions.react(peer, "m1", "heart", true)
        advanceUntilIdle()
        assertEquals(ChatReactionText.failedOff, r.reactions.notice?.text)
        assertEquals(before, r.keys("m1"))

        // 함수 없음(404) → 문을 닫는다: 칩 누르기 · [반응 달기] 숨김, 더 묻지 않는다.
        r.replies.react += Reply.missingFunction
        r.store.reactions.react(peer, "m1", "wow", true)
        advanceUntilIdle()
        assertTrue(r.reactions.doorClosed)
        assertEquals(ChatReactionText.closed, r.reactions.notice?.text)
        assertFalse(r.reactions.canReact(peer, "m1", true))
        val reads = r.all("message_reactions").size
        r.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(reads, r.all("message_reactions").size, "닫힌 문은 읽지도 않는다")
        r.h.assertClean()
    }

    // 없으면: 읽기만(같은 그룹 아님 · 탈퇴 · 차단) 대화에도 [반응 달기]가 서서 누르면 not_found 를 받는다.
    @Test
    fun cannotReactWhereYouCannotSend(): Unit = runTest {
        val r = rig(canSend = false)
        r.open(peer)
        advanceUntilIdle()
        assertFalse(r.store.canReactWith(peer))
        assertEquals(listOf(Triple("heart", 2L, true)), r.keys("m1"), "받은 반응은 그린다")
        assertEquals(null, r.reactions.react(peer, "m1", "wow", r.store.canReactWith(peer)))
        advanceUntilIdle()
        assertEquals(0, r.all("message_react").size)
        // 기준선: 같은 대화 · 보낼 수 있는 사이 — 달 수 있다.
        val ok = rig(canSend = true)
        ok.open(peer)
        advanceUntilIdle()
        assertTrue(ok.store.canReactWith(peer))
        assertTrue(ok.reactions.canReact(peer, "m1", ok.store.canReactWith(peer)))
        r.h.assertClean()
    }

    // ---------------------------------------------------------------- 실시간 · 닫기

    // 없으면: 상대가 단 반응이 다시 열 때까지 안 보인다 · 신호가 몰리면 요청이 몰린다 · 닫힌 대화에도 묻는다 · 다른 상대의 칩이 남는다.
    @Test
    fun signalsReReadOnceAtATimeAndClosingClears(): Unit = runTest {
        val r = rig()
        r.open(peer)
        advanceUntilIdle()
        val gate = CompletableDeferred<Unit>()
        r.replies.read = { Reply.Gate(gate, Reply.Json("""{"status":"ok","items":[{"message_id":"m2","reactions":[{"key":"sad","count":1,"mine":false}]}]}""")) }
        r.reactions.signalArrived()
        r.reactions.signalArrived()
        r.reactions.signalArrived()
        runCurrent()
        assertEquals(2, r.all("message_reactions").size, "날아가는 동안 더 묻지 않는다")
        r.replies.read = { Reply.Json("""{"status":"ok","items":[{"message_id":"m2","reactions":[{"key":"sad","count":2,"mine":false}]}]}""") }
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(3, r.all("message_reactions").size, "끝난 뒤 한 번 더(사이에 온 신호)")
        assertEquals(listOf(Triple("sad", 2L, false)), r.keys("m2"))

        // 닫으면 비우고 신호에 묻지 않는다.
        r.close(peer)
        assertEquals(emptyList(), r.keys("m2"))
        r.reactions.signalArrived()
        advanceUntilIdle()
        assertEquals(3, r.all("message_reactions").size)

        // 로그아웃 · 계정 바꾸기는 문 닫힘까지 걷는다.
        r.store.reset()
        assertFalse(r.reactions.doorClosed)
        assertNull(r.reactions.notice)
        r.h.assertClean()
    }
}
