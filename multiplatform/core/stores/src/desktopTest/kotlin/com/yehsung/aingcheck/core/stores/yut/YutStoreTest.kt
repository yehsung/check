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
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.SerializationStrategy
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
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
private const val ME = "26111111-0000-4000-8000-0000000000a1"
private const val MATCH = "5e111111-0000-4000-8000-0000000000a1"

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
        assertTrue(invite.host?.displayName == "acorn-01" && invite.seatsMax == 2L && invite.isPublic == false)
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
        val r = rig(me = "3e111111-0000-4000-8000-0000000000b2")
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

    // MARK: 이모지 — 누름 → 상대 화면(맥 V0412YutReactionTests 와 같은 셋)

    /** 두 사람이 함께 보는 흉내 서버(yut_state · yut_react). 규칙은 서버 원문과 같다 — 2초 안의 두 번째는 too_fast · state 는 최근 10초를 싣는다. */
    private class ReactionServer(val scope: TestScope) {
        val rows = mutableListOf<Triple<Int, String, Long>>()
        var failing = false

        /** 다음 이모지 하나만 늦게 닿는다. */
        var nextReactDelayMs = 0L
        val start = 1_795_627_290_000L
        fun now(): Long = start + scope.testScheduler.currentTime

        fun state(seat: Int): String {
            val base = Json.parseToJsonElement(fixtureText(FIX, if (seat == 0) "state_move_mine" else "state_move_theirs")).jsonObject
            val recent = rows.filter { now() - it.third < 10_000 }
                .joinToString(",", "[", "]") { """{"seat_no":${it.first},"key":"${it.second}","at_ms":${it.third}}""" }
            val state = JsonObject(base.getValue("state").jsonObject + ("reactions" to Json.parseToJsonElement(recent)))
            return """{"status":"ok","server_now_ms":${now()},"state":$state}"""
        }

        fun react(seat: Int, key: String): StubReply {
            if (failing) return StubReply.Json("{}", 500)
            val wait = nextReactDelayMs
            nextReactDelayMs = 0
            val at = now() + wait
            val fast = rows.any { it.first == seat && at - it.third < 2_000 }
            if (!fast) rows += Triple(seat, key, at)
            return StubReply.Delayed(wait / 1000.0, StubReply.Json("""{"status":"${if (fast) "too_fast" else "ok"}"}"""))
        }
    }

    private fun TestScope.reactionRig(shared: ReactionServer, seat: Int): Rig {
        val user = assertNotNull(action("state_move_mine").state?.seats?.first { it.seatNo == seat.toLong() }?.user?.userId)
        val r = rig(user)
        r.server.respondWith("yut_state") { _, _ -> StubReply.Json(shared.state(seat)) }
        r.server.respondWith("yut_react") { body, _ -> shared.react(seat, body.getValue("p_key").jsonPrimitive.content) }
        return r
    }

    private fun Rig.bubble(seat: Int): String? = store.table?.let { store.reactionBubble(seat, it) }?.face

    private suspend fun Rig.refresh(shared: ReactionServer) {
        now = SwiftDate(shared.now() / 1000.0)
        store.refreshState(assertNotNull(action("state_move_mine").state).id)
    }

    @Test
    fun reactionReachesTheOpponentOnceAndFades() = runTest {
        val shared = ReactionServer(this)
        val me = reactionRig(shared, 0)
        val other = reactionRig(shared, 1)
        me.refresh(shared)
        other.refresh(shared)
        me.store.react("joy")
        assertEquals("😄", me.bubble(0), "누른 화면에 안 떴다")
        assertFalse(me.store.isWorking, "이모지가 던지기를 막는다")
        assertNull(other.bubble(0))
        other.store.handleSignal()
        advanceTimeBy(300)
        assertEquals("😄", other.bubble(0), "상대 화면에 안 떴다")
        assertNull(other.bubble(1), "내 자리에 떴다")
        advanceTimeBy(2_600)
        assertNull(other.bubble(0), "안 걷혔다")
        assertNull(me.bubble(0))
        other.refresh(shared)
        me.refresh(shared)
        assertTrue(other.bubble(0) == null && me.bubble(0) == null, "본 것이 또 떴다")
        other.store.react("angry")
        me.refresh(shared)
        assertEquals("😠", me.bubble(1))
    }

    @Test
    fun reactionCooldownSendsOnceThenReplaces() = runTest {
        val shared = ReactionServer(this)
        val me = reactionRig(shared, 0)
        me.store.reactionShowSeconds = 30.0
        me.refresh(shared)
        me.store.react("joy")
        assertFalse(me.store.canReact)
        me.store.react("sad")
        assertEquals(1, me.server.count("yut_react"))
        advanceTimeBy(2_400)
        assertTrue(me.store.canReact)
        me.store.react("sad")
        assertEquals(listOf("joy", "sad"), shared.rows.map { it.second }, "단추가 켜졌는데 서버가 버렸다")
        assertEquals("😢", me.bubble(0))
    }

    @Test
    fun slowFirstReactionDoesNotSwallowTheSecond() = runTest {
        val shared = ReactionServer(this)
        val me = reactionRig(shared, 0)
        me.refresh(shared)
        shared.nextReactDelayMs = 1_000
        me.store.react("joy")
        repeat(100) { if (!me.store.canReact) advanceTimeBy(100) }
        assertTrue(me.store.canReact)
        me.store.react("sad")
        assertEquals(listOf("joy", "sad"), shared.rows.map { it.second }, "단추가 켜졌는데 서버가 버렸다")
    }

    @Test
    fun connectionNoticeClearsWhenTheStateComesBack() = runTest {
        val shared = ReactionServer(this)
        val me = reactionRig(shared, 0)
        me.refresh(shared)
        me.server.respondWith("yut_state") { _, _ -> StubReply.Json("{}", 500) }
        me.refresh(shared)
        assertEquals(YutNoticeText.checkConnection, me.store.notice, "끊긴 것을 안 알린다")
        me.server.respondWith("yut_state") { _, _ -> StubReply.Json(shared.state(0)) }
        me.refresh(shared)
        assertEquals(YutNoticeText.checkConnection, me.store.notice, "읽을 새 없이 꺼졌다")
        advanceTimeBy(1_600)
        me.refresh(shared)
        assertNull(me.store.notice, "연결이 돌아왔는데 안내가 차례 글을 계속 덮는다")
    }

    @Test
    fun reactionFailureStaleAndPractice() = runTest {
        val shared = ReactionServer(this)
        val me = reactionRig(shared, 0)
        me.refresh(shared)
        shared.failing = true
        me.store.react("joy")
        assertNull(me.bubble(0), "안 갔는데 내 화면에만 남았다")
        assertEquals(YutNoticeText.checkConnection, me.store.notice)
        advanceTimeBy(2_600)
        assertNull(me.store.notice, "안내가 차례 글을 계속 덮는다")
        shared.rows += Triple(1, "joy", shared.now() - 7_000)
        shared.rows += Triple(1, "nope", shared.now())
        me.refresh(shared)
        assertNull(me.bubble(1))
        shared.rows += Triple(1, "heart", shared.now())
        me.refresh(shared)
        assertEquals("❤️", me.bubble(1))
        me.store.reset()
        assertTrue(me.store.canReact)
        me.store.startPractice()
        assertTrue(me.store.isPractice)
        assertNull(me.bubble(1))
    }

    // MARK: [돌아왔어요] — 서버가 바쁜 순간(stale)

    /** 내 자리(0)가 비움인 판을 연 채로 시작한다. yut_back 은 [answers] 차례로 답하고(모자라면 마지막 것), `ok` 면 자리가 풀린 판을 싣는다. */
    private suspend fun TestScope.awayRig(vararg answers: String): Rig {
        val r = rig()
        r.server.respondWith("yut_state") { _, _ -> StubReply.Json(seatState("ok", away = true)) }
        r.server.respondWith("yut_back") { _, index ->
            val status = answers[minOf(index, answers.size - 1)]
            StubReply.Json(seatState(status, away = status != "ok"))
        }
        r.store.isWindowVisible = true
        r.store.refreshState(MATCH)
        assertEquals(true, r.store.actualTable?.isAway(0), "시험 준비: 비움인 판이 아니다")
        return r
    }

    private fun seatState(status: String, away: Boolean, id: String = MATCH, match: String = "active", seq: Long? = null, reason: String? = null): String {
        val base = Json.parseToJsonElement(fixtureText(FIX, "state_move_mine")).jsonObject.getValue("state").jsonObject
        val seats = base.getValue("seats").jsonArray.mapIndexed { i, seat ->
            if (i == 0) JsonObject(seat.jsonObject + ("away" to JsonPrimitive(away)) + ("away_reason" to JsonPrimitive(reason))) else seat
        }
        val state = JsonObject(base + mapOf("seats" to JsonArray(seats), "id" to JsonPrimitive(id), "status" to JsonPrimitive(match)) + (seq?.let { mapOf("seq" to JsonPrimitive(it)) } ?: emptyMap()))
        return """{"status":"$status","state":$state}"""
    }

    @Test
    fun comeBackIsSentOnceMoreWhenTheServerWasBusy() = runTest {
        val r = awayRig("stale", "ok")
        val press = launch { r.store.comeBack() }
        advanceTimeBy(290)
        runCurrent()
        assertEquals(1, r.server.count("yut_back"), "0.3초 전에 다시 보냈다")
        press.join()
        assertEquals(2, r.server.count("yut_back"))
        assertEquals(false, r.store.actualTable?.isAway(0), "다시 보냈는데도 비움이다")
    }

    @Test
    fun comeBackStopsAfterOneRetryAndCanBePressedAgain() = runTest {
        val r = awayRig("stale")
        r.store.comeBack()
        advanceTimeBy(5_000)
        assertEquals(2, r.server.count("yut_back"), "한 번만 더 보낸다")
        assertEquals(true, r.store.actualTable?.isAway(0))
        assertFalse(r.store.isWorking, "단추가 꺼진 채 남았다")
        r.store.comeBack()
        assertEquals(4, r.server.count("yut_back"))
    }

    @Test
    fun comeBackIsNotRepeatedWhenItAlreadyWorked() = runTest {
        val r = awayRig("ok")
        r.store.comeBack()
        advanceTimeBy(1_000)
        assertEquals(1, r.server.count("yut_back"))
        // 답은 stale 인데 실린 판에서는 벌써 풀렸다.
        val b = awayRig("stale")
        b.server.respondWith("yut_back") { _, _ -> StubReply.Json(seatState("stale", away = false)) }
        b.store.comeBack()
        assertEquals(1, b.server.count("yut_back"))
    }

    /** 0.3초 사이에 [during] 이 일어나면 두 번째 [돌아왔어요]를 보내지 않는다. */
    private fun neverResent(what: String, during: suspend TestScope.(Rig) -> Unit) = runTest {
        val r = awayRig("stale", "ok")
        val press = launch { r.store.comeBack() }
        advanceTimeBy(100)
        runCurrent()
        assertEquals(1, r.server.count("yut_back"), "시험 준비: 첫 요청이 안 갔다")
        during(r)
        press.join()
        advanceTimeBy(5_000)
        assertEquals(1, r.server.count("yut_back"), what)
    }

    @Test
    fun comeBackNeverPullsBackSomeoneWhoLeft() = neverResent("나간 사람을 판으로 되돌렸다") { r ->
        r.server.respondWith("yut_leave") { _, _ -> StubReply.Json(seatState("ok", away = true)) }
        r.store.leaveMatch()
        assertEquals(true, r.store.match?.isActive, "시험 준비: 판이 남아 있어야 뜻이 있다")
    }

    @Test
    fun comeBackIsNotResentAfterTheScreenCloses() = neverResent("닫은 화면이 보냈다") { r -> r.store.windowDidClose() }

    @Test
    fun comeBackIsNotResentAfterTheMatchEnds() = neverResent("끝난 판에 보냈다") { r ->
        r.server.respondWith("yut_state") { _, _ -> StubReply.Json(seatState("ok", away = true, match = "finished")) }
        r.store.refreshState(MATCH)
    }

    @Test
    fun comeBackIsNotResentWhenTheAppGoesToTheBackground() = neverResent("뒤로 간 앱이 보냈다") { r -> r.store.windowOcclusionDidChange(visible = false) }

    /** 다시 보내기는 서버가 바쁘다고 답했을 때만 — 연결이 끊긴 것은 안내 한 줄로 끝난다. */
    @Test
    fun comeBackIsNotResentWhenTheConnectionFails() = runTest {
        val r = awayRig("stale")
        r.server.respondWith("yut_back") { _, _ -> StubReply.Offline }
        r.store.comeBack()
        advanceTimeBy(5_000)
        assertEquals(1, r.server.count("yut_back"))
        assertEquals(true, r.store.actualTable?.isAway(0), "시험 준비: 비움이 남아 있어야 뜻이 있다")
        assertEquals(YutNoticeText.checkConnection, r.store.notice)
    }

    @Test
    fun comeBackIsNotResentToAnotherMatch() = neverResent("다른 판에 보냈다") { r ->
        r.store.match = null
        r.server.respondWith("yut_state") { _, _ -> StubReply.Json(seatState("ok", away = true, id = "5e111111-0000-4000-8000-0000000000b2")) }
        r.store.refreshState("5e111111-0000-4000-8000-0000000000b2")
    }

    /** 다른 요청의 답을 기다리는 중이면 안 보낸다 — 보내면 방금 누른 던지기가 stale 로 버려진다. */
    @Test
    fun comeBackNeverPushesAsideARequestInFlight() = neverResent("답을 기다리는 요청을 밀어냈다") { r ->
        r.server.respondWith("yut_react") { _, _ -> StubReply.Delayed(1.0, StubReply.Json("""{"status":"ok"}""")) }
        launch { r.store.react("joy") }
        runCurrent()
        assertEquals(1, r.server.count("yut_react"), "시험 준비: 이모지가 안 갔다")
    }

    /** 먼저 누른 말 옮기기의 답이 늦는 동안에는 [돌아왔어요]를 앞뒤 어느 때 눌러도 다시 보내지 않고, 늦은 답은 그대로 판에 들어간다. */
    @Test
    fun comeBackLeavesALateMoveAlone() {
        for (moveFirst in listOf(false, true)) runTest {
            val r = awayRig("stale", "ok")
            r.server.respondWith("yut_move") { _, _ -> StubReply.Delayed(1.0, StubReply.Json(seatState("ok", away = true, seq = 9))) }
            val move = assertNotNull(r.store.actualTable?.legal?.firstOrNull(), "시험 준비: 둘 수가 없다")
            if (moveFirst) launch { r.store.choose(move) }
            runCurrent()
            val press = launch { r.store.comeBack() }
            advanceTimeBy(100)
            runCurrent()
            if (!moveFirst) launch { r.store.choose(move) }
            runCurrent()
            assertEquals(1, r.server.count("yut_move"), "시험 준비: 말이 안 갔다")
            press.join()
            assertTrue(r.store.isWorking, "말 옮기기의 답을 기다리는데 단추가 풀렸다")
            advanceTimeBy(5_000)
            assertEquals(1, r.server.count("yut_back"), "답이 늦는 말 옮기기를 밀어냈다(먼저 누름 $moveFirst)")
            assertEquals(9L, r.store.match?.seq, "늦은 답이 판에 안 들어갔다")
            assertFalse(r.store.isWorking)
        }
    }

    /**
     * 답이 1초 늦는 [late] 를 띄운 채 [leave] 로 떠난다 → 다음 화면의 단추가 바로 풀리고, 늦은 답은 새로 보낸 요청(3초)의 기다림을 풀지 않는다.
     */
    private fun leavingForgetsTheLateRequest(room: Boolean, late: suspend (YutStore) -> Unit, leave: suspend (YutStore) -> Unit) = runTest {
        val r = if (room) rig() else awayRig("ok")
        val forming = StubReply.Json(fixtureText(FIX, "create"))
        r.server.respondWith("yut_lobby") { _, _ -> StubReply.Json(fixtureText(FIX, "lobby")) }
        r.server.respondWith("yut_leave") { _, _ -> StubReply.Json("""{"status":"ok"}""") }
        r.server.respondWith("yut_move") { _, _ -> StubReply.Delayed(1.0, StubReply.Json("""{"status":"stale"}""")) }
        r.server.respondWith("yut_start") { _, _ -> StubReply.Delayed(1.0, StubReply.Json("""{"status":"stale"}""")) }
        r.server.respondWith("yut_create") { _, index -> if (room && index == 0) forming else StubReply.Delayed(3.0, forming) }
        if (room) r.store.createRoom(isPublic = false)
        val before = r.server.count("yut_create")
        launch { late(r.store) }
        runCurrent()
        assertEquals(1, r.server.count("yut_move") + r.server.count("yut_start"), "시험 준비: 늦는 요청이 안 갔다")
        assertTrue(r.store.isWorking)
        leave(r.store)
        assertFalse(r.store.isWorking, "떠났는데 앞 요청의 답을 기다리느라 단추가 잠겼다")
        launch { r.store.createRoom(isPublic = false) }
        runCurrent()
        assertEquals(before + 1, r.server.count("yut_create"), "시험 준비: 새 요청이 안 갔다")
        advanceTimeBy(1_500)
        runCurrent()
        assertTrue(r.store.isWorking, "앞 요청의 늦은 답이 새 요청의 기다림을 풀었다")
        advanceTimeBy(3_000)
        runCurrent()
        assertFalse(r.store.isWorking)
    }

    private val lateMove: suspend (YutStore) -> Unit = { it.choose(assertNotNull(it.actualTable?.legal?.firstOrNull(), "시험 준비: 둘 수가 없다")) }

    @Test
    fun signingOutForgetsTheLateRequest() = leavingForgetsTheLateRequest(room = false, late = lateMove) { it.reset() }

    @Test
    fun leavingTheMatchForgetsTheLateRequest() = leavingForgetsTheLateRequest(room = false, late = lateMove) {
        it.leaveMatch()
        it.backToLobby()
    }

    @Test
    fun leavingTheRoomForgetsTheLateRequest() = leavingForgetsTheLateRequest(room = true, late = { it.start() }) { it.leaveRoom() }

    // MARK: [나가기] — 내가 나온 판은 저절로 다시 열지 않는다

    /** 서버의 지금 판: 나간 뒤에도 끝날 때까지 로비가 진행 중으로 준다(운영 서버 yut_leave · yut_lobby 와 같다). */
    private class LeftMatch(var reason: String? = null, var finished: Boolean = false)

    private fun lobbyText(active: String?): String {
        val base = Json.parseToJsonElement(fixtureText(FIX, "lobby")).jsonObject
        val me = JsonObject(base.getValue("me").jsonObject + mapOf("active_match_id" to JsonPrimitive(active), "room" to JsonNull))
        return JsonObject(base + ("me" to me)).toString()
    }

    private fun TestScope.leaveRig(match: LeftMatch): Rig {
        val r = rig()
        fun now(status: String = "ok") = StubReply.Json(
            seatState(status, away = match.reason != null, reason = match.reason, match = if (match.finished) "finished" else "active"),
        )
        r.server.respondWith("yut_lobby") { _, _ -> StubReply.Json(lobbyText(MATCH.takeUnless { match.finished })) }
        r.server.respondWith("yut_state") { _, _ -> now() }
        r.server.respondWith("yut_leave") { _, _ -> match.reason = "leave"; now() }
        r.server.respondWith("yut_back") { _, _ -> match.reason = null; now() }
        r.store.isWindowVisible = true
        return r
    }

    private suspend fun TestScope.leave(r: Rig) {
        r.store.leaveMatch()
        r.store.backToLobby()
        settle()
    }

    private fun Rig.assertInLobby(button: Boolean, what: String) {
        assertEquals(YutScreen.lobby, store.screen, what)
        assertNull(store.match, what)
        assertEquals(if (button) MATCH else null, store.matchToReturn, "$what: 돌아가기")
        val other = decodeFixture(FIX, "state_move_mine", YutActionResponse.serializer()).state?.seats?.first { it.seatNo == 1L }?.user?.userId
        assertEquals(if (button) assertNotNull(other) else null, store.opponentToReturnTo?.userId, "$what: 상대")
    }

    @Test
    fun theMatchILeftNeverReopensByItself() = runTest {
        val r = leaveRig(LeftMatch())
        r.store.refreshLobby()
        assertEquals(YutScreen.playing, r.store.screen, "시험 준비: 나간 적 없는 판은 저절로 열려야 한다")
        assertNull(r.store.matchToReturn)
        leave(r)
        r.assertInLobby(button = true, what = "[나가기] 뒤")
        r.store.refreshLobby()
        r.store.refreshAll()
        r.store.handleSignal()
        settle()
        r.assertInLobby(button = true, what = "폴링 · 초인종 뒤")
        r.store.refreshState(MATCH)
        r.assertInLobby(button = true, what = "늦은 조회 뒤")
    }

    @Test
    fun aLateAnswerDoesNotReopenTheMatchILeft() = runTest {
        for (end in listOf("active", "finished")) {
            val r = leaveRig(LeftMatch())
            r.server.respondWith("yut_move") { _, _ -> StubReply.Delayed(2.0, StubReply.Json(seatState("ok", away = false, seq = 9, match = end))) }
            r.store.refreshLobby()
            r.store.isWindowVisible = false
            launch { r.store.choose(assertNotNull(r.store.actualTable?.legal?.firstOrNull(), "시험 준비: 둘 수가 없다")) }
            runCurrent()
            assertEquals(1, r.server.count("yut_move"), "시험 준비: 말이 안 갔다")
            leave(r)
            advanceTimeBy(3_000)
            settle()
            r.assertInLobby(button = true, what = "늦은 답($end) 뒤")
        }
    }

    @Test
    fun leavingWithoutAConnectionStillLeaves() = runTest {
        val r = leaveRig(LeftMatch())
        r.store.refreshLobby()
        r.server.respondWith("yut_leave") { _, _ -> StubReply.Offline }
        leave(r)
        r.assertInLobby(button = true, what = "답을 못 받은 [나가기] 뒤")
    }

    /** 방장은 판이 시작된 뒤 로비를 다시 읽지 않아 로비 답에 그 판이 없다 — 그래도, 끊긴 채 나가도, 나가는 순간 돌아가기가 선다. */
    @Test
    fun theWayBackShowsAtOnceEvenWhenTheLobbyIsOld() = runTest {
        for (offline in listOf(false, true)) {
            val match = LeftMatch()
            val r = leaveRig(match)
            r.server.respondWith("yut_lobby") { _, _ -> StubReply.Json(lobbyText(null)) }
            r.store.refreshLobby()
            r.store.refreshState(MATCH)
            assertEquals(YutScreen.playing, r.store.screen, "시험 준비: 판이 안 열렸다")
            r.server.respondWith("yut_lobby") { _, _ -> if (offline) StubReply.Offline else StubReply.Delayed(1.0, StubReply.Json(lobbyText(MATCH))) }
            if (offline) r.server.respondWith("yut_leave") { _, _ -> StubReply.Offline }
            r.store.leaveMatch()
            r.store.backToLobby()
            r.assertInLobby(button = true, what = "나간 순간(끊김 $offline)")
            advanceTimeBy(2_000)
            settle()
            r.assertInLobby(button = true, what = "2초 뒤(끊김 $offline)")
            r.server.respondWith("yut_lobby") { _, _ -> StubReply.Json(lobbyText(null)) }
            r.store.refreshLobby()
            r.assertInLobby(button = false, what = "새 로비 답에 그 판이 없는데(끊김 $offline)")
        }
    }

    @Test
    fun returningOpensTheMatchAndClearsAwayInOnePress() = runTest {
        val r = leaveRig(LeftMatch())
        r.store.refreshLobby()
        leave(r)
        r.store.returnToMatch()
        assertEquals(YutScreen.playing, r.store.screen)
        assertEquals(1, r.server.count("yut_back"))
        assertEquals(false, r.store.actualTable?.isAway(0), "돌아왔는데 [돌아왔어요]를 또 눌러야 한다")
        assertNull(r.store.matchToReturn)
        // 다시 나가도 똑같이 로비에 남는다.
        leave(r)
        r.assertInLobby(button = true, what = "두 번째 [나가기] 뒤")
    }

    @Test
    fun returningWithoutAConnectionKeepsTheButton() = runTest {
        val r = leaveRig(LeftMatch())
        r.store.refreshLobby()
        leave(r)
        r.server.respondWith("yut_back") { _, _ -> StubReply.Delayed(1.0, StubReply.Offline) }
        launch { r.store.returnToMatch() }
        runCurrent()
        r.assertInLobby(button = true, what = "답을 기다리는 동안")
        assertTrue(r.store.isWorking)
        r.store.returnToMatch() // 두 번 눌러도 한 번만 간다
        r.store.refreshLobby()
        advanceTimeBy(2_000)
        settle()
        assertEquals(1, r.server.count("yut_back"))
        r.assertInLobby(button = true, what = "연결 없이 돌아가기를 누른 뒤")
        assertFalse(r.store.isWorking)
    }

    /** 서버가 바쁘다고 해도(stale) 판은 열리고, 0.3초 뒤 한 번 더 보내 비움이 풀린다. */
    @Test
    fun returningWhileTheServerIsBusyStillOpens() = runTest {
        val match = LeftMatch()
        val r = leaveRig(match)
        r.store.refreshLobby()
        leave(r)
        r.server.respondWith("yut_back") { _, index ->
            StubReply.Json(if (index == 0) seatState("stale", away = true, reason = "leave") else seatState("ok", away = false))
        }
        r.store.returnToMatch()
        assertEquals(YutScreen.playing, r.store.screen)
        assertEquals(2, r.server.count("yut_back"))
        assertEquals(false, r.store.actualTable?.isAway(0))
    }

    @Test
    fun theWayBackDisappearsWhenTheMatchEnds() = runTest {
        val match = LeftMatch()
        val r = leaveRig(match)
        r.store.refreshLobby()
        leave(r)
        match.finished = true
        r.store.refreshLobby()
        r.assertInLobby(button = false, what = "판이 끝난 뒤")
        r.store.returnToMatch()
        assertEquals(0, r.server.count("yut_back"))
    }

    /** 앱을 껐다 켠 뒤: 내가 나온 판이면 로비와 돌아가기, 나온 적이 없으면(시간 초과 · 앱이 꺼짐) 전처럼 저절로 연다. */
    @Test
    fun afterARestartOnlyTheMatchILeftStaysClosed() = runTest {
        val left = leaveRig(LeftMatch(reason = "leave"))
        left.store.refreshLobby()
        left.assertInLobby(button = true, what = "나온 뒤 다시 켬")
        left.store.returnToMatch()
        assertEquals(YutScreen.playing, left.store.screen)
        for (reason in listOf(null, "timeouts")) {
            val r = leaveRig(LeftMatch(reason = reason))
            r.store.refreshLobby()
            assertEquals(YutScreen.playing, r.store.screen, "나온 적 없는 사람($reason)을 로비로 보냈다")
        }
    }

    @Test
    fun signingOutForgetsTheMatchILeft() = runTest {
        val match = LeftMatch()
        val r = leaveRig(match)
        r.store.refreshLobby()
        leave(r)
        r.store.reset()
        match.reason = null
        r.store.refreshLobby()
        assertEquals(YutScreen.playing, r.store.screen, "다음 로그인까지 앞의 [나가기]가 남았다")
    }
}
