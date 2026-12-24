// 원본: Tests/CheckMobileKitTests/V1032RematchTests.swift @ f3c16f68b
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.session.context.SessionHost
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiNoticeText
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiOnlineStore
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiServing
import com.yehsung.aingcheck.core.stores.chess.ChessMatchOutcome
import com.yehsung.aingcheck.core.stores.chess.ChessMatchState
import com.yehsung.aingcheck.core.stores.chess.ChessServerClock
import com.yehsung.aingcheck.core.stores.chess.ChessStake
import com.yehsung.aingcheck.core.stores.chess.ChessStore
import com.yehsung.aingcheck.core.stores.chess.ChessUser
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelInvite
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelMatchState
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelStake
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelStore
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelUser
import com.yehsung.aingcheck.core.stores.gomoku.DuelStubServer
import com.yehsung.aingcheck.core.stores.gomoku.FakeDuelHost
import com.yehsung.aingcheck.core.stores.gomoku.StubReply
import com.yehsung.aingcheck.core.stores.gomoku.decodeFixture
import com.yehsung.aingcheck.core.stores.gomoku.settle
import com.yehsung.aingcheck.core.stores.gomoku.storeScope
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelMatch
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelStore
import com.yehsung.aingcheck.core.stores.reversi.ReversiMatchState
import com.yehsung.aingcheck.core.wire.games.ReversiMatchStatus
import com.yehsung.aingcheck.core.stores.reversi.ReversiStake
import com.yehsung.aingcheck.core.stores.reversi.ReversiStore
import com.yehsung.aingcheck.core.stores.reversi.ReversiUser
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelMatch
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelStore
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelMatchState
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelOpponentBoard
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStore
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStoreHost
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelUser
import com.yehsung.aingcheck.core.stores.tug.TugMatch
import com.yehsung.aingcheck.core.stores.tug.TugStore
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.games.AlkkagiCall
import com.yehsung.aingcheck.core.wire.games.AlkkagiRPCStatus
import com.yehsung.aingcheck.core.wire.games.AlkkagiResponse
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.longOrNull
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

private const val ME = "00000000-0000-4000-8000-0000000000a1"
private const val PEER = "00000000-0000-4000-8000-0000000000b2"
private const val OTHER = "00000000-0000-4000-8000-0000000000ff"
private const val MATCH = "aaaaaaaa-0000-4000-8000-0000000000c3"
private const val INVITE = "aaaaaaaa-0000-4000-8000-0000000000d4"
private const val NAME = "구름빵"

/** 〔판 22 · 대표 #d_TmoiTK7DxlUL〕 [다시 신청]의 규칙(사람 번호와 이름은 지어낸 값). */
class DuelRematchRulesTest {
    private val offer = DuelRematchOffer(PEER, NAME, 5)
    private fun invite(id: String, peer: String = PEER, stake: Long = 5, remaining: Double? = 47.2) = DuelRematchInvite(id, peer, NAME, stake, remaining)

    @Test
    fun aWaitingInviteFromTheSamePersonIsAcceptedInsteadOfSendingASecondOne() {
        assertEquals(DuelRematchStep.Send, DuelRematchRules.step(offer, emptyList()))
        assertEquals(DuelRematchStep.Accept("i1"), DuelRematchRules.step(offer, listOf(invite("i1"))))
        assertEquals(DuelRematchStep.Accept("i1"), DuelRematchRules.step(offer, listOf(invite("i1", peer = PEER.uppercase()))))
        assertEquals(DuelRematchStep.ShowInvite("i1"), DuelRematchRules.step(offer, listOf(invite("i1", stake = 10))), "판돈이 다르면 보내지도 받지도 않는다")
        assertEquals(DuelRematchStep.Accept("i2"), DuelRematchRules.step(offer, listOf(invite("i1", stake = 10), invite("i2"))))
        assertEquals(DuelRematchStep.Send, DuelRematchRules.step(offer, listOf(invite("i1", peer = OTHER))), "남의 신청은 안 본다")
    }

