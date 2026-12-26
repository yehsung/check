// 원본: Sources/CheckCore/YutWire.swift(호출 열셋) @ 9c3e0f9f(feat/aing-yut — 아잉 윷놀이 1:1) — Android
//
// 몸통은 공용 [SupabaseWorkService.duelRPC] 하나다. 교착 재시도는 쓰기 · 판정을 돌리는 조회에 켜고, 로비 · 순위는 끈다(다음 계기가 다시 읽는다)
// — 맥 `YutWire.RPC.retriesDeadlockOnce` 와 같은 표.
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.games.YutActionResponse
import com.yehsung.aingcheck.core.wire.games.YutCreateRequest
import com.yehsung.aingcheck.core.wire.games.YutInviteRequest
import com.yehsung.aingcheck.core.wire.games.YutLobbyResponse
import com.yehsung.aingcheck.core.wire.games.YutMatchRequest
import com.yehsung.aingcheck.core.wire.games.YutMoveRequest
import com.yehsung.aingcheck.core.wire.games.YutProtocolRequest
import com.yehsung.aingcheck.core.wire.games.YutRankingRequest
import com.yehsung.aingcheck.core.wire.games.YutRankingResponse
import com.yehsung.aingcheck.core.wire.games.YutReactRequest
import com.yehsung.aingcheck.core.wire.games.YutStateRequest
import com.yehsung.aingcheck.core.wire.games.YutThrowRequest
import com.yehsung.aingcheck.core.wire.games.YutWire

private suspend fun SupabaseWorkService.yutMatchCall(rpc: String, accessToken: String, matchID: String): YutActionResponse =
    duelRPC(rpc, encode(YutMatchRequest.serializer(), YutMatchRequest(pMatchId = matchID)), accessToken, YutActionResponse.serializer(),
        YutWire.RPC.retriesDeadlockOnce(rpc))

suspend fun SupabaseWorkService.yutLobby(accessToken: String, users: Boolean = true): YutLobbyResponse =
    duelLobbyRPC(YutWire.RPC.lobby, YutWire.protocolVersion, encode(YutProtocolRequest.serializer(), YutProtocolRequest()), users, accessToken, YutLobbyResponse.serializer(),
        YutWire.RPC.retriesDeadlockOnce(YutWire.RPC.lobby))

suspend fun SupabaseWorkService.yutCreate(accessToken: String, isPublic: Boolean): YutActionResponse =
    duelRPC(YutWire.RPC.create, encode(YutCreateRequest.serializer(), YutCreateRequest(pPublic = isPublic)), accessToken,
        YutActionResponse.serializer(), YutWire.RPC.retriesDeadlockOnce(YutWire.RPC.create))

suspend fun SupabaseWorkService.yutInvite(accessToken: String, matchID: String, userID: String): YutActionResponse =
    duelRPC(YutWire.RPC.invite, encode(YutInviteRequest.serializer(), YutInviteRequest(pMatchId = matchID, pUserId = userID)), accessToken,
        YutActionResponse.serializer(), YutWire.RPC.retriesDeadlockOnce(YutWire.RPC.invite))

suspend fun SupabaseWorkService.yutJoin(accessToken: String, matchID: String): YutActionResponse = yutMatchCall(YutWire.RPC.join, accessToken, matchID)

suspend fun SupabaseWorkService.yutDecline(accessToken: String, matchID: String): YutActionResponse =
    yutMatchCall(YutWire.RPC.decline, accessToken, matchID)

/** forming 이면 방에서 나가기(방장이면 방 닫기) · active 면 **자리 비움**(Y-15, 기권 아님). */
suspend fun SupabaseWorkService.yutLeave(accessToken: String, matchID: String): YutActionResponse = yutMatchCall(YutWire.RPC.leave, accessToken, matchID)

suspend fun SupabaseWorkService.yutStart(accessToken: String, matchID: String): YutActionResponse = yutMatchCall(YutWire.RPC.start, accessToken, matchID)

/** 상태(멤버 · 자리 주인 전용). 마감이 지났으면 서버가 따라잡기로 판을 민다. */
suspend fun SupabaseWorkService.yutState(accessToken: String, matchID: String, sinceSeq: Long = 0): YutActionResponse =
    duelRPC(YutWire.RPC.state, encode(YutStateRequest.serializer(), YutStateRequest(pMatchId = matchID, pSinceSeq = sinceSeq)), accessToken,
        YutActionResponse.serializer(), YutWire.RPC.retriesDeadlockOnce(YutWire.RPC.state))

suspend fun SupabaseWorkService.yutThrow(accessToken: String, matchID: String, seq: Long): YutActionResponse =
    duelRPC(YutWire.RPC.throwSticks, encode(YutThrowRequest.serializer(), YutThrowRequest(pMatchId = matchID, pSeq = seq)), accessToken,
        YutActionResponse.serializer(), YutWire.RPC.retriesDeadlockOnce(YutWire.RPC.throwSticks))

suspend fun SupabaseWorkService.yutMove(accessToken: String, matchID: String, seq: Long, result: Long, piece: Long): YutActionResponse =
    duelRPC(YutWire.RPC.move,
        encode(YutMoveRequest.serializer(), YutMoveRequest(pMatchId = matchID, pSeq = seq, pResult = result, pPiece = piece)),
        accessToken, YutActionResponse.serializer(), YutWire.RPC.retriesDeadlockOnce(YutWire.RPC.move))

suspend fun SupabaseWorkService.yutBack(accessToken: String, matchID: String): YutActionResponse = yutMatchCall(YutWire.RPC.back, accessToken, matchID)

suspend fun SupabaseWorkService.yutReact(accessToken: String, matchID: String, key: String): YutActionResponse =
    duelRPC(YutWire.RPC.react, encode(YutReactRequest.serializer(), YutReactRequest(pMatchId = matchID, pKey = key)), accessToken,
        YutActionResponse.serializer(), YutWire.RPC.retriesDeadlockOnce(YutWire.RPC.react))

suspend fun SupabaseWorkService.yutRanking(accessToken: String, scope: String? = null, teamID: String? = null): YutRankingResponse =
    duelRPC(YutWire.RPC.ranking, encode(YutRankingRequest.serializer(), YutRankingRequest(pScope = scope, pTeamId = teamID)), accessToken,
        YutRankingResponse.serializer(), YutWire.RPC.retriesDeadlockOnce(YutWire.RPC.ranking))
