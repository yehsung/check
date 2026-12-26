// 원본: Tests/checkTests/LightLobbyTests.swift @ 7c9847c97 — 가벼운 로비(`p_users` 거짓). 체스 · 테트리스 · 뒤집기 · 마작 · 큐브 · 윷이 같은 규칙을 지키는지 한 표로 잰다.
//  ① 허브가 읽는 로비는 가볍다. ② 화면이 닫힌 채 온 초인종 · 재접속 · 깨어남도 가볍고, 화면이 떠 있으면 전체다.
//  ③ 가벼운 답은 사람 목록 · 전적 · 공개 방을 덮지 않는다. 받은 초대 · 잔액은 새 값이다.
//  ④ 겹친 부름 중 하나라도 사람 목록을 원하면 뒤따르는 한 바퀴는 전체다. ⑤ 서버가 새 인자를 모르면(404) 옛 본문으로 한 번 더.
// 감지기는 하나다: 나간 본문의 `p_users`(거짓일 때만 싣는다).
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.net.chessLobby
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.session.context.SessionHost
import com.yehsung.aingcheck.core.stores.chess.ChessStore
import com.yehsung.aingcheck.core.stores.gomoku.DuelStubServer
import com.yehsung.aingcheck.core.stores.gomoku.FakeDuelHost
import com.yehsung.aingcheck.core.stores.gomoku.HAND_ME
import com.yehsung.aingcheck.core.stores.gomoku.StubReply
import com.yehsung.aingcheck.core.stores.gomoku.bool
import com.yehsung.aingcheck.core.stores.gomoku.contractClock
import com.yehsung.aingcheck.core.stores.gomoku.storeScope
import com.yehsung.aingcheck.core.stores.gomoku.str
import com.yehsung.aingcheck.core.stores.mahjong.MahjongStore
import com.yehsung.aingcheck.core.stores.mahjong.handleSignal
import com.yehsung.aingcheck.core.stores.mahjong.realtimeDidJoin
import com.yehsung.aingcheck.core.stores.mahjong.refreshLobby
import com.yehsung.aingcheck.core.stores.mahjong.refreshLobbyIfStale
import com.yehsung.aingcheck.core.stores.mahjong.systemDidWake
import com.yehsung.aingcheck.core.stores.reversi.ReversiStore
import com.yehsung.aingcheck.core.stores.rummy.RummyStore
import com.yehsung.aingcheck.core.stores.rummy.refreshLobby
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStore
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStoreHost
import com.yehsung.aingcheck.core.stores.yut.YutStore
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

private const val PEER = "00000000-0000-4000-8000-0000000000b2"
private const val INVITE = "00000000-0000-4000-8000-0000000000c3"
private const val OPEN_ROOM = "00000000-0000-4000-8000-0000000000d4"
private const val NOW_MS = 1_900_000_000_000

private const val PERSON =
    """{"id":"$PEER","user_id":"$PEER","display_name":"도토리","avatar_url":null,"character":null,"is_working":true,"in_match":false,"capable":true,"focus_mode":false}"""

private fun room(id: String) =
    """{"id":"$id","status":"forming","host":$PERSON,"stake":3,"is_public":true,"expires_at_ms":${NOW_MS + 600_000},"max_seats":4,"seats_max":2,"joined_count":1,"seats":[],"members":[]}"""

