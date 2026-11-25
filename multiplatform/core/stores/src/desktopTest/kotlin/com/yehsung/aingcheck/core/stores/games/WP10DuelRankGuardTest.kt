// 계약: server-contract.md §3-9 `*_ranking(p_protocol, p_scope, p_team_id)` · §13-6 G · §13-6 H(배열 그대로 — global 은 내가 안 켰으면 빈 배열,
//       need_opt_in 은 클라가 내 스위치로) · §13-7(rank.duel.{group,global}) (g1) · followups 'WP-10 합친 뒤'(대결 [전체] 스위치 꺼짐 조회 ·
//       게임 여덟 스토어 범위 바뀜 늦은 응답 가드)
//
// 〔판 10 · WP-10 검토〕 대결 순위 8종(오목 · 체스 · 테트리스 · 큐브 · 뒤집기 · 길건너 · 알까기 · 마작)의 적재 두 규칙을 한 벌로 잰다.
//  ① [전체] 인데 내 대결 '전체 순위 공개'가 꺼졌다고 알면 묻지 않는다(서버는 빈 배열뿐) — legacy 질의 · 모르는 스위치는 지금처럼 묻는다.
//  ② 범위를 빨리 바꾼 사이 늦게 온 옛 범위 응답은 버린다 — '도는 중이면 버림' 가드가 새 범위의 조회를 삼켰으면 지금 범위로 한 번 더 묻는다.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.session.context.SessionHost
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiOnlineStore
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiServing
import com.yehsung.aingcheck.core.stores.chess.ChessStore
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelStore
import com.yehsung.aingcheck.core.stores.gomoku.DuelStubServer
import com.yehsung.aingcheck.core.stores.gomoku.FakeDuelHost
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStore
import com.yehsung.aingcheck.core.stores.gomoku.HAND_ME
import com.yehsung.aingcheck.core.stores.gomoku.StubReply
import com.yehsung.aingcheck.core.stores.gomoku.contractClock
import com.yehsung.aingcheck.core.stores.gomoku.storeScope
import com.yehsung.aingcheck.core.stores.mahjong.MahjongStore
import com.yehsung.aingcheck.core.stores.reversi.ReversiStore
import com.yehsung.aingcheck.core.stores.rummy.RummyStore
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStore
import com.yehsung.aingcheck.core.stores.tetris.TetrisDuelStoreHost
import com.yehsung.aingcheck.core.wire.games.AlkkagiCall
import com.yehsung.aingcheck.core.wire.games.AlkkagiResponse
import com.yehsung.aingcheck.core.wire.games.DuelRankQuery
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue
import com.yehsung.aingcheck.core.stores.chess.loadRanking as chessLoadRanking
import com.yehsung.aingcheck.core.stores.crossy.refreshRanking as crossyRefreshRanking
import com.yehsung.aingcheck.core.stores.gomoku.loadRanking as gomokuLoadRanking
import com.yehsung.aingcheck.core.stores.mahjong.refreshRanking as mahjongRefreshRanking
import com.yehsung.aingcheck.core.stores.reversi.refreshRanking as reversiRefreshRanking
import com.yehsung.aingcheck.core.stores.rummy.loadRanking as rummyLoadRanking
import com.yehsung.aingcheck.core.stores.tetris.loadRanking as tetrisLoadRanking

@OptIn(ExperimentalCoroutinesApi::class)
class WP10DuelRankGuardTest {
    /** 게임 하나의 손잡이 — 적재 · 받은 표의 표식(내 줄 wins, 마작은 games) · 나간 순위 호출 수 · 마지막 호출의 p_scope. */
    private class Subject(
        val name: String,
        val duelGroup: DuelGroupState,
        val load: suspend () -> Unit,
        val marker: () -> Long?,
        val calls: () -> Int,
        val lastScope: () -> String?,
    )

