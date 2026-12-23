// 〔판 16 · 12-18 기능 조사 16번 · #d_T8pL8z38PPG8〕 오늘 순위에서 앞지르면 결과 칸 [자랑하기] — 서버 그대로 · 하루 한 번 · 막힌 사람 제외.
package com.yehsung.aingcheck.core.stores.minigame

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.MemoryPrefs
import com.yehsung.aingcheck.core.stores.games.Reply
import com.yehsung.aingcheck.core.stores.games.StoreFixtures
import com.yehsung.aingcheck.core.stores.games.StoreHarness
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardEntry
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MiniGameBragTest {
    private val me = StoreFixtures.USER
    private val a = "bbbbbbbb-0000-4000-8000-00000000000a"
    private val b = "bbbbbbbb-0000-4000-8000-00000000000b"
    private val c = "bbbbbbbb-0000-4000-8000-00000000000c"

    private fun e(id: String, score: Long) = MiniGameBoardEntry(id, "이름$id".takeLast(4), null, score, null, 1)

    @Test
    fun theOvertakenPersonIsTheHighestOneWhoWasAboveMe() {
        val before = listOf(e(a, 100), e(b, 90), e(c, 80), e(me, 50))
        val after = listOf(e(a, 100), e(me, 95), e(b, 90), e(c, 80))
        assertEquals(b, MiniGameBragRules.overtaken(before, after, me) { false }?.userID, "앞지른 둘(b · c) 가운데 가장 높던 b")
        assertEquals(c, MiniGameBragRules.overtaken(before, after, me) { it == b }?.userID, "내가 차단한 사람은 건너뛴다")
        assertNull(MiniGameBragRules.overtaken(before, after, me) { it == b || it == c })
        // 처음 순위표에 오른 판 — 제출 전엔 맨 아래였던 것으로 본다.
        assertEquals(b, MiniGameBragRules.overtaken(listOf(e(a, 100), e(b, 90)), listOf(e(a, 100), e(me, 95), e(b, 90)), me) { false }?.userID)
        // 순위가 그대로 · 제출 전 표를 모름 · 내가 표에 없음 — 없다.
        assertNull(MiniGameBragRules.overtaken(before, before, me) { false })
        assertNull(MiniGameBragRules.overtaken(null, after, me) { false })
        assertNull(MiniGameBragRules.overtaken(before, listOf(e(a, 100)), me) { false })
        // 새로 들어온 사람(제출 전 표에 없던 사람)은 앞지른 사람이 아니다.
        assertNull(MiniGameBragRules.overtaken(listOf(e(a, 100), e(me, 50)), listOf(e(a, 100), e(me, 60), e(c, 10)), me) { false })
    }

    @Test
    fun textsAreTheSameOnThreeDevices() {
        assertEquals("오늘 순위에서 민트님을 앞질렀어요", MiniGameBragText.line("민트"))
        assertEquals("[플래피 아잉] 오늘 순위에서 민트님을 앞질렀어요! 🏆", MiniGameBragText.message(MiniGameKind.flappy, "민트"))
        assertEquals(listOf("자랑하기", "보냈어요", "다시 보내기"), listOf(MiniGameBragText.button, MiniGameBragText.sent, MiniGameBragText.retry))
    }

    private class Stub {
        val boards = ArrayDeque<String>()
        val sends = ArrayDeque<Reply>()
        var tokens = 0
        fun route(r: RecordedRequest): Reply? = when {
            r.rpcName == "minigame_start_round" -> { tokens += 1; Reply.Json("""{"status":"ok","token":"t$tokens"}""") }
            r.rpcName == "minigame_submit_score" -> Reply.Json("""{"status":"ok","best_score":95,"plays":2,"improved":true}""")
            r.rpcName == "minigame_board" -> Reply.Json(boards.removeFirstOrNull() ?: "[]")
            r.rpcName == "minigame_yesterday_winner" -> Reply.Json("[]")
            r.rpcName == "send_message" -> sends.removeFirstOrNull() ?: Reply.Json("""{"status":"ok"}""")
            r.path == "/rest/v1/profiles" && r.method == "GET" -> Reply.Json("""[{"minigame_public":true}]""")
            else -> null
        }
    }

    private fun row(id: String, name: String, score: Long) = """{"user_id":"$id","display_name":"$name","best_score":$score,"plays":1}"""
    private val beforeBoard get() = "[" + listOf(row(a, "에이", 100), row(b, "민트", 90), row(me, "나", 50)).joinToString(",") + "]"
    private val afterBoard get() = "[" + listOf(row(a, "에이", 100), row(me, "나", 95), row(b, "민트", 90)).joinToString(",") + "]"

    private suspend fun TestScope.play(stub: Stub, prefs: MemoryPrefs): Pair<StoreHarness, GamesMiniGameHub> {
        val h = StoreHarness(this, prefs = prefs, route = stub::route)
        h.signIn()
        val hub = GamesMiniGameHub(h.context)
        stub.boards += beforeBoard
        stub.boards += afterBoard
        hub.openScreen(MiniGameKind.flappy)
        advanceUntilIdle()
        hub.beginRound(MiniGameKind.flappy)
        advanceUntilIdle()
        hub.recordScore(MiniGameKind.flappy, 95)
        advanceUntilIdle()
        return h to hub
    }

    @Test
    fun overtakingShowsOneLineAndSendingItOnceUsesUpTheDay() = runTest {
        val prefs = MemoryPrefs()
        val stub = Stub()
        val (h, hub) = play(stub, prefs)
        val brag = hub.brag
        assertEquals(MiniGameKind.flappy, brag?.kind)
        assertEquals(b, brag?.peerID)
        assertEquals("민트", brag?.peerName)
        assertEquals(MiniGameBrag.State.ready, brag?.state)
        assertEquals(emptyList(), h.server.bodies("send_message"), "보여 주기만으로는 보내지 않는다")
        hub.sendBrag()
        advanceUntilIdle()
        val sent = h.server.bodies("send_message")
        assertEquals(1, sent.size)
        assertTrue(sent.single().contains(b) && sent.single().contains("[플래피 아잉] 오늘 순위에서 민트님을 앞질렀어요! 🏆"), sent.single())
        assertEquals(MiniGameBrag.State.sent, hub.brag?.state)
        hub.sendBrag()
        advanceUntilIdle()
        assertEquals(1, h.server.bodies("send_message").size, "보낸 뒤 다시 눌러도 안 나간다")
        // 같은 날 · 같은 게임에서 또 앞질러도 줄이 서지 않는다(보냈을 때만 쓴 열쇠 — 기기 저장).
        val (_, again) = play(Stub(), prefs)
        assertNull(again.brag, "하루 한 번")
    }

    @Test
    fun aFailedSendSaysWhyAndCanBeRetriedAndDoesNotUseUpTheDay() = runTest {
        val prefs = MemoryPrefs()
        val stub = Stub()
        stub.sends += Reply.Json("""{"status":"not_working"}""")
        val (h, hub) = play(stub, prefs)
        hub.sendBrag()
        advanceUntilIdle()
        assertEquals(MiniGameBrag.State.failed, hub.brag?.state)
        assertEquals("근무 중일 때만 메시지를 보낼 수 있어요", hub.brag?.failure, "서버 까닭을 메시지 화면과 같은 글로")
        hub.sendBrag()
        advanceUntilIdle()
        assertEquals(2, h.server.bodies("send_message").size, "[다시 보내기]")
        assertEquals(MiniGameBrag.State.sent, hub.brag?.state)
        // 새 판을 시작하면 앞 판의 줄은 접힌다.
        hub.beginRound(MiniGameKind.flappy)
        assertNull(hub.brag)
    }
}