    @Test
    fun words() {
        assertEquals("같은 판돈으로 다시 신청", DuelRematchRules.title(3))
        assertEquals("다시 신청", DuelRematchRules.title(0))
        assertEquals("구름빵님이 다시 하자고 해요 · 판돈 5 · 48초", DuelRematchRules.inviteLine(invite("i1"), PEER))
        assertEquals("구름빵님이 다시 하자고 해요", DuelRematchRules.inviteLine(invite("i1", stake = 0, remaining = null), PEER))
        assertEquals("구름빵님이 신청했어요 · 0초", DuelRematchRules.inviteLine(invite("i1", stake = 0, remaining = -3.0), "other"))
        val other = invite("i0", peer = OTHER)
        assertEquals("i1", DuelRematchRules.shownInvite(listOf(other, invite("i1")), PEER)?.id, "방금 둔 상대의 신청이 먼저")
        assertEquals("i0", DuelRematchRules.shownInvite(listOf(other), PEER)?.id)
        assertNull(DuelRematchRules.shownInvite(emptyList(), PEER))
    }

    @Test
    fun theLockLastsOneSecondFromTheMomentTheMatchEnded() {
        val lock = DuelResultLock()
        var now = 100.0
        lock.uptime = { now }
        assertTrue(lock.millisLeft > 0)
        lock.note("m1", isFinished = false)
        assertTrue(lock.millisLeft > 0)
        lock.note("m1", isFinished = true)
        now = 100.9
        assertTrue(lock.millisLeft in 1..101)
        lock.note("m1", isFinished = true)
        now = 101.0
        assertEquals(0, lock.millisLeft, "같은 끝난 판을 다시 받아도 잠금이 안 늘어난다")
        lock.note("m2", isFinished = false)
        assertTrue(lock.millisLeft > 0, "새 판이면 다시 잠긴다")
        lock.notePlayedElsewhere("m2")
        assertTrue(lock.wasPlayedElsewhere("m2") && !lock.wasPlayedElsewhere("m1"))
        lock.note("m2", isFinished = true)
        assertTrue(lock.wasPlayedElsewhere("m2"), "끝나며 깃발이 내려가자 다른 기기의 판이라는 것을 잊었다")
        lock.note("m3", isFinished = false, elsewhere = true)
        assertTrue(lock.wasPlayedElsewhere("m3"))
        lock.note("m3", isFinished = false)
        assertFalse(lock.wasPlayedElsewhere("m3"), "이 기기가 이어받아 둔 판인데 다른 기기의 판으로 남았다")
    }
}

/** 게임마다 같은 상대 · **그 판의 판돈**으로 한 번만 나간다(내가 마지막에 고른 판돈은 10 — 그 값이 나가면 빨갛다). */
@OptIn(ExperimentalCoroutinesApi::class)
class DuelRematchStoresTest {
    private var wall = SwiftDate(1_800_000_000.0)

    private fun TestScope.host(server: DuelStubServer) = FakeDuelHost(server.service { wall }, ME, AppConfig(duelsEnabled = true)) { wall }

    /** 끝난 판을 세우고 → 1초 안 누름은 버림 → 1초 뒤 두 번 눌러도 신청 하나(상대 · 판돈). */
    private suspend fun TestScope.press(duel: DuelRematching, server: DuelStubServer, rpc: String, uptime: (() -> Double) -> Unit, finish: () -> Unit) {
        var now = 50.0
        uptime { now }
        finish()
        assertEquals(DuelRematchOffer(PEER, NAME, 5), duel.rematchOffer)
        now = 50.5
        assertNull(duel.requestRematch(), "1초 안 누름이 신청이 됐다")
        settle()
        assertEquals(0, server.count(rpc))
        now = 51.1
        backgroundScope.launch { duel.requestRematch() }
        backgroundScope.launch { duel.requestRematch() }
        settle()
        assertEquals(1, server.count(rpc), "신청이 한 번이 아니다")
        val body = server.lastBody(rpc)
        assertEquals(PEER, (body["p_opponent"] as? JsonPrimitive)?.contentOrNull?.lowercase(), "$body")
        assertEquals(5L, (body["p_stake"] as? JsonPrimitive)?.longOrNull, "그 판의 판돈이 아니다: $body")
        assertNull(duel.finishedMatchID, "끝난 판이 접히지 않았다")
    }

