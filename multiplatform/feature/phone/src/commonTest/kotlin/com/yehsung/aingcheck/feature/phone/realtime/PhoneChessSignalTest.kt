// 〔판 22〕 폰이 체스 초인종을 듣는가 — 앱 조립(PhoneAppModel)째로, 소켓에 방송을 넣고 스토어가 본 것을 잰다.
// 손가락 시험에서 찾은 고장 둘: 내 차례에 상대가 기권해도 "내 차례예요"로 남았고, 끝난 화면을 보는 상대에게 [다시 신청]이 안 떴다(코어 폴링은 상대 차례에만 돈다).
package com.yehsung.aingcheck.feature.phone.realtime

import com.yehsung.aingcheck.core.net.realtime.RealtimeLinkConstants
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.stores.chess.ChessInvite
import com.yehsung.aingcheck.core.stores.chess.ChessPhase
import com.yehsung.aingcheck.feature.phone.FakeTransport
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneChessSignalTest {
    private val white = "aa000000-0000-4000-8000-0000000000a1"
    private val black = "bb000000-0000-4000-8000-0000000000b2"
    private val duel = "9a7156f6-f055-4590-ba98-f537ead0a600"
    private val rematch = "7c000000-0000-4000-8000-0000000000c7"

    private fun fixture(name: String) = RepoFiles.readText("Tests/checkTests/Fixtures/chess-rpc/$name.json")

    /** 서버의 지금. 시험이 바꾸면 다음 조회부터 그 답이다. */
    private inner class Table(val h: PhoneHarness, val transport: FakeTransport) {
        fun ring(times: Int = 1) = repeat(times) { transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.chessBroadcastEvent)) }
        fun chessCalls() = h.rpcNames().filter { it.startsWith("chess_") }
    }

    private var state = ""
    private var lobby = ""
    private var invite = ""

    private fun route(r: RecordedRequest): Reply? = when {
        r.rpcName == "chess_state" -> Reply.Json(if (r.bodyText.contains(rematch)) invite else state)
        r.rpcName == "chess_lobby" -> Reply.Json(lobby)
        r.rpcName?.startsWith("chess_") == true -> Reply.missingFunction
        r.rpcName?.endsWith("_lobby") == true || r.rpcName?.endsWith("_min_build") == true || r.rpcName == "gomoku_inbox" -> Reply.missingFunction
        r.rpcName?.startsWith("message_history") == true -> Reply.missingFunction
        r.rpcName == "message_unread_summary" -> Reply.Json("""{"status":"ok","total":0,"peers":[]}""")
        r.rpcName == "app_user_directory" || r.rpcName == "message_blocks" -> Reply.Json("[]")
        else -> null
    }

    /** 내 차례(백)인 판을 체스 화면에서 보고 있다. */
    private fun TestScope.myTurnOnScreen(): Table {
        state = fixture("chess_state__ok_initial_my_turn").replace(white, PhoneHarness.ME)
        lobby = fixture("chess_lobby__ok_empty")
        val transport = FakeTransport()
        val h = PhoneHarness(this, transport = transport) { route(it) }
        h.signIn()
        settle()
        val chess = h.app.chess
        chess.windowDidShow()
        launch { chess.refreshMatch(duel) }
        settle()
        assertEquals(true, chess.match?.isMyTurn, "준비: 내 차례가 아니다")
        h.app.realtime.appDidBecomeActive()
        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        settle()
        h.markRequests()
        return Table(h, transport)
    }

    private fun TestScope.settle() { repeat(4) { runCurrent(); advanceTimeBy(50) }; runCurrent() }

    /** 실제처럼 끊긴다 → 물러났다 스스로 다시 잇는다 → 붙는다(이미 붙은 소켓의 Joined 는 링이 무시한다). 요청은 붙는 순간부터 센다. */
    private fun TestScope.cutAndRejoin(t: Table) {
        val connects = t.transport.calls.count { it == "connect" }
        t.transport.emit(RealtimeTransportEvent.Closed(1006))
        var waited = 0
        while (t.transport.calls.count { it == "connect" } == connects && waited < 200) { advanceTimeBy(100); runCurrent(); waited++ }
        assertTrue(t.transport.calls.count { it == "connect" } > connects, "준비: 다시 잇지 않는다")
        t.h.markRequests()
        t.transport.emit(RealtimeTransportEvent.Opened)
        t.transport.emit(RealtimeTransportEvent.Joined)
        settle()
    }

    /** 화면이 떠 있는 동안 도는 주기 조회를 세운다(안 세우면 runTest 가 끝나지 않는다). */
    private fun Table.leave() { h.app.chess.windowDidHide(); h.app.realtime.appDidEnterBackground() }

    /** 상대가 기권해 이 판이 끝난다. */
    private fun TestScope.finishHere(t: Table) {
        state = resigned()
        launch { t.h.app.chess.refreshMatch(duel) }
        settle()
        assertEquals(ChessPhase.result, t.h.app.chess.phase, "준비: 끝난 판이 아니다")
    }

    private fun resigned() = fixture("chess_resign__ok").replace(white, PhoneHarness.ME)

    @Test
    fun theOpponentResigningOnMyTurnShowsAtOnce() = runTest {
        val t = myTurnOnScreen()
        state = resigned()
        t.ring()
        settle()
        assertEquals(true, t.h.app.chess.match?.isFinished, "내 차례에 상대가 기권했는데 판이 그대로다 — 폰이 체스 초인종을 안 듣는다")
        assertEquals(ChessPhase.result, t.h.app.chess.phase)
        assertEquals(0, t.h.count("message_unread_summary"), "체스 초인종이 메시지 조회로 샜다")
        t.leave()
    }

    @Test
    fun aRematchInviteReachesTheResultScreen() = runTest {
        val t = myTurnOnScreen()
        state = resigned()
        launch { t.h.app.chess.refreshMatch(duel) }
        settle()
        assertEquals(ChessPhase.result, t.h.app.chess.phase, "준비: 끝난 화면이 아니다")
        val now = (t.h.now().timeIntervalSince1970 * 1000).toLong()
        lobby = fixture("chess_lobby__ok_pending_in").replace(duel, rematch).replace(Regex("\"server_now_ms\": ?\\d+"), "\"server_now_ms\": $now")
        invite = fixture("chess_state__ok_initial_my_turn").replace(duel, rematch).replace(black, PhoneHarness.ME).replace(white, black)
            .replace("\"user_id\": \"${PhoneHarness.ME}\"", "\"user_id\": \"$black\"") // 신청한 사람은 방금 둔 상대다(위 바꾸기가 상대 정보까지 나로 바꾼다)
            .replace("\"status\": \"active\"", "\"status\": \"pending\"")
            .replace(Regex("\"invite_expires_ms\": ?\\d+"), "\"invite_expires_ms\": ${now + 60_000}")
            .replace(Regex("\"server_now_ms\": ?\\d+"), "\"server_now_ms\": $now")
        assertNull(t.h.app.chess.incoming)
        t.ring()
        settle()
        assertNotNull(t.h.app.chess.incoming, "끝난 화면을 보는 동안 온 [다시 신청]을 모른다")
        assertEquals(black, t.h.app.chess.incoming?.peer?.id, "방금 둔 상대의 신청이 아니다")
        assertEquals(ChessPhase.result, t.h.app.chess.phase, "신청이 끝난 화면을 치웠다")
        t.leave()
    }

    /** 요청 수: 초인종 하나에 조회 하나, 겹치면 뒤따르는 하나로 합친다. 판이 끝난 뒤 화면을 떠나면 0(맥에서 두는 판이 폰에 들어오지 않는다). */
    @Test
    fun oneRingAsksOnceAndNoneOffScreenOnceTheGameIsOver() = runTest {
        val t = myTurnOnScreen()
        t.ring()
        settle()
        assertEquals(listOf("chess_state"), t.chessCalls(), "두는 중의 초인종 하나는 그 판만 한 번 읽는다(로비는 안 읽는다)")
        t.ring(3)
        settle()
        assertTrue(t.chessCalls().size in 2..3, "겹친 초인종 셋이 합쳐지지 않았다: ${t.chessCalls()}")
        finishHere(t)
        t.h.app.chess.windowDidHide()
        t.h.markRequests()
        t.ring(3)
        settle()
        assertEquals(emptyList(), t.chessCalls(), "체스를 안 보는데 초인종이 조회를 냈다")
        t.leave()
    }

    /** 끊겼다 다시 붙으면 그 사이 것을 한 번 따라잡는다 — 초인종과 같은 조건에서만. */
    @Test
    fun rejoiningCatchesUpOnlyWhileChessIsOfInterest() = runTest {
        val t = myTurnOnScreen()
        cutAndRejoin(t)
        assertTrue("chess_lobby" in t.chessCalls(), "다시 붙었는데 체스를 따라잡지 않는다")
        finishHere(t)
        t.h.app.chess.windowDidHide()
        cutAndRejoin(t)
        assertEquals(emptyList(), t.chessCalls())
        t.leave()
    }

    /** 신청을 보내고 다른 화면에 간 사이 상대가 수락했다 — 판이 곧 시작돼 내 시계가 흐르므로 바로 알아야 한다. */
    @Test
    fun anInviteAcceptedWhileOnAnotherScreenOpensTheGame() = runTest {
        val t = myTurnOnScreen()
        finishHere(t)
        val chess = t.h.app.chess
        chess.windowDidHide()
        val peer = assertNotNull(chess.match).opponent
        chess.outgoing = ChessInvite(id = rematch, peer = peer, stake = 5, expiresAt = t.h.now().addingTimeInterval(60.0))
        lobby = fixture("chess_lobby__ok_in_match").replace(duel, rematch)
        assertTrue("\"active_match_id\": \"$rematch\"" in lobby, "준비: 로비가 새 판을 가리키지 않는다")
        invite = fixture("chess_state__ok_initial_my_turn").replace(duel, rematch).replace(white, PhoneHarness.ME)
        t.h.markRequests()
        t.ring()
        settle()
        assertEquals(rematch, chess.match?.id, "신청해 두고 다른 화면에 간 사이의 수락을 모른다")
        assertEquals(ChessPhase.playing, chess.phase)
        assertNull(chess.outgoing)
        t.leave()
    }

    /** 두던 판을 두고 다른 화면에 간 사이 상대가 기권했다 — 끊겼다 다시 붙은 때도 같다. */
    @Test
    fun aHeldGameKeepsListeningOffScreen() = runTest {
        val t = myTurnOnScreen()
        t.h.app.chess.windowDidHide()
        state = resigned()
        t.h.markRequests()
        t.ring()
        settle()
        assertTrue("chess_state" in t.chessCalls(), "두던 판이 있는데 화면 밖 초인종을 버렸다")
        assertEquals(ChessPhase.result, t.h.app.chess.phase)
        t.leave()
    }

    /** 끊긴 사이(신호 없음) 상대가 기권했다. 로비의 진행 중 판은 비어 있고 내 차례라 폴링도 안 묻는다 — 다시 붙은 순간의 따라잡기가 그 판을 읽어야 안다. */
    @Test
    fun aResignMissedWhileDisconnectedShowsAfterRejoining() = runTest {
        val t = myTurnOnScreen()
        state = resigned()
        cutAndRejoin(t)
        assertEquals(ChessPhase.result, t.h.app.chess.phase, "다시 붙었는데 끝난 판이 '내 차례'로 남았다")
        t.leave()
    }

    /** 앱을 뒤로 보낸 사이 상대가 기권했다(소켓은 내려가 있었다). */
    @Test
    fun aResignMissedInTheBackgroundShowsOnReturn() = runTest {
        val t = myTurnOnScreen()
        val games = t.h.app.games
        games.appDidBecomeActive()
        games.chessScreenDidAppear()
        settle()
        games.appDidEnterBackground()
        state = resigned()
        settle()
        assertEquals(ChessPhase.playing, t.h.app.chess.phase, "준비: 뒤에 있는 동안 이미 알았다 — 돌아온 순간을 재지 못한다")
        games.appDidBecomeActive()
        settle()
        assertEquals(ChessPhase.result, t.h.app.chess.phase, "돌아왔는데 끝난 판이 '내 차례'로 남았다")
        t.leave()
    }
}