/** 여섯 로비가 읽는 키를 한 몸에 담았다(모르는 키는 각 디코더가 버린다). 가벼우면 서버처럼 목록은 빈 배열, 전적은 null 이다. */
private fun lobby(light: Boolean, invited: Boolean = false, ruby: Int = 100, incomingID: String? = null): String {
    fun full(json: String) = if (light) "null" else json
    val invite = if (invited) """{"match_id":"$INVITE","from":$PERSON,"stake":3,"expires_at_ms":${NOW_MS + 60_000}}""" else ""
    val record = """{"games":3,"wins":2,"losses":1,"draws":0,"firsts":2,"seconds":1,"thirds":0,"fourths":0,"avg_rank":1.5}"""
    val me = """{"ruby_balance":$ruby,"wins":${full("2")},"losses":${full("1")},"draws":${full("0")},"games":${full("3")},"record":${full(record)},""" +
        """"room":null,"active_match_id":null,"incoming":[$invite],"outgoing":null,"incoming_match_id":${incomingID?.let { "\"$it\"" }},"outgoing_match_id":null}"""
    return """{"status":"ok","server_now_ms":$NOW_MS,"stakes":[0,3,5,10],"ruby_balance":$ruby,"me":$me,"users":[${if (light) "" else PERSON}],"matches":[],""" +
        """"public_rooms":[${if (light) "" else room(OPEN_ROOM)}],"invites":[${if (invited) room(INVITE) else ""}]}"""
}

@OptIn(ExperimentalCoroutinesApi::class)
class LightLobbyTest {
    private enum class Game { chess, tetris, reversi, mahjong, rummy, yut }
    private enum class Signal { bell, joined, woke }

    private class TetrisHost(val base: FakeDuelHost) : TetrisDuelStoreHost, SessionHost by base {
        override var rubyBalance: Long? by base::rubyBalance
        override val appConfig: AppConfig get() = base.appConfig
    }

