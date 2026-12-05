// 원본: Tests/checkTests/V03xxYutStoreTests.swift @ 9c3e0f9f(feat/aing-yut — 맥 윷놀이 스토어 시험을 옮김) — Android
//
// 아잉 윷놀이 와이어 · 스토어 계약. **모양이 아니라 결과를 잰다.** 서버 응답은 서버 초안을 하네스에 올려 실제로 받은 원문
// (Tests/checkTests/Fixtures/yut-rpc — 맥 시험과 같은 파일)이다. 옵셔널 칸은 키가 한 글자만 어긋나도 조용히 null 이 되므로 값까지 잰다.
package com.yehsung.aingcheck.core.stores.yut

import com.yehsung.aingcheck.core.rules.yut.YutPhase
import com.yehsung.aingcheck.core.rules.yut.YutThrow
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.gomoku.DuelStubServer
import com.yehsung.aingcheck.core.stores.gomoku.FakeDuelHost
import com.yehsung.aingcheck.core.stores.gomoku.StubReply
import com.yehsung.aingcheck.core.stores.gomoku.decodeFixture
import com.yehsung.aingcheck.core.stores.gomoku.fixtureText
import com.yehsung.aingcheck.core.stores.gomoku.settle
import com.yehsung.aingcheck.core.stores.gomoku.storeScope
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.YutActionResponse
import com.yehsung.aingcheck.core.wire.games.YutCreateRequest
import com.yehsung.aingcheck.core.wire.games.YutInviteRequest
import com.yehsung.aingcheck.core.wire.games.YutLobbyResponse
import com.yehsung.aingcheck.core.wire.games.YutMoveRequest
import com.yehsung.aingcheck.core.wire.games.YutRPCStatus
import com.yehsung.aingcheck.core.wire.games.YutRankingRequest
import com.yehsung.aingcheck.core.wire.games.YutRankingResponse
import com.yehsung.aingcheck.core.wire.games.YutReactRequest
import com.yehsung.aingcheck.core.wire.games.YutStateRequest
import com.yehsung.aingcheck.core.wire.games.YutThrowRequest
import com.yehsung.aingcheck.core.wire.games.YutWire
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.SerializationStrategy
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.boolean
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

private const val FIX = "Tests/checkTests/Fixtures/yut-rpc"
private const val ME = "267a3495-643c-40cc-b1a7-14967166eae1"

private fun action(name: String): YutActionResponse = decodeFixture(FIX, name, YutActionResponse.serializer())

private fun <T> keys(serializer: SerializationStrategy<T>, value: T): Set<String> =
    Json.parseToJsonElement(SwiftJson.encode(serializer, value)).jsonObject.keys

@OptIn(ExperimentalCoroutinesApi::class)
class YutStoreTest {
    private class Rig(val store: YutStore, val server: DuelStubServer) {
        var now: SwiftDate = SwiftDate(1_795_627_290.0)
    }

    private fun TestScope.rig(me: String = ME): Rig {
        val server = DuelStubServer(this)
        lateinit var rig: Rig
        val clock = { rig.now }
        val host = FakeDuelHost(server.service(clock), me, AppConfig(duelsEnabled = false), clock)
        val store = YutStore(host, storeScope(), clock)
        rig = Rig(store, server)
        store.pollStepSeconds = 3_600.0
        store.lobbyPollSeconds = 3_600.0
        store.practiceDelaySeconds = 3_600.0
        return rig
    }

    // MARK: 와이어

    @Test
    fun lobbyDecodes() {
        val lobby = decodeFixture(FIX, "lobby", YutLobbyResponse.serializer())
        assertEquals(YutRPCStatus.ok, lobby.status)
        val invite = assertNotNull(lobby.invites?.firstOrNull())
        assertTrue(invite.host?.displayName == "abto.app" && invite.seatsMax == 2L && invite.isPublic == false)
        assertTrue(invite.members?.any { it.state == "invited" } == true)
        val room = assertNotNull(lobby.publicRooms?.firstOrNull())
        assertTrue(room.isPublic == true && room.seatsMax == 2L && room.teams == false && room.joinedCount == 1L)
        assertTrue((lobby.users ?: emptyList()).any { it.userId != null && it.capable == true })
        assertNotNull(lobby.me?.record?.games)
        assertTrue(lobby.decisionMs == 15_000.0 && lobby.piecesPerSide == 4L)
    }

    @Test
    fun formingDecodes() {
        val r = action("state_forming")
        val s = assertNotNull(r.state)
        assertTrue(r.status == YutRPCStatus.ok && s.isForming)
        assertNull(YutStore.gameState(s), "방 단계는 판 모양이 없다")
        assertTrue(s.members?.size == 2 && s.members?.first()?.isHost == true)
    }

