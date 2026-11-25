// 계약: server-contract.md §3-9(`duel_quick_phrases()` · `*_ranking`) · §13-6 A(duel_quick_phrases 는 legacy 에서도 ok) · §13-6 G(순위 서명)
//       · 서버 초안 duel/server-drafts/20261127100551_g1_05b · 20261127100552_g1_05c · 맥 restructure/duel-1126 DuelQuickPhrases.swift · DuelRankScope.swift
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.games.ChessRankingResponse
import com.yehsung.aingcheck.core.wire.games.ChessWire
import com.yehsung.aingcheck.core.wire.games.CrossyDuelRankingResponse
import com.yehsung.aingcheck.core.wire.games.CrossyDuelWire
import com.yehsung.aingcheck.core.wire.games.DuelQuickPhrasesResponse
import com.yehsung.aingcheck.core.wire.games.DuelRankQuery
import com.yehsung.aingcheck.core.wire.games.DuelRankingRequest
import com.yehsung.aingcheck.core.wire.games.GomokuRankingResponse
import com.yehsung.aingcheck.core.wire.games.GomokuWire
import com.yehsung.aingcheck.core.wire.games.ReversiRankingResponse
import com.yehsung.aingcheck.core.wire.games.ReversiWire
import com.yehsung.aingcheck.core.wire.games.RummyRanking
import com.yehsung.aingcheck.core.wire.games.RummyWire
import com.yehsung.aingcheck.core.wire.games.TetrisRankingResponse
import com.yehsung.aingcheck.core.wire.games.TetrisWire
import kotlinx.serialization.DeserializationStrategy

// 대결 묶음(WP-05)의 새 RPC 몸통. 옛 함수(RpcGames.kt · RpcReversi.kt · RpcCrossyDuel.kt)는 그대로 두고 **새 파일에 더한다**(그 파일들은
// 다른 갈래가 고칠 수 있다). 경로 상수도 이 파일에 둔다.

/** 대결 묶음 RPC 경로. */
object DuelGroupRPCPaths {
    const val duelQuickPhrases = "/rest/v1/rpc/duel_quick_phrases"
}

/**
 * `duel_quick_phrases()` — 판 안 빠른 문구 목록(인자 없음 · 두 모드 같은 답). **함수가 없는 서버(404 · PGRST202)면 null** — 부르는 쪽이
 * 오목 여덟 문구로 대신하고 그 세션에서 다시 묻지 않는다. 그 밖 오류는 던진다(다음 계기에 다시 묻는다).
 */
suspend fun SupabaseWorkService.duelQuickPhrases(accessToken: String): DuelQuickPhrasesResponse? =
    groupLayerRPC(DuelGroupRPCPaths.duelQuickPhrases, groupLayerEmptyBody(), accessToken, DuelQuickPhrasesResponse.serializer())

// ---------------------------------------------------------------- 순위 범위(§13-6 G)

/**
 * 범위를 실은 순위 한 번 — `{p_protocol[, p_scope][, p_team_id]}`. legacy 질의([DuelRankQuery.isLegacy])면 본문이 지금과 글자까지 같다
 * (그래서 옛 함수와 같은 요청이다). 응답 모양은 두 모드 같다(§13-6 H — 서버가 칸을 더하지 않는다).
 */
suspend fun <T> SupabaseWorkService.duelScopedRanking(
    rpc: String,
    protocolVersion: Long,
    query: DuelRankQuery,
    accessToken: String,
    response: DeserializationStrategy<T>,
): T = duelRPC(rpc, encode(DuelRankingRequest.serializer(), DuelRankingRequest.of(protocolVersion, query)), accessToken, response)

suspend fun SupabaseWorkService.gomokuRanking(accessToken: String, query: DuelRankQuery): GomokuRankingResponse =
    if (query.isLegacy) gomokuRanking(accessToken)
    else duelScopedRanking("gomoku_ranking", GomokuWire.protocolVersion, query, accessToken, GomokuRankingResponse.serializer())

suspend fun SupabaseWorkService.chessRanking(accessToken: String, query: DuelRankQuery): ChessRankingResponse =
    if (query.isLegacy) chessRanking(accessToken)
    else duelScopedRanking("chess_ranking", ChessWire.protocolVersion, query, accessToken, ChessRankingResponse.serializer())

suspend fun SupabaseWorkService.tetrisRanking(accessToken: String, query: DuelRankQuery): TetrisRankingResponse =
    if (query.isLegacy) tetrisRanking(accessToken)
    else duelScopedRanking("tetris_ranking", TetrisWire.protocolVersion, query, accessToken, TetrisRankingResponse.serializer())

suspend fun SupabaseWorkService.reversiRanking(accessToken: String, query: DuelRankQuery): ReversiRankingResponse =
    if (query.isLegacy) reversiRanking(accessToken)
    else duelScopedRanking(ReversiWire.RPC.ranking.rawValue, ReversiWire.protocolVersion, query, accessToken, ReversiRankingResponse.serializer())

suspend fun SupabaseWorkService.crossyDuelRanking(accessToken: String, query: DuelRankQuery): CrossyDuelRankingResponse =
    if (query.isLegacy) crossyDuelRanking(accessToken)
    else duelScopedRanking(CrossyDuelWire.RPC.ranking, CrossyDuelWire.protocolVersion, query, accessToken, CrossyDuelRankingResponse.serializer())

suspend fun SupabaseWorkService.rummyRanking(accessToken: String, query: DuelRankQuery): RummyRanking =
    if (query.isLegacy) rummyRanking(accessToken)
    else duelScopedRanking(RummyWire.RPC.ranking, RummyWire.protocolVersion, query, accessToken, RummyRanking.serializer())