    /** 표식 하나를 실은 순위 응답(여덟 게임이 다 읽는 꼴 — 모르는 칸은 버린다). 표식은 내 줄의 승 수(마작은 판 수)다. */
    private fun board(marker: Long): String =
        """{"status":"ok","protocol":2,"server_now_ms":1800000000000,"rows":[],""" +
            """"me":{"rank":null,"wins":$marker,"losses":0,"draws":0,"points":$marker,"games":$marker}}"""

    /** 테트리스 호스트(세션 몫은 오목 시험 호스트를 빌린다). */
    private class TetrisHost(base: FakeDuelHost) : TetrisDuelStoreHost, SessionHost by base {
        override var rubyBalance: Long? = null
        override val appConfig: AppConfig = AppConfig(duelsEnabled = true)
    }

    /** 알까기 스텁 — 스크립트 순서대로 (늦춤 초, 표식) 를 돌려준다. */
    private class AlkStub(private val script: ArrayDeque<Pair<Double, Long>>, private val body: (Long) -> String) : AlkkagiServing {
        val calls = mutableListOf<AlkkagiCall>()
        override suspend fun call(call: AlkkagiCall): AlkkagiResponse {
            calls += call
            val (seconds, marker) = script.removeFirstOrNull() ?: error("각본 없음 ${call.rpcName}")
            if (seconds > 0) delay((seconds * 1000).toLong())
            return SwiftJson.decode(AlkkagiResponse.serializer(), body(marker))
        }
    }

    /** 여덟 게임을 같은 각본으로 세운다. [script] = 호출 차례대로 (응답 늦춤 초, 표식). */
    private fun TestScope.subjects(script: List<Pair<Double, Long>>): List<Subject> {
        fun replies(): Array<StubReply> = script.map { (seconds, marker) ->
            val reply = StubReply.Json(board(marker))
            if (seconds > 0) StubReply.Delayed(seconds, reply) else reply
        }.toTypedArray()
        fun scopeOf(server: DuelStubServer, rpc: String): String? = server.bodies(rpc).lastOrNull()?.get("p_scope")?.jsonPrimitive?.content
        fun host(server: DuelStubServer) = FakeDuelHost(server.service { contractClock }, HAND_ME, clockNow = { contractClock })
        val out = mutableListOf<Subject>()

        DuelStubServer(this).queue("gomoku_ranking", *replies()).let { s ->
            val store = GomokuStore(storeScope(), host(s)).also { it.spectatorFeaturesEnabled = true }
            out += Subject("오목", store.duelGroup, { store.gomokuLoadRanking() }, { store.ranking?.me?.wins }, { s.count("gomoku_ranking") }, { scopeOf(s, "gomoku_ranking") })
        }
        DuelStubServer(this).queue("chess_ranking", *replies()).let { s ->
            val store = ChessStore(storeScope(), host(s)).also { it.spectatorFeaturesEnabled = true }
            out += Subject("체스", store.duelGroup, { store.chessLoadRanking() }, { store.ranking?.me?.wins }, { s.count("chess_ranking") }, { scopeOf(s, "chess_ranking") })
        }
        DuelStubServer(this).queue("tetris_ranking", *replies()).let { s ->
            val store = TetrisDuelStore(TetrisHost(host(s)), storeScope(), clock = { contractClock }).also { it.rankingEnabled = true }
            out += Subject("테트리스", store.duelGroup, { store.tetrisLoadRanking() }, { store.ranking?.me?.wins?.toLong() }, { s.count("tetris_ranking") }, { scopeOf(s, "tetris_ranking") })
        }
        DuelStubServer(this).queue("rummy_ranking", *replies()).let { s ->
            val store = RummyStore(storeScope(), host(s)).also { it.rankingEnabled = true }
            out += Subject("큐브", store.duelGroup, { store.rummyLoadRanking() }, { store.ranking?.me?.wins }, { s.count("rummy_ranking") }, { scopeOf(s, "rummy_ranking") })
        }
        DuelStubServer(this).queue("reversi_ranking", *replies()).let { s ->
            val store = ReversiStore(storeScope(), host(s)).also { it.rankingEnabled = true }
            out += Subject("뒤집기", store.duelGroup, { store.reversiRefreshRanking() }, { store.ranking?.me?.wins?.toLong() }, { s.count("reversi_ranking") }, { scopeOf(s, "reversi_ranking") })
        }
        DuelStubServer(this).queue("crossy_duel_ranking", *replies()).let { s ->
            val store = CrossyDuelStore(host(s), storeScope(), clock = { contractClock }).also { it.rankingEnabled = true }
            out += Subject("길건너", store.duelGroup, { store.crossyRefreshRanking() }, { store.ranking?.me?.wins?.toLong() }, { s.count("crossy_duel_ranking") }, { scopeOf(s, "crossy_duel_ranking") })
        }
        DuelStubServer(this).queue("mahjong_ranking", *replies()).let { s ->
            val store = MahjongStore(host(s), storeScope(), clock = { contractClock }).also {
                it.timersEnabled = false
                it.rankingEnabled = true
            }
            out += Subject("마작", store.duelGroup, { store.mahjongRefreshRanking() }, { store.ranking?.me?.games?.toLong() }, { s.count("mahjong_ranking") }, { scopeOf(s, "mahjong_ranking") })
        }
        AlkStub(ArrayDeque(script), ::board).let { stub ->
            val store = AlkkagiOnlineStore(storeScope(), stub, clock = { contractClock }).also { it.rankingEnabled = true }
            out += Subject(
                "알까기", store.duelGroup, { store.refreshRanking() }, { store.ranking?.me?.wins?.toLong() },
                { stub.calls.count { it is AlkkagiCall.Ranking || it is AlkkagiCall.ScopedRanking } },
                { (stub.calls.lastOrNull() as? AlkkagiCall.ScopedRanking)?.scope },
            )
        }
        return out
    }