    @Test
    fun moveStateDecodesAndMatchesLocalRules() {
        val s = assertNotNull(action("state_move_mine").state)
        assertTrue(s.isActive && s.isMyTurn && s.phase == "move")
        assertEquals(listOf(5L, 3L), s.pending)
        assertEquals(2, s.legal?.size)
        val g = assertNotNull(YutStore.gameState(s))
        assertTrue(g.phase == YutPhase.moving && g.pending == listOf(YutThrow.mo, YutThrow.geol) && g.setup.players == 2 && g.pieces.size == 2)
        // 앱 규칙이 같은 판에서 같은 움직임을 낸다(서버 legal ↔ YutGameState.legalMoves).
        val local = g.legalMoves().map { "${it.result.rawValue}/${it.piece}/${it.to}" }.toSet()
        val server = (s.legal ?: emptyList()).map { "${it.result}/${it.piece}/${it.to}" }.toSet()
        assertEquals(server, local)
        val theirs = assertNotNull(action("state_move_theirs").state)
        assertTrue(!theirs.isMyTurn && (theirs.legal ?: emptyList()).isEmpty())
        val table = YutStore.table(s, g)
        assertTrue(table.isMyTurn && table.legal.size == 2 && table.dueAtMs != null)
        // 기준선: 상대 차례 판은 고를 움직임이 없다(같은 변환이 늘 둘을 내면 위 단언이 거짓 초록이 된다).
        val theirTable = YutStore.table(theirs, assertNotNull(YutStore.gameState(theirs)))
        assertTrue(!theirTable.isMyTurn && theirTable.legal.isEmpty())
    }

    @Test
    fun actionResponsesDecode() {
        val again = action("throw_again")
        assertTrue(again.result == 5L && again.state?.phase == "throw")
        val move = action("move")
        assertTrue(move.move?.result == 5L && move.move?.to == 5L && move.move?.group == listOf(0L))
        val finished = assertNotNull(action("state_finished").state)
        assertTrue(finished.isFinished && finished.endReason == "won" && finished.winnerSide != null)
        assertTrue(finished.seats?.any { it.isWinner == true && it.finalRank == 1L } == true)
        assertTrue((finished.events ?: emptyList()).any { it.kind == "end" && it.pub?.winnerSide == finished.winnerSide })
        val stale = action("stale")
        assertTrue(stale.status == YutRPCStatus.notActive || stale.status == YutRPCStatus.stale)
        val ranking = decodeFixture(FIX, "ranking", YutRankingResponse.serializer())
        assertTrue(ranking.status == YutRPCStatus.ok && (ranking.rows ?: emptyList()).all { it.wins <= it.games })
        assertTrue(ranking.me?.rank != null && (ranking.me?.games ?: 0) > 0, "순위 응답의 내 등수")
    }

    @Test
    fun statusVocabulary() {
        assertEquals(YutRPCStatus.unknown, SwiftJson.decode(YutActionResponse.serializer(), """{"status":"brand_new_value"}""").status)
        assertEquals(YutRPCStatus.suspended, SwiftJson.decode(YutActionResponse.serializer(), """{"status":"suspended"}""").status)
        assertTrue(YutNoticeText.status(YutRPCStatus.suspended)?.contains("정지") == true)
        // 모든 상태값이 사람 말로 가거나(null 이면 조용히) — 서버 낱말을 그대로 내보이지 않는다.
        for (s in YutRPCStatus.entries) YutNoticeText.status(s)?.let { assertFalse(it.contains('_'), "$s → $it") }
    }

    @Test
    fun requestKeysMatchSQL() {
        assertEquals(setOf("p_protocol", "p_public"), keys(YutCreateRequest.serializer(), YutCreateRequest(pPublic = true)))
        assertEquals(setOf("p_protocol", "p_match_id", "p_user_id"), keys(YutInviteRequest.serializer(), YutInviteRequest(pMatchId = "m", pUserId = "u")))
        assertEquals(setOf("p_protocol", "p_match_id", "p_since_seq"), keys(YutStateRequest.serializer(), YutStateRequest(pMatchId = "m", pSinceSeq = 0)))
        assertEquals(setOf("p_protocol", "p_match_id", "p_seq"), keys(YutThrowRequest.serializer(), YutThrowRequest(pMatchId = "m", pSeq = 3)))
        assertEquals(
            setOf("p_protocol", "p_match_id", "p_seq", "p_result", "p_piece"),
            keys(YutMoveRequest.serializer(), YutMoveRequest(pMatchId = "m", pSeq = 3, pResult = 2, pPiece = 0)),
        )
        assertEquals(setOf("p_protocol", "p_match_id", "p_key"), keys(YutReactRequest.serializer(), YutReactRequest(pMatchId = "m", pKey = "joy")))
        // 계약 §13-6 G · F — 범위 · 그룹은 값이 있을 때만 싣는다.
        assertEquals(setOf("p_protocol"), keys(YutRankingRequest.serializer(), YutRankingRequest()))
        assertEquals(setOf("p_protocol", "p_scope"), keys(YutRankingRequest.serializer(), YutRankingRequest(pScope = "global")))
        assertEquals(setOf("p_protocol", "p_scope", "p_team_id"), keys(YutRankingRequest.serializer(), YutRankingRequest(pScope = "group", pTeamId = "t1")))
        assertTrue(YutWire.RPC.all.size == 13 && YutWire.RPC.all.all { it.startsWith("yut_") })
        assertEquals("yut", YutWire.broadcastEvent)
    }

