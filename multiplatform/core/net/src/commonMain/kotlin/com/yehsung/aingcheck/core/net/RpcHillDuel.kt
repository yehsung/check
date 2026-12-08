// 원본: Sources/CheckCore/HillDuelWire.swift(호출 여덟 개 + 문) @ bb540cd4(feat/hill-drive-1206 — 맥 1:1 언덕 드라이브) — Android
//
// 몸통은 공용 [SupabaseWorkService.duelRPC] 하나다. 교착 재시도는 쓰기 · 판정을 돌리는 조회(challenge · cancel · respond · report · state · resign)에
// 켜고, 로비 · 순위는 끈다(다음 계기가 다시 읽는다) — 맥 `HillDuelWire.RPC.retriesDeadlockOnce` 와 같은 표.
// 신청 · 수락은 이 앱 엔진의 판 번호 둘을 싣는다(계약 §4.2 · §4.4 — 다르면 서버가 `version_mismatch`).
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.games.DuelRankQuery
import com.yehsung.aingcheck.core.wire.games.HillDuelActionResponse
import com.yehsung.aingcheck.core.wire.games.HillDuelChallengeRequest
import com.yehsung.aingcheck.core.wire.games.HillDuelLobbyRequest
import com.yehsung.aingcheck.core.wire.games.HillDuelLobbyResponse
import com.yehsung.aingcheck.core.wire.games.HillDuelMatchRequest
import com.yehsung.aingcheck.core.wire.games.HillDuelRankingRequest
import com.yehsung.aingcheck.core.wire.games.HillDuelRankingResponse
import com.yehsung.aingcheck.core.wire.games.HillDuelReportRequest
import com.yehsung.aingcheck.core.wire.games.HillDuelRespondRequest
import com.yehsung.aingcheck.core.wire.games.HillDuelWire
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.JsonObject

suspend fun SupabaseWorkService.hillDuelLobby(accessToken: String, users: Boolean = true): HillDuelLobbyResponse =
    duelRPC(HillDuelWire.RPC.lobby, encode(HillDuelLobbyRequest.serializer(), HillDuelLobbyRequest(pUsers = users)), accessToken,
        HillDuelLobbyResponse.serializer(), HillDuelWire.RPC.retriesDeadlockOnce(HillDuelWire.RPC.lobby))

suspend fun SupabaseWorkService.hillDuelChallenge(accessToken: String, opponentID: String, stake: Long): HillDuelActionResponse =
    duelRPC(HillDuelWire.RPC.challenge,
        encode(HillDuelChallengeRequest.serializer(), HillDuelChallengeRequest(pOpponent = opponentID, pStake = stake)),
        accessToken, HillDuelActionResponse.serializer(), HillDuelWire.RPC.retriesDeadlockOnce(HillDuelWire.RPC.challenge))

suspend fun SupabaseWorkService.hillDuelCancel(accessToken: String, matchID: String): HillDuelActionResponse =
    duelRPC(HillDuelWire.RPC.cancel, encode(HillDuelMatchRequest.serializer(), HillDuelMatchRequest(pMatchId = matchID)), accessToken,
        HillDuelActionResponse.serializer(), HillDuelWire.RPC.retriesDeadlockOnce(HillDuelWire.RPC.cancel))

suspend fun SupabaseWorkService.hillDuelRespond(accessToken: String, matchID: String, accept: Boolean): HillDuelActionResponse =
    duelRPC(HillDuelWire.RPC.respond,
        encode(HillDuelRespondRequest.serializer(), HillDuelRespondRequest(pMatchId = matchID, pAccept = accept)),
        accessToken, HillDuelActionResponse.serializer(), HillDuelWire.RPC.retriesDeadlockOnce(HillDuelWire.RPC.respond))

/** 보고 — 엔진 누적 거리(정수 m) + seq. 첫 보고(seq 1 · 0 m)가 준비다. `out` = 커피가 떨어졌다. */
suspend fun SupabaseWorkService.hillDuelReport(accessToken: String, matchID: String, seq: Long, distM: Long, out: Boolean): HillDuelActionResponse =
    duelRPC(HillDuelWire.RPC.report,
        encode(HillDuelReportRequest.serializer(), HillDuelReportRequest(pMatchId = matchID, pSeq = seq, pDistM = distM, pOut = out)),
        accessToken, HillDuelActionResponse.serializer(), HillDuelWire.RPC.retriesDeadlockOnce(HillDuelWire.RPC.report))

/** 상태(참가자 전용). 읽기처럼 보이지만 서버가 시간 · 침묵 판정을 돌려 판을 닫을 수 있다(계약 §6-5). */
suspend fun SupabaseWorkService.hillDuelState(accessToken: String, matchID: String): HillDuelActionResponse =
    duelRPC(HillDuelWire.RPC.state, encode(HillDuelMatchRequest.serializer(), HillDuelMatchRequest(pMatchId = matchID)), accessToken,
        HillDuelActionResponse.serializer(), HillDuelWire.RPC.retriesDeadlockOnce(HillDuelWire.RPC.state))

suspend fun SupabaseWorkService.hillDuelResign(accessToken: String, matchID: String): HillDuelActionResponse =
    duelRPC(HillDuelWire.RPC.resign, encode(HillDuelMatchRequest.serializer(), HillDuelMatchRequest(pMatchId = matchID)), accessToken,
        HillDuelActionResponse.serializer(), HillDuelWire.RPC.retriesDeadlockOnce(HillDuelWire.RPC.resign))

/** 순위 — 범위 · 그룹은 값이 있을 때만 싣는다(옛 본문 그대로가 기본). */
suspend fun SupabaseWorkService.hillDuelRanking(accessToken: String, query: DuelRankQuery = DuelRankQuery.legacy): HillDuelRankingResponse =
    duelRPC(HillDuelWire.RPC.ranking,
        encode(HillDuelRankingRequest.serializer(), HillDuelRankingRequest(pScope = query.scope, pTeamId = query.effectiveTeamID)),
        accessToken, HillDuelRankingResponse.serializer(), HillDuelWire.RPC.retriesDeadlockOnce(HillDuelWire.RPC.ranking))

/** 안드로이드 문(정수 하나 — 서버 `hill_duel_android_min_build()`). 닫혀 있으면 2147483647. 빈 본문 `{}`(인자 없는 함수). */
suspend fun SupabaseWorkService.hillDuelAndroidMinBuild(accessToken: String): Long =
    duelRPC(HillDuelWire.doorRPC, encode(JsonObject(emptyMap())), accessToken, Long.serializer())