    @Test
    fun chess() = runTest {
        val server = DuelStubServer(this).queue(
            "chess_challenge", StubReply.Json("""{"status":"ok","match_id":"$INVITE","server_now_ms":1800000000000,"invite_expires_ms":1800000060000}"""),
        )
        val store = ChessStore(storeScope(), host(server))
        store.selectedStake = ChessStake.ten
        press(store.rematching(), server, "chess_challenge", { store.resultLock.uptime = it }) {
            store.match = ChessMatchState(
                MATCH, 5, com.yehsung.aingcheck.core.rules.chess.ChessColor.white, ChessUser(PEER, NAME, null, null, false, true, false), "", null, 3, null, null,
                emptyList(), ChessServerClock.initial, false, emptyList(), true, ChessMatchOutcome.won, null, null, null, false,
            )
        }
        assertEquals(NAME, assertNotNull(store.outgoing).peer.displayName, "사람 목록이 비면 보낸 신청 줄의 이름이 빈다")
        assertEquals(5, store.outgoing?.stake)
    }

    @Test
    fun reversi() = runTest {
        val server = DuelStubServer(this)
        val store = ReversiStore(storeScope(), host(server))
        store.selectedStake = ReversiStake.ten
        fun state(ai: Boolean) = ReversiMatchState(
            id = if (ai) "ai-test" else MATCH, isAI = ai, status = ReversiMatchStatus.finished, stake = if (ai) 0 else 5,
            myColor = com.yehsung.aingcheck.core.wire.games.ReversiColor.black, opponent = if (ai) ReversiUser.reversiAI else ReversiUser(id = PEER, displayName = NAME), turn = null,
        )
        store.match = state(ai = true)
        assertNull(store.rematching().rematchOffer, "컴퓨터 상대 판에는 없다")
        press(store.rematching(), server, "reversi_challenge", { store.resultLock.uptime = it }) { store.match = state(ai = false) }
    }

    private fun crossyMatch(id: String, finished: Boolean = true) = CrossyDuelMatchState(id = id, stake = 5, opponent = CrossyDuelUser(id = PEER, displayName = NAME), isFinished = finished)

    @Test
    fun crossyHasNoButtonAfterAMatchPlayedOnAnotherDevice() = runTest {
        val server = DuelStubServer(this)
        val store = CrossyDuelStore(host(server), storeScope(), clock = { wall })
        store.selectedStake = CrossyDuelStake.ten
        // 이 기기가 처음 본 순간부터 다른 기기의 판 — 깃발이 판보다 **먼저** 선다(applyState 의 차례 그대로).
        store.playingElsewhere = true
        store.match = crossyMatch(INVITE, finished = false)
        store.playingElsewhere = false
        store.match = crossyMatch(INVITE)
        assertNull(store.rematching().rematchOffer, "다른 기기에서 둔 판에 [다시 신청]이 섰다")
        // 다른 기기에서 두다가 이 기기가 이어받아 끝낸 판에는 선다.
        store.playingElsewhere = true
        store.match = crossyMatch(OTHER, finished = false)
        store.playingElsewhere = false
        store.match = crossyMatch(OTHER, finished = false).copy(stake = 4)
        store.match = crossyMatch(OTHER)
        assertNotNull(store.rematching().rematchOffer, "이어받아 둔 판에 [다시 신청]이 없다")
        store.match = null
        press(store.rematching(), server, "crossy_duel_challenge", { store.resultLock.uptime = it }) { store.match = crossyMatch(MATCH) }
    }