    /** 한 게임의 스토어와 흉내 서버. 가벼운 요청이면 서버처럼 가벼운 답을 준다. */
    private class Rig(
        scope: TestScope, val game: Game, delay: Double = 0.0, invited: Boolean = false, lightRuby: Int = 100, incomingID: String? = null,
        override: ((light: Boolean) -> StubReply?)? = null,
    ) {
        private val rpc = "${game.name}_lobby"
        val server = DuelStubServer(scope).respondWith(rpc) { body, _ ->
            val light = body.containsKey("p_users")
            val reply = override?.invoke(light) ?: StubReply.Json(lobby(light, invited && light, if (light) lightRuby else 100, incomingID))
            if (delay > 0) StubReply.Delayed(delay, reply) else reply
        }
        val host = FakeDuelHost(server.service { contractClock }, HAND_ME, AppConfig(duelsEnabled = true), clockNow = { contractClock })
        private val stores = scope.storeScope()
        val chess = ChessStore(stores, host).also { it.clock = { contractClock } }
        val tetris = TetrisDuelStore(TetrisHost(host), stores, clock = { contractClock })
        val reversi = ReversiStore(stores, host).also { it.clock = { contractClock } }
        val mahjong = MahjongStore(host, stores, clock = { contractClock }).also { it.timersEnabled = false }
        val rummy = RummyStore(stores, host).also { it.clock = { contractClock } }
        val yut = YutStore(host, stores, clock = { contractClock })

        /** 나간 로비마다 `p_users`(없으면 null = 전체 · 옛 본문). */
        val sent: List<Boolean?> get() = server.bodies(rpc).map { it.bool("p_users") }

        fun hub() = when (game) {
            Game.chess -> chess.refreshLobbyIfStale()
            Game.tetris -> tetris.refreshLobbyIfStale()
            Game.reversi -> reversi.refreshLobbyIfStale()
            Game.mahjong -> mahjong.refreshLobbyIfStale()
            Game.rummy -> rummy.refreshLobbyIfStale()
            Game.yut -> yut.refreshLobbyIfStale()
        }

        suspend fun refresh(users: Boolean = true) = when (game) {
            Game.chess -> chess.refreshLobby(users)
            Game.tetris -> tetris.refreshLobby(users)
            Game.reversi -> reversi.refreshLobby(users)
            Game.mahjong -> mahjong.refreshLobby(users)
            Game.rummy -> rummy.refreshLobby(users)
            Game.yut -> yut.refreshLobby(users)
        }

        fun signal(kind: Signal) = when (game) {
            Game.chess -> when (kind) { Signal.bell -> chess.handleSignal(); Signal.joined -> chess.realtimeDidJoin(); Signal.woke -> chess.systemDidWake() }
            Game.tetris -> when (kind) { Signal.bell -> tetris.handleSignal(); Signal.joined -> tetris.realtimeDidJoin(); Signal.woke -> tetris.systemDidWake() }
            Game.reversi -> when (kind) { Signal.bell -> reversi.handleSignal(); Signal.joined -> reversi.realtimeDidJoin(); Signal.woke -> reversi.systemDidWake() }
            Game.mahjong -> when (kind) { Signal.bell -> mahjong.handleSignal(); Signal.joined -> mahjong.realtimeDidJoin(); Signal.woke -> mahjong.systemDidWake() }
            Game.rummy -> when (kind) { Signal.bell -> rummy.handleSignal(); Signal.joined -> rummy.realtimeDidJoin(); Signal.woke -> rummy.systemDidWake() }
            Game.yut -> when (kind) { Signal.bell -> yut.handleSignal(); Signal.joined -> yut.realtimeDidJoin(); Signal.woke -> yut.systemDidWake() }
        }

        fun show() = when (game) {
            Game.chess -> chess.windowDidShow()
            Game.tetris -> tetris.windowDidShow()
            Game.reversi -> reversi.windowDidShow()
            Game.mahjong -> mahjong.windowDidShow()
            Game.rummy -> rummy.setWindowVisible(true)
            Game.yut -> yut.windowDidShow()
        }

        val people: Int
            get() = when (game) {
                Game.chess -> chess.users.size
                Game.tetris -> tetris.users.size
                Game.reversi -> reversi.users.size
                Game.mahjong -> mahjong.users.size
                Game.rummy -> rummy.lobby?.users?.size ?: 0
                Game.yut -> yut.lobby?.users?.size ?: 0
            }

        /** 이긴 판(마작은 1등). 전적을 모르면 null. */
        val wins: Long?
            get() = when (game) {
                Game.chess -> chess.record?.wins?.toLong()
                Game.tetris -> tetris.record?.wins?.toLong()
                Game.reversi -> reversi.record?.wins?.toLong()
                Game.mahjong -> mahjong.record?.firsts?.toLong()
                Game.rummy -> rummy.lobby?.me?.wins
                Game.yut -> yut.lobby?.me?.record?.wins?.toLong()
            }

        /** 공개 방 수(방이 없는 1:1 셋은 null). */
        val openRooms: Int?
            get() = when (game) {
                Game.chess, Game.tetris, Game.reversi -> null
                Game.mahjong -> mahjong.publicRooms.size
                Game.rummy -> rummy.lobby?.publicRooms?.size ?: 0
                Game.yut -> yut.lobby?.publicRooms?.size ?: 0
            }

        /** 받은 초대 수. 체스는 id 만 오고 판을 한 번 더 읽어야 서므로 null(따로 잰다). */
        val invites: Int?
            get() = when (game) {
                Game.chess -> null
                Game.tetris -> tetris.visibleIncomingInvites.size
                Game.reversi -> reversi.visibleIncomingInvites.size
                Game.mahjong -> mahjong.visibleInvites.size
                Game.rummy -> rummy.lobby?.invites?.size ?: 0
                Game.yut -> yut.visibleInvites.size
            }
    }

    private fun each(games: List<Game> = Game.entries, body: suspend TestScope.(Game) -> Unit) = games.forEach { game -> runTest { body(game) } }

    @Test
    fun hubReadsTheLightLobbyOnce() = each { game ->
        val rig = Rig(this, game)
        rig.hub()
        runCurrent()
        rig.hub()
        runCurrent()
        assertEquals(listOf<Boolean?>(false), rig.sent, "$game — 허브가 읽은 로비")
        rig.refresh()
        assertEquals(listOf(false, null), rig.sent, "$game — 전체 로비가 옛 본문이 아니다")
    }