    // MARK: 연습판

    @Test
    fun practiceRunsToTheEnd() = runTest {
        for (round in 1..3) {
            val r = rig()
            var seed = round.toULong() * 977uL
            r.store.practiceRoll = {
                seed = seed * 6364136223846793005uL + 1442695040888963407uL
                ((seed shr 33) % 16uL).toInt()
            }
            r.store.startPractice()
            assertTrue(r.store.screen == YutScreen.playing && r.store.isPractice && r.store.table?.isPractice == true)
            assertTrue(r.store.table?.game?.setup?.players == 2 && r.store.table?.game?.setup?.teams == false, "연습판은 1:1 만")
            assertFalse(r.store.hasLiveMatch, "연습판은 서버 판이 아니다 — 다른 게임 입구를 막지 않는다")
            var guard = 0
            while (true) {
                val practice = r.store.practice ?: break
                if (practice.game.winnerSide != null) break
                guard += 1
                assertTrue(guard < 20_000, "연습판이 끝나지 않는다")
                if (practice.game.turnSeat == practice.mySeat) {
                    if (practice.game.phase == YutPhase.throwing) {
                        r.store.practiceThrow()
                    } else {
                        val move = assertNotNull(r.store.table?.legal?.firstOrNull(), "내 차례 고르기인데 legal 이 비었다")
                        r.store.practiceMove(move)
                    }
                } else {
                    r.store.practiceBotStep()
                }
            }
            assertEquals(YutScreen.finished, r.store.screen)
            val table = assertNotNull(r.store.table)
            assertTrue(table.isFinished && table.ranks.size == 2 && 1 in table.ranks.values)
            val line = YutNoticeText.turnLine(table)
            assertTrue(line == YutNoticeText.youWon || line == YutNoticeText.youLost)
            assertEquals(0, r.server.calls.size, "연습판은 서버를 부르지 않는다")
            r.store.leavePractice()
            assertEquals(YutScreen.lobby, r.store.screen)
            r.store.reset()
        }
    }

    // MARK: 서버 방 → 판

    @Test
    fun serverRoomToMatch() = runTest {
        val r = rig()
        r.server.respondWith("yut_create") { _, _ -> StubReply.Json(fixtureText(FIX, "create")) }
        r.server.respondWith("yut_start") { _, _ -> StubReply.Json(fixtureText(FIX, "start")) }
        r.server.respondWith("yut_lobby") { _, _ -> StubReply.Json(fixtureText(FIX, "lobby")) }
        r.server.respondWith("yut_state") { _, _ -> StubReply.Json(fixtureText(FIX, "state_forming")) }
        r.store.createRoom(isPublic = false)
        settle()
        assertTrue(r.store.screen == YutScreen.room && r.store.isHostOfRoom)
        val body = r.server.lastBody("yut_create")
        assertTrue(body["p_public"]?.jsonPrimitive?.boolean == false && body["p_protocol"]?.jsonPrimitive?.int == 1)
        assertTrue(body["p_seats"] == null && body["p_teams"] == null, "1:1 만 — 자리 수 · 편 인자는 없다")
        r.store.start()
        settle()
        assertEquals(YutScreen.playing, r.store.screen)
        assertTrue(r.store.hasLiveMatch, "서버 판에 내 자리가 있으면 다른 게임 입구를 막는 근거가 된다")
        val table = assertNotNull(r.store.table)
        assertTrue(!table.isPractice && table.game.setup.players == 2 && table.seatNames.size == 2)
        // 연습판 id 의 state 는 받지 않는다(칸 나눔).
        val current = assertNotNull(r.store.match)
        assertEquals(YutStore.ApplyOutcome.ignored, r.store.applyState(current.copy(id = "ai-1")))
        // 같은 판의 낮은 seq 는 버린다 · 판이 된 id 의 늦은 방 응답도 버린다.
        assertEquals(YutStore.ApplyOutcome.ignored, r.store.applyState(current.copy(seq = current.seq - 1)))
        assertEquals(YutStore.ApplyOutcome.ignored, r.store.applyState(current.copy(status = "forming")))
        // 기준선: 같은 seq 의 새 state 는 받는다.
        assertEquals(YutStore.ApplyOutcome.applied, r.store.applyState(current))
        r.store.reset()
    }