    /** 와 있는 같은 신청이면 새로 보내지 않고 받는다(둘이 함께 눌러도 판은 하나). 판돈이 다르면 아무것도 안 보낸다. */
    @Test
    fun crossyAcceptsTheWaitingInvite() = runTest {
        for ((stake, accepts) in listOf(5 to 1, 10 to 0)) {
            val server = DuelStubServer(this)
            val store = CrossyDuelStore(host(server), storeScope(), clock = { wall })
            var now = 50.0
            store.resultLock.uptime = { now }
            store.match = crossyMatch(MATCH)
            store.incoming = listOf(CrossyDuelInvite(INVITE, CrossyDuelUser(id = PEER, displayName = NAME), stake, wall.addingTimeInterval(40.0)))
            now = 52.0
            store.rematching().requestRematch()
            settle()
            assertEquals(accepts, server.count("crossy_duel_respond"), "판돈 $stake")
            assertEquals(0, server.count("crossy_duel_challenge"), "와 있는 신청이 있는데 또 보냈다(판돈 $stake)")
        }
    }

    /** 테트리스 호스트(세션 몫은 오목 시험 호스트를 빌린다). */
    private class TetrisHost(base: FakeDuelHost) : TetrisDuelStoreHost, SessionHost by base {
        override var rubyBalance: Long? = 100
        override val appConfig: AppConfig = AppConfig(duelsEnabled = true)
    }

    @Test
    fun tetris() = runTest {
        val server = DuelStubServer(this)
        val store = TetrisDuelStore(TetrisHost(host(server)), storeScope(), clock = { wall })
        press(store.rematching(), server, "tetris_challenge", { store.resultLock.uptime = it }) {
            store.match = TetrisDuelMatchState(
                MATCH, 5, 7, TetrisDuelUser(PEER, NAME, null, null, false, true, false), null, null, null, null, true, TetrisDuelOpponentBoard.empty, true, null, null, null, null,
            )
        }
    }

    @Test
    fun tugHasNoButtonForPracticeOtherDeviceOrBlockedPeople() = runTest {
        val server = DuelStubServer(this)
        val store = TugStore(host(server), storeScope(), clock = { wall })
        store.makeFrameChannel = { null }
        store.selectedStake = 10
        val done = TugMatch(id = MATCH, stake = 5, opponentID = PEER, opponentName = NAME, isFinished = true)
        store.match = done.copy(isPractice = true)
        assertNull(store.rematching().rematchOffer)
        store.match = done.copy(otherDevice = true)
        assertNull(store.rematching().rematchOffer)
        store.match = done
        store.hiddenPeerIDs = setOf(PEER)
        assertNull(store.rematching().rematchOffer)
        store.hiddenPeerIDs = emptySet()
        store.match = null
        press(store.rematching(), server, "tug_challenge", { store.resultLock.uptime = it }) { store.match = done }
    }

    @Test
    fun hill() = runTest {
        val server = DuelStubServer(this)
        val store = HillDuelStore(host(server), storeScope(), clock = { wall })
        store.selectedStake = 10
        val done = HillDuelMatch(id = MATCH, stake = 5, opponentID = PEER, opponentName = NAME, isFinished = true)
        store.match = done
        assertNull(store.rematching().rematchOffer, "닫힌 게임에는 없다")
        store.match = null
        store.doorOpen = true
        press(store.rematching(), server, "hill_duel_challenge", { store.resultLock.uptime = it }) { store.match = done }
    }

    /** 있던 단추의 고장: 상대의 신청을 받아서 둔 판 뒤에는 내가 고른 판돈이 없거나 예전 값이다(그 값이 나갔다). */
    @Test
    fun tankSendsTheFinishedMatchStake() = runTest {
        val server = DuelStubServer(this)
        val store = TankDuelStore(host(server), storeScope(), clock = { wall })
        store.selectedStake = 10
        press(store.rematching(), server, "tank_duel_challenge", { store.uptime = it }) {
            store.match = TankDuelMatch(id = MATCH, stake = 5, opponentID = PEER, opponentName = NAME, isFinished = true)
            store.markResult()
        }
    }

