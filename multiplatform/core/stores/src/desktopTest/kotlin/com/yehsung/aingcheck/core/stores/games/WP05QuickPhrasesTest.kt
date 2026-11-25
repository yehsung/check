// 〔판 10 · WP-05〕 판 안 빠른 문구만(DU-06 · 가정 A-16 · 계약 §3-9 `duel_quick_phrases()` · §13-6 A · 서버 초안 g1_05b).
//  ① 응답 해석: 줄 하나가 깨져도 나머지는 산다 · 빈 글 · 빈 id 는 버린다.
//  ② 고르기: ok → 서버 목록 그대로(빈 목록도 — 다시 안 물음) · 함수 없음(PGRST202) → 오목 여덟(다시 안 물음) · 그 밖 → 들고 있던 목록(다음에 다시 물음).
//  ③ 오목(빠른 문구만은 group 모드 규칙 — WBS 덧붙임 5): legacy 는 판 9 그대로(오목 여덟 · 자유 글 kind 'text'), group 은 서버 목록 알약만 ·
//     `p_kind:'quick'` + `p_body:<id>` · 목록 밖 id 는 보내지 않는다 · 서버가 빈 목록이면 알약 없음 · 받은 코드는 서버 글로 편다.
//  ④ 알까기: legacy 는 자유 글 그대로, group 은 목록의 글만.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.session.app.GroupGates
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiOnlineStore
import com.yehsung.aingcheck.core.stores.gomoku.DuelStubServer
import com.yehsung.aingcheck.core.stores.gomoku.FakeDuelHost
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStore
import com.yehsung.aingcheck.core.stores.gomoku.HAND_MATCH
import com.yehsung.aingcheck.core.stores.gomoku.HAND_ME
import com.yehsung.aingcheck.core.stores.gomoku.StubReply
import com.yehsung.aingcheck.core.stores.gomoku.contractClock
import com.yehsung.aingcheck.core.stores.gomoku.decodeFixture
import com.yehsung.aingcheck.core.stores.gomoku.handChat
import com.yehsung.aingcheck.core.stores.gomoku.handPayload
import com.yehsung.aingcheck.core.stores.gomoku.handState
import com.yehsung.aingcheck.core.stores.gomoku.jsonReply
import com.yehsung.aingcheck.core.stores.gomoku.settle
import com.yehsung.aingcheck.core.stores.gomoku.storeScope
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.AlkkagiCall
import com.yehsung.aingcheck.core.wire.games.AlkkagiResponse
import com.yehsung.aingcheck.core.wire.games.DuelQuickPhrase
import com.yehsung.aingcheck.core.wire.games.DuelQuickPhrasesResponse
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class WP05QuickPhrasesTest {
    private val serverList = """{"status":"ok","items":[{"id":"gg","text":"잘 뒀어요!"},{"id":"hi","text":"안녕하세요"},{"id":"rematch","text":"한 판 더?"}]}"""

    // MARK: ① 해석

    @Test
    fun responseKeepsGoodRowsAndDropsBrokenOnes() {
        val r = SwiftJson.decode(
            DuelQuickPhrasesResponse.serializer(),
            """{"status":"ok","items":[{"id":"gg","text":"잘 뒀어요"},{"id":"hi"},{"id":"","text":"빈 id"},{"id":"nice","text":""},{"id":7,"text":"숫자 id"},{"id":"oops","text":"실수했어요"}]}""",
        )
        assertEquals("ok", r.status)
        assertEquals(listOf(DuelQuickPhrase("gg", "잘 뒀어요"), DuelQuickPhrase("oops", "실수했어요")), r.items)
        val bare = SwiftJson.decode(DuelQuickPhrasesResponse.serializer(), """{"status":"unauthorized"}""")
        assertEquals("unauthorized", bare.status)
        assertTrue(bare.items.isEmpty())
    }

    // MARK: ② 고르기

    @Test
    fun resolvePicksServerListFallbackOrKeepsCurrent() {
        val current = listOf(DuelQuickPhrase("hi", "안녕하세요"))
        val ok = SwiftJson.decode(DuelQuickPhrasesResponse.serializer(), serverList)
        assertEquals(ok.items to true, DuelQuickPhrases.resolve(Result.success(ok), current))
        assertEquals(DuelQuickPhrases.fallback to true, DuelQuickPhrases.resolve(Result.success(null), current), "함수 없음이면 오목 여덟")
        assertEquals(current to false, DuelQuickPhrases.resolve(Result.failure(SupabaseWorkServiceError.InvalidResponse(500)), current))
        assertEquals(current to false, DuelQuickPhrases.resolve(Result.success(DuelQuickPhrasesResponse("unauthorized")), current))
        assertEquals(emptyList<DuelQuickPhrase>() to true, DuelQuickPhrases.resolve(Result.success(DuelQuickPhrasesResponse("ok", emptyList())), current),
            "서버가 빈 목록을 줬는데 다른 목록으로 대신했다(group 서버가 거절할 문구)")
        // 대체 목록 = 오목 여덟 코드 · 글 그대로(서버 씨앗과 같은 차례).
        assertEquals(listOf("hi", "gg", "nice", "hurry", "sorry", "think", "oops", "rematch"), DuelQuickPhrases.fallback.map { it.id })
    }

    // MARK: ③ 오목

    private fun TestScope.rig(gates: GroupGates = GroupGates.legacyFallback, configure: DuelStubServer.() -> Unit = {}): Pair<GomokuStore, DuelStubServer> {
        val server = DuelStubServer(this).apply(configure)
        val base = FakeDuelHost(server.service { contractClock }, HAND_ME, clockNow = { contractClock })
        val store = GomokuStore(storeScope(), GatedHost(base, gates))
        store.clock = { contractClock }
        store.applyState(handPayload(handState(chat = emptyList(), chatSeq = 0)))
        return store to server
    }

    @Test
    fun serverListLoadsOnceAndReplacesThePills(): Unit = runTest {
        val (store, server) = rig { queue("duel_quick_phrases", StubReply.Json(serverList)) }
        assertEquals(DuelQuickPhrases.fallback, store.duelGroup.quickPhrases, "받기 전에는 오목 여덟이 서 있다")
        store.loadQuickPhrasesIfNeeded()
        advanceUntilIdle()
        assertEquals(listOf("gg", "hi", "rematch"), store.duelGroup.quickPhrases.map { it.id }, "서버 순서를 따르지 않았다")
        assertEquals("{}", server.lastBody("duel_quick_phrases").toString(), "인자 없는 RPC 본문이 {} 가 아니다")
        store.loadQuickPhrasesIfNeeded()
        advanceUntilIdle()
        assertEquals(1, server.count("duel_quick_phrases"), "받은 뒤에도 또 물었다")
    }

    @Test
    fun missingFunctionFallsBackToGomokuEightAndStopsAsking(): Unit = runTest {
        val (store, server) = rig { queue("duel_quick_phrases", StubReply.missingFunction("duel_quick_phrases")) }
        store.loadQuickPhrasesIfNeeded()
        advanceUntilIdle()
        assertEquals(DuelQuickPhrases.fallback, store.duelGroup.quickPhrases)
        assertTrue(store.duelGroup.quickPhrasesLoaded, "함수 없음인데 다음에 또 묻게 남았다")
        store.loadQuickPhrasesIfNeeded()
        advanceUntilIdle()
        assertEquals(1, server.count("duel_quick_phrases"))
    }

    @Test
    fun transientFailureKeepsPillsAndAsksAgainLater(): Unit = runTest {
        val (store, server) = rig { queue("duel_quick_phrases", StubReply.Offline, StubReply.Json(serverList)) }
        store.loadQuickPhrasesIfNeeded()
        advanceUntilIdle()
        assertEquals(DuelQuickPhrases.fallback, store.duelGroup.quickPhrases)
        assertFalse(store.duelGroup.quickPhrasesLoaded)
        store.loadQuickPhrasesIfNeeded()
        advanceUntilIdle()
        assertEquals(2, server.count("duel_quick_phrases"))
        assertEquals("gg", store.duelGroup.quickPhrases.first().id)
    }

    @Test
    fun pillSendsQuickKindWithIdAndRefusesUnknownIds(): Unit = runTest {
        val (store, server) = rig {
            queue("gomoku_chat_send", jsonReply("status" to "ok", "server_now_ms" to 1_800_000_000_000.0))
        }
        store.sendQuick("rematch")
        advanceUntilIdle()
        assertEquals(1, server.count("gomoku_chat_send"))
        val body = server.lastBody("gomoku_chat_send")
        assertEquals("quick", body["p_kind"]!!.jsonPrimitive.content)
        assertEquals("rematch", body["p_body"]!!.jsonPrimitive.content, "글이 아니라 id 를 보내야 한다(Q-16)")
        assertEquals(HAND_MATCH, body["p_match_id"]!!.jsonPrimitive.content)
        store.sendQuick("free text")
        advanceUntilIdle()
        assertEquals(1, server.count("gomoku_chat_send"), "목록 밖 id 를 보냈다")
    }

    @Test
    fun receivedQuickCodeReadsTheServerText(): Unit = runTest {
        val (store, _) = rig { queue("duel_quick_phrases", StubReply.Json(serverList)) }
        store.loadQuickPhrasesIfNeeded()
        advanceUntilIdle()
        store.applyState(handPayload(handState(chat = listOf(handChat(1, "gg", kind = "quick"), handChat(2, "nice", kind = "quick")), chatSeq = 2)))
        assertEquals(listOf("잘 뒀어요!", "좋은 수네요"), store.chat.map { it.body }, "서버 글 · 없으면 오목 여덟 글")
    }

    @Test
    fun groupModeRefusesFreeTextButLegacyStillSends(): Unit = runTest {
        val groupGates = GroupGates.from("group", AppBootstrap.Features(stakeFree = true))
        val (group, groupServer) = rig(groupGates)
        group.chatDraft = "자유 글"
        assertFalse(group.canSendChatNow, "group 모드에서 자유 글을 보낼 수 있다고 했다")
        group.sendChatDraft()
        advanceUntilIdle()
        assertEquals(0, groupServer.count("gomoku_chat_send"), "group 모드에서 자유 글을 보냈다")
        assertEquals(DuelGroupText.quickPhrasesOnly, group.chatNotice)
        assertEquals("자유 글", group.chatDraft, "막힌 초안을 지웠다")
        // legacy 는 판 9 그대로(입력칸 · kind 'text' — 서버도 legacy 에서는 받는다, WBS 덧붙임 5).
        val (legacy, legacyServer) = rig { queue("gomoku_chat_send", jsonReply("status" to "ok", "server_now_ms" to 1_800_000_000_000.0)) }
        legacy.chatDraft = "자유 글"
        assertTrue(legacy.canSendChatNow)
        legacy.sendChatDraft()
        advanceUntilIdle()
        assertEquals(1, legacyServer.count("gomoku_chat_send"))
        assertEquals("text", legacyServer.lastBody("gomoku_chat_send")["p_kind"]!!.jsonPrimitive.content)
    }

    /** group 모드: 서버 목록이 알약이고 서버가 빈 목록을 주면 알약이 없다(오목 여덟으로 대신하지 않는다). legacy 는 판 9 그대로 오목 여덟. */
    @Test
    fun groupDrawerFollowsTheServerListEvenWhenEmptyLegacyKeepsGomokuEight(): Unit = runTest {
        val groupGates = GroupGates.from("group", AppBootstrap.Features(stakeFree = true))
        val (group, groupServer) = rig(groupGates) { queue("duel_quick_phrases", StubReply.Json(serverList)) }
        group.loadQuickPhrasesIfNeeded()
        advanceUntilIdle()
        assertEquals(listOf("gg", "hi", "rematch"), group.chatQuickPhrases.map { it.id }, "group 모드 알약이 서버 목록이 아니다")
        group.sendQuick("nice")
        advanceUntilIdle()
        assertEquals(0, groupServer.count("gomoku_chat_send"), "group 모드에서 서버 목록 밖 코드를 보냈다")

        val (empty, emptyServer) = rig(groupGates) { queue("duel_quick_phrases", StubReply.Json("""{"status":"ok","items":[]}""")) }
        empty.loadQuickPhrasesIfNeeded()
        advanceUntilIdle()
        assertTrue(empty.chatQuickPhrases.isEmpty(), "서버가 빈 목록을 줬는데 알약을 지어냈다")
        assertTrue(empty.duelGroup.quickPhrasesLoaded, "빈 목록인데 다음에 또 묻게 남았다")
        empty.sendQuick("hi")
        advanceUntilIdle()
        assertEquals(0, emptyServer.count("gomoku_chat_send"), "빈 목록인데 오목 여덟 코드를 보냈다")
        assertFalse(empty.canSendChatNow, "group 모드에서 자유 글을 보낼 수 있다고 했다")

        // 기준선: legacy 는 서버 목록과 상관없이 판 9 그대로 오목 여덟(빈 목록을 받아도).
        val (legacy, legacyServer) = rig { queue("duel_quick_phrases", StubReply.Json("""{"status":"ok","items":[]}"""), StubReply.Json("""{"status":"ok","items":[]}""")) }
        legacy.loadQuickPhrasesIfNeeded()
        advanceUntilIdle()
        assertEquals(DuelQuickPhrases.fallback, legacy.chatQuickPhrases)
        assertEquals(listOf("hi", "gg", "nice", "hurry", "sorry", "think", "oops", "rematch"), legacy.chatQuickPhrases.map { it.id })
        assertEquals(0, legacyServer.count("gomoku_chat_send"))
    }

    // MARK: ④ 알까기

    private class AlkStub : com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiServing {
        val calls = mutableListOf<AlkkagiCall>()
        val replies = mutableMapOf<String, ArrayDeque<AlkkagiResponse>>()
        fun queue(rpc: String, vararg names: String) = apply {
            replies.getOrPut(rpc) { ArrayDeque() }.addAll(names.map { decodeFixture(ALK, it, AlkkagiResponse.serializer()) })
        }
        override suspend fun call(call: AlkkagiCall): AlkkagiResponse {
            calls += call
            return replies[call.rpcName]?.removeFirstOrNull() ?: throw IllegalStateException("각본 없음 ${call.rpcName}")
        }
    }

    private suspend fun TestScope.alkkagiInMatch(gates: GroupGates?): Pair<AlkkagiOnlineStore, AlkStub> {
        val accepted = decodeFixture(ALK, "alkkagi_respond__accepted", AlkkagiResponse.serializer())
        val stub = AlkStub().queue("alkkagi_lobby", "alkkagi_lobby__ok").queue("alkkagi_state", "alkkagi_respond__accepted")
            .queue("alkkagi_chat_send", "alkkagi_chat_send__ok")
        val s = AlkkagiOnlineStore(storeScope(), stub, clock = { SwiftDate(accepted.serverNowMs / 1000) }).also { it.outsidePollStepSeconds = 3_600.0 }
        if (gates != null) s.groupGatesSource = { gates }
        s.refreshLobby()
        settle()
        s.openWindow(accepted.state!!.id)
        settle()
        return s to stub
    }

    @Test
    fun alkkagiGroupModeSendsOnlyListedPhrases(): Unit = runTest {
        val (s, stub) = alkkagiInMatch(GroupGates.from("group", AppBootstrap.Features(stakeFree = true)))
        val before = stub.calls.count { it is AlkkagiCall.ChatSend }
        s.sendChat("아무 말이나")
        settle()
        assertEquals(before, stub.calls.count { it is AlkkagiCall.ChatSend }, "group 모드에서 목록 밖 글을 보냈다")
        assertEquals(DuelGroupText.quickPhrasesOnly, s.notice)
        s.sendChat(" 안녕하세요 ")
        settle()
        val sent = stub.calls.filterIsInstance<AlkkagiCall.ChatSend>()
        assertEquals(1, sent.size, "목록의 글인데 보내지 않았다")
        assertEquals("안녕하세요", sent.single().body, "알까기는 글을 그대로 보낸다(앞뒤 공백만 다듬고)")
    }

    /** 기준선: legacy 는 판 9 그대로 자유 글(서버도 받는다 — 맥 · 아이폰과 같다). */
    @Test
    fun alkkagiLegacyStillSendsFreeText(): Unit = runTest {
        val (s, stub) = alkkagiInMatch(gates = null)
        s.sendChat("아무 말이나")
        settle()
        val sent = stub.calls.filterIsInstance<AlkkagiCall.ChatSend>()
        assertEquals(1, sent.size, "legacy 자유 글을 막았다(판 9 와 달라졌다)")
        assertEquals("아무 말이나", sent.single().body)
    }

    private companion object {
        const val ALK = "Tests/checkTests/Fixtures/alkkagi-rpc"
    }
}