    @Test
    fun throwAndMoveSendSeq() = runTest {
        val mine = assertNotNull(action("state_move_mine").state)
        val userID = assertNotNull(mine.seats?.firstOrNull { it.seatNo == mine.mySeat }?.user?.userId)
        val r = rig(me = userID)
        r.server.respondWith("yut_state") { _, _ -> StubReply.Json(fixtureText(FIX, "state_move_mine")) }
        r.server.respondWith("yut_move") { _, _ -> StubReply.Json(fixtureText(FIX, "move")) }
        r.server.respondWith("yut_lobby") { _, _ -> StubReply.Json(fixtureText(FIX, "lobby")) }
        r.store.refreshState(mine.id)
        settle()
        val table = assertNotNull(r.store.table)
        assertTrue(table.isMyTurn && table.game.phase == YutPhase.moving)
        val pick = assertNotNull(table.legal.firstOrNull { it.result == YutThrow.mo })
        r.store.choose(pick)
        settle()
        val call = r.server.lastBody("yut_move")
        assertEquals(mine.seq.toInt(), call["p_seq"]?.jsonPrimitive?.int)
        assertEquals(5, call["p_result"]?.jsonPrimitive?.int)
        assertEquals(0, call["p_piece"]?.jsonPrimitive?.int)
        // 내 차례 · 던지기 단계가 아니면 던지기를 보내지 않는다.
        r.store.throwSticks()
        settle()
        assertEquals(0, r.server.count("yut_throw"))
        r.store.reset()
    }

    // MARK: 받은 초대 · 초인종

    @Test
    fun invitesSurfaceOnceHideBlockedAndExpire() = runTest {
        val r = rig(me = "3e240c02-8972-478e-a674-014f498a641b")
        r.server.respondWith("yut_lobby") { _, _ -> StubReply.Json(fixtureText(FIX, "lobby")) }
        val arrived = mutableListOf<String>()
        r.store.onInviteArrived = { arrived += it.id }
        r.store.refreshLobby()
        settle()
        assertTrue(r.store.hasIncomingInvite)
        assertEquals(1, arrived.size)
        r.store.refreshLobby()
        settle()
        assertEquals(1, arrived.size, "같은 초대는 한 번만 알린다")
        r.store.hiddenPeerIDs = setOf(ME)
        assertFalse(r.store.hasIncomingInvite, "차단한 방장의 초대는 안 보인다")
        r.store.hiddenPeerIDs = emptySet()
        assertTrue(r.store.hasIncomingInvite, "기준선: 차단을 풀면 다시 보인다")
        // 방 TTL(10분)이 지나면 코어 타이머가 목록에서 걷는다(화면이 닫혀 있어도 — 배지가 스스로 내려간다).
        r.now = SwiftDate(r.now.timeIntervalSince1970 + 601)
        advanceTimeBy(601_000)
        runCurrent()
        assertFalse(r.store.hasIncomingInvite, "만료된 초대가 남았다")
        r.store.reset()
    }

    @Test
    fun signalsCoalesce() = runTest {
        val r = rig()
        r.server.respondWith("yut_lobby") { _, _ -> StubReply.Delayed(0.2, StubReply.Json(fixtureText(FIX, "lobby"))) }
        // ① 조회가 아직 안 나갔을 때 셋 → 한 번.
        r.store.handleSignal()
        r.store.handleSignal()
        r.store.handleSignal()
        advanceTimeBy(1_000)
        runCurrent()
        assertEquals(1, r.server.count("yut_lobby"), "조회 전 신호 셋 → 조회 하나")
        assertTrue(r.store.hasIncomingInvite)
        // ② 조회가 도는 중(응답 0.2초)에 둘 → 끝난 뒤 한 번 더(모두 셋).
        r.store.handleSignal()
        runCurrent()
        assertEquals(2, r.server.count("yut_lobby"))
        r.store.handleSignal()
        r.store.handleSignal()
        advanceTimeBy(1_000)
        runCurrent()
        assertEquals(3, r.server.count("yut_lobby"), "도는 중 신호 둘 → 뒤따르는 조회 하나")
        r.store.reset()
    }

    @Test
    fun resetClearsEverything() = runTest {
        val r = rig()
        r.store.startPractice()
        r.server.respondWith("yut_lobby") { _, _ -> StubReply.Json(fixtureText(FIX, "lobby")) }
        r.store.refreshLobby()
        settle()
        assertTrue(r.store.practice != null && r.store.lobby != null)
        val generation = r.store.resetGeneration
        r.store.reset()
        assertTrue(r.store.practice == null && r.store.lobby == null && r.store.match == null && r.store.notice == null)
        assertEquals(generation + 1, r.store.resetGeneration)
        assertFalse(r.store.hasIncomingInvite)
    }
}