    /** 카드의 전적을 아직 모를 때 허브가 고르는 문(체스 · 테트리스 · 뒤집기 · 큐브) — 가벼운 로비 바로 뒤라도 전체로 한 번 읽는다. */
    @Test
    fun hubMayAskForTheRecord() = each(listOf(Game.chess, Game.tetris, Game.reversi, Game.rummy)) { game ->
        val rig = Rig(this, game)
        rig.hub()
        runCurrent()
        repeat(2) {
            when (game) {
                Game.chess -> rig.chess.refreshLobbyIfStale(users = true)
                Game.tetris -> rig.tetris.refreshLobbyIfStale(users = true)
                Game.reversi -> rig.reversi.refreshLobbyIfStale(users = true)
                else -> rig.rummy.refreshLobbyIfStale(users = true)
            }
            runCurrent()
        }
        assertEquals(listOf(false, null), rig.sent, "$game")
        assertEquals(2L, rig.wins, "$game")
    }

    @Test
    fun signalsOutsideTheScreenAreLight() = Signal.entries.forEach { kind ->
        each { game ->
            val rig = Rig(this, game)
            rig.signal(kind)
            runCurrent()
            assertEquals(listOf<Boolean?>(false), rig.sent, "$game $kind")
        }
    }

    @Test
    fun signalsOnTheScreenAreFull() = Signal.entries.forEach { kind ->
        each { game ->
            val rig = Rig(this, game)
            rig.show()
            runCurrent()
            rig.refresh() // 마작은 화면이 뜰 때 스스로 읽지 않는다 — 여기서 맞춘다
            assertEquals(1, rig.people, "$game — 준비")
            val before = rig.sent.size
            rig.signal(kind)
            runCurrent()
            assertTrue(rig.sent.size > before, "$game $kind — 신호가 로비를 안 읽었다")
            assertTrue(rig.sent.all { it == null }, "$game $kind — 화면이 떠 있는데 가벼운 로비가 나갔다 ${rig.sent}")
        }
    }

    @Test
    fun lightAnswerKeepsPeopleRecordAndRooms() = each { game ->
        val rig = Rig(this, game, invited = true, lightRuby = 90)
        rig.refresh()
        assertEquals(1, rig.people, "$game")
        assertEquals(2L, rig.wins, "$game")
        assertEquals(0, rig.invites ?: 0, "$game")
        rig.refresh(users = false)
        assertEquals(listOf(null, false), rig.sent, "$game — 준비: 두 번째는 가벼운 로비")
        assertEquals(1, rig.people, "$game — 가벼운 답이 사람 목록을 지웠다")
        assertEquals(2L, rig.wins, "$game — 가벼운 답이 전적을 덮었다")
        assertEquals(1, rig.openRooms ?: 1, "$game — 가벼운 답이 공개 방을 지웠다")
        assertEquals(1, rig.invites ?: 1, "$game — 가벼운 답의 받은 초대가 안 섰다")
        if (game != Game.yut) assertEquals(90L, rig.host.rubyBalance, "$game — 가벼운 답의 잔액을 안 옮겼다")
    }

    /** 가벼운 로비만 받은 동안은 '사람 없음 · 0판'이 아니라 아직 모르는 것이다. */
    @Test
    fun lightAloneIsUnknownNotEmpty() = each { game ->
        fun known(rig: Rig): Boolean? = when (game) {
            Game.chess -> rig.chess.hasLoadedLobby
            Game.tetris -> rig.tetris.hasLoadedLobby
            Game.reversi -> rig.reversi.hasLoadedLobby
            Game.mahjong -> null
            Game.rummy -> rig.rummy.lobby?.users != null && rig.rummy.lobby?.publicRooms != null
            Game.yut -> rig.yut.lobby?.users != null && rig.yut.lobby?.publicRooms != null
        }
        val rig = Rig(this, game)
        rig.refresh(users = false)
        assertNull(rig.wins, "$game — 전적을 아는 척했다")
        assertFalse(known(rig) ?: false, "$game — 사람 목록을 받은 것으로 적었다")
        rig.refresh()
        assertEquals(2L, rig.wins, "$game")
        assertTrue(known(rig) ?: true, "$game")
    }

