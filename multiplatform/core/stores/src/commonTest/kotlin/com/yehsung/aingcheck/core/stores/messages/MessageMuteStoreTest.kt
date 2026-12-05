// 〔판 13 · A05〕 1:1 대화마다 알림 끄기(계약 A05-message-mute-contract.md · 결재 #d_2V3yhtqpN0GN).
//  ① 종은 `message_mutes_mine` 이 ok 로 답한 뒤에만 선다 — 404(PGRST202 · 운영 적용 전) · 읽기 실패 · 아직 못 읽음은 숨김.
//  ② 누르면 곧바로 바뀌고 `{"p_peer_id","p_muted"}` 를 보낸다 — ok 면 응답 값 · 한 줄, 거절 · 연결 실패면 되돌리고 한 줄, 취소면 되돌리고 조용히,
//     누름 도중 함수가 없어지면 되돌리고 종을 숨긴다.  ③ 한 상대에 왕복 하나.  ④ 읽는 도중 누른 상대는 늦은 목록이 덮지 않는다.
//  ⑤ 로그아웃에 비우고 늦은 답은 버린다.  ⑥ 게이트가 꺼진 조립(Windows)은 요청 0 · 종 없음.
// 기준선은 늘 다르게(memory comparison-baseline-must-differ): 켬/끔 · 있음/없음 · ok/거절 · 껐음/켰음.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MessageMuteStoreTest {
    private val peer = "peer-a"
    private val other = "peer-b"

    private class Replies {
        var mine: Reply = Reply.Json("""{"status":"ok","peer_ids":[]}""")
        val set = ArrayDeque<Reply>()
        fun route(r: RecordedRequest): Reply? = when (r.rpcName) {
            "message_mutes_mine" -> mine
            "message_mute_set" -> set.removeFirstOrNull() ?: Reply.Json("""{"status":"ok"}""")
            else -> null
        }
    }

    private class Rig(val h: StoreHarness, val store: MessagesStore, val replies: Replies) {
        val mutes get() = store.mutes
        fun reads(): Int = h.count("message_mutes_mine")
        fun sets(): List<RecordedRequest> = h.storeRequests.filter { it.rpcName == "message_mute_set" }
        fun open(peerID: String, token: String = "t-$peerID") = store.conversationDidAppear(peerID, token)
        fun close(peerID: String, token: String = "t-$peerID") = store.conversationDidDisappear(token)
    }

    private suspend fun TestScope.rig(gate: Boolean = true): Rig {
        val server = MessagesServer().apply {
            received("a1", peer, 0, unread = false)
            received("b1", other, 1, unread = false)
        }
        val replies = Replies()
        val h = StoreHarness(this) { r -> replies.route(r) ?: server.route(r) }
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" }, perPeerMuteGate = gate)
        store.appDidBecomeActive()
        advanceUntilIdle()
        return Rig(h, store, replies)
    }

    @Test
    fun bellStandsOnlyAfterTheServerSaysItHasTheFunction(): Unit = runTest {
        val r = rig()
        // 아직 못 읽음 — 숨김(누르면 사라지는 단추를 세우지 않는다).
        assertFalse(r.mutes.showsBell(peer))
        // 운영 적용 전: 404 · PGRST202 → 숨김.
        r.replies.mine = Reply.missingFunction
        r.open(peer)
        advanceUntilIdle()
        assertEquals(1, r.reads(), "대화를 열 때 한 번 묻는다")
        assertEquals(false, r.mutes.available)
        assertFalse(r.mutes.showsBell(peer))
        // 숨김일 때 누름은 보내지 않는다(짝 게이트).
        r.mutes.setMuted(peer, true)
        advanceUntilIdle()
        assertEquals(0, r.sets().size)
        r.close(peer)

        // 읽기 실패(503)는 모름 그대로 — 여전히 숨김.
        r.replies.mine = Reply.serverDown
        r.open(peer)
        advanceUntilIdle()
        assertFalse(r.mutes.showsBell(peer))
        r.close(peer)

        // 적용 뒤: ok → 선다. 끈 상대는 대문자로 와도 알아본다.
        r.replies.mine = Reply.Json("""{"status":"ok","peer_ids":["PEER-A", 7, null]}""")
        r.open(peer)
        advanceUntilIdle()
        assertEquals(true, r.mutes.available)
        assertTrue(r.mutes.showsBell(peer))
        assertTrue(r.mutes.isMuted(peer))
        assertFalse(r.mutes.isMuted(other))
        // 나 자신 · 빈 id 에는 서지 않는다.
        assertFalse(r.mutes.showsBell(StoreHarness.ME))
        assertFalse(r.mutes.showsBell(""))
        r.h.assertClean()
    }

    @Test
    fun pressFlipsAtOnceSendsTheContractBodyAndAdoptsTheServerValue(): Unit = runTest {
        val r = rig()
        r.open(peer)
        advanceUntilIdle()
        assertTrue(r.mutes.showsBell(peer))
        assertFalse(r.mutes.isMuted(peer))

        val gate = CompletableDeferred<Unit>()
        r.replies.set += Reply.Gate(gate, Reply.Json("""{"status":"ok","peer_id":"$peer","muted":true}"""))
        r.mutes.setMuted(peer, true)
        runCurrent()
        assertTrue(r.mutes.isMuted(peer), "누르면 곧바로 바뀐다")
        assertTrue(r.mutes.isSaving(peer))
        // ③ 날아가는 동안 다시 눌러도 보내지 않는다.
        r.mutes.setMuted(peer, false)
        runCurrent()
        assertEquals(1, r.sets().size)
        assertTrue(r.mutes.isMuted(peer))
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals("""{"p_peer_id":"$peer","p_muted":true}""", r.sets().single().bodyText)
        assertTrue(r.mutes.isMuted(peer))
        assertFalse(r.mutes.isSaving(peer))
        assertEquals(MessageMuteNotice(peer, MessageMuteText.mutedNotice, isError = false, serial = 1), r.mutes.notice)
        assertEquals("이 대화 알림을 껐어요", r.mutes.notice?.text)

        // 켜기 — 서버가 이긴다(켜 달라 했는데 꺼짐이라 답하면 꺼짐).
        r.replies.set += Reply.Json("""{"status":"ok","peer_id":"$peer","muted":true}""")
        r.mutes.setMuted(peer, false)
        assertNull(r.mutes.notice, "누르면 지난 한 줄을 걷는다")
        advanceUntilIdle()
        assertEquals("""{"p_peer_id":"$peer","p_muted":false}""", r.sets().last().bodyText)
        assertTrue(r.mutes.isMuted(peer), "응답 muted 를 들이지 않았다")
        assertEquals(MessageMuteText.mutedNotice, r.mutes.notice?.text)

        // 응답에 muted 가 없으면 보낸 값.
        r.replies.set += Reply.Json("""{"status":"ok"}""")
        r.mutes.setMuted(peer, false)
        advanceUntilIdle()
        assertFalse(r.mutes.isMuted(peer))
        assertEquals("이 대화 알림을 켰어요", r.mutes.notice?.text)
        // 다른 상대는 건드리지 않는다.
        assertFalse(r.mutes.isMuted(other))
        r.h.assertClean()
    }

    @Test
    fun refusalsAndFailuresPutTheBellBackAndSayOneLine(): Unit = runTest {
        val r = rig()
        r.replies.mine = Reply.Json("""{"status":"ok","peer_ids":["$other"]}""")
        r.open(peer)
        advanceUntilIdle()
        for (reply in listOf(
            Reply.Json("""{"status":"invalid"}"""),
            Reply.Json("""{"status":"not_found"}"""),
            Reply.Json("""{"status":"unauthorized"}"""),
            Reply.Json("""{"status":"없는낱말"}"""),
            Reply.serverDown,
            Reply.Offline,
        )) {
            r.replies.set += reply
            r.mutes.setMuted(peer, true)
            assertTrue(r.mutes.isMuted(peer))
            advanceUntilIdle()
            assertFalse(r.mutes.isMuted(peer), "되돌리지 않았다: $reply")
            assertFalse(r.mutes.isSaving(peer))
            assertEquals(MessageMuteText.failed, r.mutes.notice?.text, "$reply")
            assertEquals(true, r.mutes.notice?.isError)
            assertTrue(r.mutes.showsBell(peer), "거절 · 연결 실패는 종을 숨기지 않는다: $reply")
        }
        // 끈 상대를 켜다 실패하면 꺼짐으로 돌아간다(기준선: 반대 방향).
        r.replies.set += Reply.serverDown
        r.mutes.setMuted(other, false)
        assertFalse(r.mutes.isMuted(other))
        advanceUntilIdle()
        assertTrue(r.mutes.isMuted(other))

        // 취소(앱 전환)는 되돌리고 조용히.
        r.replies.set += Reply.Cancelled
        r.mutes.setMuted(peer, true)
        advanceUntilIdle()
        assertFalse(r.mutes.isMuted(peer))
        assertNull(r.mutes.notice)
    }

    @Test
    fun functionVanishingMidPressPutsTheBellBackAndHidesIt(): Unit = runTest {
        val r = rig()
        r.open(peer)
        advanceUntilIdle()
        r.replies.set += Reply.missingFunction
        r.mutes.setMuted(peer, true)
        advanceUntilIdle()
        assertFalse(r.mutes.isMuted(peer))
        assertFalse(r.mutes.showsBell(peer))
        assertNull(r.mutes.notice, "숨기면서 실패 글을 띄우지 않는다")
        // 다음 대화 열기에서 다시 묻는다 — 적용됐으면 다시 선다.
        r.close(peer)
        r.open(peer)
        advanceUntilIdle()
        assertTrue(r.mutes.showsBell(peer))
    }

    @Test
    fun aLateListDoesNotUndoAPressMadeWhileItWasInFlight(): Unit = runTest {
        val r = rig()
        r.open(peer)
        advanceUntilIdle()
        assertTrue(r.mutes.showsBell(peer))
        r.close(peer)
        // 다시 열 때 목록 읽기가 붙잡힌 사이 peer 를 끈다 — 목록은 '아무도 안 끔' · other 끔(누르기 전 서버 사진).
        val gate = CompletableDeferred<Unit>()
        r.replies.mine = Reply.Gate(gate, Reply.Json("""{"status":"ok","peer_ids":["$other"]}"""))
        r.open(peer)
        runCurrent()
        // 붙잡힌 읽기가 있는 동안은 가상 시간을 밀지 않는다(밀면 HTTP 시한에 걸린다).
        r.mutes.setMuted(peer, true)
        runCurrent()
        assertTrue(r.mutes.isMuted(peer))
        assertFalse(r.mutes.isSaving(peer), "누름 왕복이 끝나야 아래가 '읽기만 늦은' 경우다")
        gate.complete(Unit)
        advanceUntilIdle()
        assertTrue(r.mutes.isMuted(peer), "늦은 목록이 누른 값을 덮었다")
        assertTrue(r.mutes.isMuted(other), "누르지 않은 상대는 목록을 따른다")

        // 기준선: 누름 없이 읽으면 목록이 그대로 이긴다.
        r.close(peer)
        r.replies.mine = Reply.Json("""{"status":"ok","peer_ids":[]}""")
        r.open(peer)
        advanceUntilIdle()
        assertFalse(r.mutes.isMuted(peer))
        assertFalse(r.mutes.isMuted(other))
    }

    @Test
    fun signOutClearsEverythingAndDropsLateAnswers(): Unit = runTest {
        val r = rig()
        r.replies.mine = Reply.Json("""{"status":"ok","peer_ids":["$other"]}""")
        r.open(peer)
        advanceUntilIdle()
        assertTrue(r.mutes.isMuted(other))
        val gate = CompletableDeferred<Unit>()
        r.replies.set += Reply.Gate(gate, Reply.Json("""{"status":"ok","muted":true}"""))
        r.mutes.setMuted(peer, true)
        runCurrent()
        r.h.session.signOut()
        advanceUntilIdle()
        r.store.reset()
        assertEquals(null, r.mutes.available)
        assertEquals(emptySet(), r.mutes.mutedPeerIDs)
        assertEquals(emptySet(), r.mutes.savingPeerIDs)
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(emptySet(), r.mutes.mutedPeerIDs, "로그아웃 뒤 늦은 답이 다음 사람에게 들었다")
        assertNull(r.mutes.notice)
        assertFalse(r.mutes.showsBell(peer))
    }

    @Test
    fun gateOffAsksNothingAndNeverShowsTheBell(): Unit = runTest {
        val r = rig(gate = false)
        r.open(peer)
        advanceUntilIdle()
        assertEquals(0, r.reads(), "Windows 조립이 message_mutes_mine 을 불렀다")
        assertFalse(r.mutes.showsBell(peer))
        r.mutes.setMuted(peer, true)
        advanceUntilIdle()
        assertEquals(0, r.sets().size)
        // 기준선: 켠 조립은 묻는다.
        val on = rig(gate = true)
        on.open(peer)
        advanceUntilIdle()
        assertEquals(1, on.reads())
    }
}