    // 없으면: [전체] 인데 '전체 순위 공개'를 안 켠 사람에게도 순위 8종이 서버를 두드린다(빈 배열뿐) — 60초 폴링마다 헛걸음 · 빈 표 문구가 켜기 안내와 겹친다.
    @Test
    fun globalScopeWithDuelSwitchKnownOffAsksNothing(): Unit = runTest {
        val subjects = subjects(listOf(0.0 to 3L, 0.0 to 4L))
        assertEquals(8, subjects.size)
        for (s in subjects) {
            var off = true
            s.duelGroup.globalRankOffKnown = { off }
            // legacy(서버 기본) 질의는 스위치와 무관하게 지금처럼 묻는다(판 9 그대로).
            s.load()
            advanceUntilIdle()
            assertEquals(1, s.calls(), "${s.name}: legacy 질의")
            assertFalse(s.duelGroup.rankNeedsOptIn, "${s.name}: legacy 질의는 켜기 안내가 아니다")
            assertTrue(s.duelGroup.setRankQuery(DuelRankQuery.global))
            assertTrue(s.duelGroup.rankNeedsOptIn, "${s.name}: 전체 + 꺼짐 = 켜기 안내")
            s.load()
            advanceUntilIdle()
            assertEquals(1, s.calls(), "${s.name}: 켜지 않았다고 알면 [전체] 를 묻지 않는다")
            assertEquals(3L, s.marker(), "${s.name}: 들고 있던 표는 그대로(화면은 안내만 그린다)")
            // 켰다(설정 · 안내 [켜기]) — 이제 전체로 묻는다.
            off = false
            s.load()
            advanceUntilIdle()
            assertEquals(2, s.calls(), "${s.name}: 켠 뒤에는 묻는다")
            assertEquals("global", s.lastScope(), s.name)
            assertEquals(4L, s.marker(), s.name)
        }
    }

