// 원본: Sources/CheckCore/TugWire.swift(호출 여덟 개) @ 4df0b18a(feat/aing-tug — 아잉 줄다리기 1:1) — Android
//
// 몸통은 공용 [SupabaseWorkService.duelRPC] 하나다. 교착 재시도는 쓰기 · 판정을 돌리는 조회(challenge · cancel · respond · report · state · resign)에
// 켜고, 로비 · 순위는 끈다(다음 계기가 다시 읽는다) — 맥 `TugWire.RPC.retriesDeadlockOnce` 와 같은 표.
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.games.TugActionResponse
import com.yehsung.aingcheck.core.wire.games.TugChallengeRequest
import com.yehsung.aingcheck.core.wire.games.TugLobbyRequest
import com.yehsung.aingcheck.core.wire.games.TugLobbyResponse
import com.yehsung.aingcheck.core.wire.games.TugMatchRequest
import com.yehsung.aingcheck.core.wire.games.TugRankingRequest
import com.yehsung.aingcheck.core.wire.games.TugRankingResponse
import com.yehsung.aingcheck.core.wire.games.TugReportRequest
import com.yehsung.aingcheck.core.wire.games.TugRespondRequest
import com.yehsung.aingcheck.core.wire.games.TugWire

suspend fun SupabaseWorkService.tugLobby(accessToken: String, users: Boolean = true): TugLobbyResponse =
    duelRPC(TugWire.RPC.lobby, encode(TugLobbyRequest.serializer(), TugLobbyRequest(pUsers = users)), accessToken, TugLobbyResponse.serializer(),
        TugWire.RPC.retriesDeadlockOnce(TugWire.RPC.lobby))

suspend fun SupabaseWorkService.tugChallenge(accessToken: String, opponentID: String, stake: Long): TugActionResponse =
    duelRPC(TugWire.RPC.challenge, encode(TugChallengeRequest.serializer(), TugChallengeRequest(pOpponent = opponentID, pStake = stake)),
        accessToken, TugActionResponse.serializer(), TugWire.RPC.retriesDeadlockOnce(TugWire.RPC.challenge))

suspend fun SupabaseWorkService.tugCancel(accessToken: String, matchID: String): TugActionResponse =
    duelRPC(TugWire.RPC.cancel, encode(TugMatchRequest.serializer(), TugMatchRequest(pMatchId = matchID)), accessToken,
        TugActionResponse.serializer(), TugWire.RPC.retriesDeadlockOnce(TugWire.RPC.cancel))

suspend fun SupabaseWorkService.tugRespond(accessToken: String, matchID: String, accept: Boolean): TugActionResponse =
    duelRPC(TugWire.RPC.respond, encode(TugRespondRequest.serializer(), TugRespondRequest(pMatchId = matchID, pAccept = accept)),
        accessToken, TugActionResponse.serializer(), TugWire.RPC.retriesDeadlockOnce(TugWire.RPC.respond))

/** 보고 — 박자 0 부터의 누계 배열(같은 길이 · 안 누른 박자는 null). 첫 보고가 준비다. */
suspend fun SupabaseWorkService.tugReport(
    accessToken: String, matchID: String, seq: Long, hits: List<Long?>, extras: List<Long>, round: Long = 1,
): TugActionResponse =
    duelRPC(TugWire.RPC.report,
        encode(TugReportRequest.serializer(), TugReportRequest(pMatchId = matchID, pSeq = seq, pHits = hits, pExtras = extras, pRound = round)),
        accessToken, TugActionResponse.serializer(), TugWire.RPC.retriesDeadlockOnce(TugWire.RPC.report))

/** 상태(참가자 전용). 읽기처럼 보이지만 서버가 시간 판정을 돌려 판을 닫을 수 있다. */
suspend fun SupabaseWorkService.tugState(accessToken: String, matchID: String): TugActionResponse =
    duelRPC(TugWire.RPC.state, encode(TugMatchRequest.serializer(), TugMatchRequest(pMatchId = matchID)), accessToken,
        TugActionResponse.serializer(), TugWire.RPC.retriesDeadlockOnce(TugWire.RPC.state))

suspend fun SupabaseWorkService.tugResign(accessToken: String, matchID: String): TugActionResponse =
    duelRPC(TugWire.RPC.resign, encode(TugMatchRequest.serializer(), TugMatchRequest(pMatchId = matchID)), accessToken,
        TugActionResponse.serializer(), TugWire.RPC.retriesDeadlockOnce(TugWire.RPC.resign))

suspend fun SupabaseWorkService.tugRanking(accessToken: String, scope: String? = null, teamID: String? = null): TugRankingResponse =
    duelRPC(TugWire.RPC.ranking, encode(TugRankingRequest.serializer(), TugRankingRequest(pScope = scope, pTeamId = teamID)), accessToken,
        TugRankingResponse.serializer(), TugWire.RPC.retriesDeadlockOnce(TugWire.RPC.ranking))