    private class AlkkagiStub(val leave: AlkkagiResponse?, val lobby: AlkkagiResponse? = null) : AlkkagiServing {
        val calls = mutableListOf<AlkkagiCall>()
        override suspend fun call(call: AlkkagiCall): AlkkagiResponse {
            calls += call
            return leave?.takeIf { call is AlkkagiCall.Leave } ?: lobby?.takeIf { call is AlkkagiCall.Lobby } ?: throw IllegalStateException("각본 없음 ${call.rpcName}")
        }
        fun count(rpc: String) = calls.count { it.rpcName == rpc }
    }

    /** 알까기는 끝난 판을 먼저 나간다 — 나가지 못하면 신청하지 않고 결과 화면에 남는다. */
    @Test
    fun alkkagiLeavesFirst() = runTest {
        val finished = assertNotNull(decodeFixture("Tests/checkTests/Fixtures/alkkagi-rpc", "alkkagi_state__finished_resign_loss", AlkkagiResponse.serializer()).state)
        val stub = AlkkagiStub(leave = null)
        val store = AlkkagiOnlineStore(storeScope(), stub, clock = { wall }).also { it.outsidePollStepSeconds = 3_600.0 }
        var now = 50.0
        store.resultLock.uptime = { now }
        store.state = finished
        val duel = store.rematching()
        assertEquals(finished.stake, assertNotNull(duel.rematchOffer).stake)
        assertNull(duel.requestRematch(), "1초 안 누름이 신청이 됐다")
        now = 52.0
        duel.requestRematch()
        settle()
        assertEquals(1, stub.count("alkkagi_leave"))
        assertEquals(0, stub.count("alkkagi_challenge"), "나가지 못했는데 신청이 나갔다")
        assertNotNull(store.state)
        assertFalse(store.isBusy)
    }

    /** 나가 보니 상대가 못 받는 사람이면 신청 없이 까닭 한 줄을 남긴다(스토어의 신청 문은 말없이 돌아선다). */
    @Test
    fun alkkagiSaysWhyWhenTheOpponentCannotBeChallenged() = runTest {
        val finished = assertNotNull(decodeFixture("Tests/checkTests/Fixtures/alkkagi-rpc", "alkkagi_state__finished_resign_loss", AlkkagiResponse.serializer()).state)
        val probe = AlkkagiOnlineStore(storeScope(), AlkkagiStub(leave = null), clock = { wall }).also { it.state = finished }
        val peer = assertNotNull(probe.rematching().rematchOffer).opponentID
        for ((flags, why) in listOf(
            """"in_match":true,"capable":true,"focus_mode":false""" to AlkkagiRPCStatus.targetBusy,
            """"in_match":false,"capable":true,"focus_mode":true""" to AlkkagiRPCStatus.targetFocused,
            """"in_match":false,"capable":false,"focus_mode":false""" to AlkkagiRPCStatus.targetOutdated,
        )) {
            val head = """"status":"ok","protocol":2,"server_now_ms":1800000000000,"me":{"id":"$ME","display_name":"나","busy":false},"state":null"""
            val user = """{"id":"$peer","display_name":"$NAME","avatar_url":null,"character_id":"aing","is_working":true,$flags}"""
            fun reply(json: String) = SwiftJson.decode(AlkkagiResponse.serializer(), json)
            val stub = AlkkagiStub(reply("{$head}"), reply("""{$head,"users":[$user],"incoming":[],"outgoing":null}"""))
            val store = AlkkagiOnlineStore(storeScope(), stub, clock = { wall }).also { it.outsidePollStepSeconds = 3_600.0 }
            var now = 50.0
            store.resultLock.uptime = { now }
            store.state = finished
            now = 52.0
            store.rematching().requestRematch()
            settle()
            assertNull(store.state, "전제: 판을 나갔다")
            assertEquals(1, store.users.size, "전제: 로비를 다시 읽었다")
            assertEquals(0, stub.count("alkkagi_challenge"))
            assertEquals(AlkkagiNoticeText.challenge(why), store.notice, "신청이 안 나갔는데 까닭이 없다")
        }
    }
}