    // 없으면: [내 그룹] 조회가 떠 있는 사이 [전체] 를 고르면(① 도는 중 가드가 새 조회를 삼키고) 늦게 온 그룹 표가 [전체] 칸 아래 꽂혀 다음 60초 폴링까지
    //         남는다 · 가드가 없는 마작은 늦게 온 옛 범위 표가 새 범위 표를 덮는다.
    @Test
    fun lateResponseForTheOldScopeIsDroppedAndTheCurrentScopeIsAsked(): Unit = runTest {
        // 첫 조회(내 그룹)는 2초 늦게 '7승' 표, 둘째 조회(전체)는 1초 늦게 '1승' 표.
        for (s in subjects(listOf(2.0 to 7L, 1.0 to 1L))) {
            val work = storeScope()
            assertTrue(s.duelGroup.setRankQuery(DuelRankQuery.group()))
            work.launch { s.load() }
            runCurrent()
            assertEquals(1, s.calls(), "${s.name}: 내 그룹 조회가 떴다")
            assertEquals("group", s.lastScope(), s.name)
            // 범위 칸이 [전체] 로 바꾸고 다시 읽기를 부른다(도는 중이면 버려지는 게임이 대부분 — 마작은 따로 나간다).
            assertTrue(s.duelGroup.setRankQuery(DuelRankQuery.global))
            work.launch { s.load() }
            runCurrent()
            advanceTimeBy(2_500)
            runCurrent()
            assertNotEquals(7L, s.marker(), "${s.name}: 옛 범위(내 그룹) 응답이 [전체] 칸 아래 꽂혔다")
            advanceUntilIdle()
            assertEquals(1L, s.marker(), "${s.name}: 지금 범위(전체) 표")
            assertEquals(2, s.calls(), "${s.name}: 지금 범위로 꼭 한 번 더")
            assertEquals("global", s.lastScope(), s.name)
        }
    }

    // 없으면: 범위를 갔다가 곧바로 되돌린 경우(그룹 → 전체 → 그룹)에도 떠 있던 그룹 조회를 버리고 한 번 더 묻거나, 반대로 그 응답을 못 쓴다.
    @Test
    fun scopeFlippedBackBeforeTheAnswerKeepsThatAnswer(): Unit = runTest {
        for (s in subjects(listOf(1.0 to 5L, 0.0 to 6L))) {
            if (s.name == "마작") continue // 마작은 도는 중 가드가 없어 다시 읽기가 따로 나간다(위 시험이 잰다).
            assertTrue(s.duelGroup.setRankQuery(DuelRankQuery.group()))
            storeScope().launch { s.load() }
            runCurrent()
            assertTrue(s.duelGroup.setRankQuery(DuelRankQuery.global))
            assertTrue(s.duelGroup.setRankQuery(DuelRankQuery.group()))
            advanceUntilIdle()
            assertEquals(5L, s.marker(), "${s.name}: 질의가 다시 같아졌으니 그 응답이 지금 범위 표다")
            assertEquals(1, s.calls(), "${s.name}: 다시 묻지 않는다")
        }
    }

    // 없으면: 조립이 스위치를 잇지 않은 자리(Windows · 시험)에서 [전체] 가 영영 안 나간다.
    @Test
    fun unknownSwitchStillAsks(): Unit = runTest {
        val g = DuelGroupState()
        assertTrue(g.setRankQuery(DuelRankQuery.global))
        assertFalse(g.rankNeedsOptIn, "스위치를 모르면 지어내지 않는다")
        g.globalRankOffKnown = { false }
        assertFalse(g.rankNeedsOptIn)
        g.globalRankOffKnown = { true }
        assertTrue(g.rankNeedsOptIn)
        assertTrue(g.isCurrentRankQuery(DuelRankQuery.global))
        assertFalse(g.isCurrentRankQuery(DuelRankQuery.group()))
        g.reset()
        assertFalse(g.rankNeedsOptIn, "reset 은 legacy 질의로 — 안내 없음")
    }
}