    @Test
    fun lightDoesNotTouchTheLoadFailure() = each(listOf(Game.chess, Game.tetris, Game.reversi, Game.rummy)) { game ->
        fun failed(rig: Rig) = when (game) {
            Game.chess -> rig.chess.lobbyLoadFailed
            Game.tetris -> rig.tetris.lobbyLoadFailed
            Game.reversi -> rig.reversi.lobbyLoadFailed
            else -> rig.rummy.lobbyLoadFailed
        }
        val broken = StubReply.Json("{}", 500)
        val light = Rig(this, game) { broken }
        light.refresh(users = false)
        assertFalse(failed(light), "$game — 안 보이는 가벼운 로비의 실패가 사람 목록 실패로 섰다")
        val mixed = Rig(this, game) { isLight -> if (isLight) null else broken }
        mixed.refresh()
        assertTrue(failed(mixed), "$game — 준비: 전체 로비가 실패했다")
        mixed.refresh(users = false)
        assertTrue(failed(mixed), "$game — 가벼운 로비 하나로 '못 불러왔어요'가 사라졌다")
    }

    /** 윷은 부름을 합치지 않는다(겹친 신호만 합친다) — 다섯만 잰다. */
    @Test
    fun mergedRoundIsFullWhenAnyoneWantsPeople() = listOf(true, false).forEach { wants ->
        each(Game.entries - Game.yut) { game ->
            val rig = Rig(this, game, delay = 0.3)
            backgroundScope.launch { rig.refresh(users = false) }
            runCurrent()
            assertEquals(1, rig.sent.size, "$game")
            backgroundScope.launch { rig.refresh(users = wants) }
            backgroundScope.launch { rig.refresh(users = false) }
            advanceTimeBy(1_000)
            runCurrent()
            assertEquals(listOf(false, if (wants) null else false), rig.sent, "$game — 합친 바퀴")
            assertEquals(if (wants) 1 else 0, rig.people, "$game")
        }
    }

    @Test
    fun openingTheScreenRightAfterALightLobbyLoadsPeople() = each(Game.entries - Game.mahjong) { game ->
        val rig = Rig(this, game)
        rig.refresh(users = false)
        rig.show()
        runCurrent()
        assertTrue(rig.sent.contains(null), "$game — 화면을 열었는데 전체 로비가 안 나갔다 ${rig.sent}")
        assertEquals(1, rig.people, "$game")
    }

    @Test
    fun serverWithoutTheFlagIsAskedOnceMore() = each { game ->
        val rig = Rig(this, game) { light -> if (light) StubReply.missingFunction("${game.name}_lobby") else StubReply.Json(lobby(light = false, invited = true)) }
        rig.hub()
        runCurrent()
        assertEquals(listOf(false, null), rig.sent, "$game")
        assertEquals(1, rig.invites ?: 1, "$game — 옛 서버의 답에서 초대를 못 세웠다")
    }

    @Test
    fun otherFailuresAreNotRetried() = listOf(500, 401).forEach { status ->
        runTest {
            val server = DuelStubServer(this).respondWith("chess_lobby") { _, _ -> StubReply.Json("{}", status) }
            assertFailsWith<Exception> { server.service { contractClock }.chessLobby("token", users = false) }
            assertEquals(1, server.count("chess_lobby"), "$status")
        }
    }

    @Test
    fun chessInviteStandsFromTheLightLobby() = runTest {
        val rig = Rig(this, Game.chess, incomingID = INVITE)
        rig.hub()
        runCurrent()
        assertEquals(listOf<Boolean?>(false), rig.sent.take(1))
        assertEquals(INVITE, rig.server.lastBody("chess_state").str("p_match_id")?.lowercase(), "가벼운 로비가 준 신청을 안 읽었다")
    }
}
