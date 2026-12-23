// 원본: Sources/CheckCore/TankDuelWire.swift 의 `extension SupabaseWorkService`(호출 여덟 개 + 문) @ games/tank-duel-3dev-1218 — Android
//
// 몸통은 공용 [SupabaseWorkService.duelRPC] 하나다. 교착 재시도는 쓰기 · 판정을 돌리는 조회(challenge · cancel · respond · report · state · resign)에
// 켜고, 로비 · 순위는 끈다 — 맥 `TankDuelWire.RPC.retriesDeadlockOnce` 와 같은 표. 본문은 [TankDuelRequests] 가 손으로 짠다.
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.games.TankDuelActionResponse
import com.yehsung.aingcheck.core.wire.games.TankDuelLobbyResponse
import com.yehsung.aingcheck.core.wire.games.TankDuelRankingResponse
import com.yehsung.aingcheck.core.wire.games.TankDuelRequests
import com.yehsung.aingcheck.core.wire.games.TankDuelWire
import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.JsonObject

private suspend fun <T> SupabaseWorkService.tankDuelCall(rpc: String, body: JsonObject, accessToken: String, response: DeserializationStrategy<T>): T =
    duelRPC(rpc, encode(body), accessToken, response, TankDuelWire.RPC.retriesDeadlockOnce(rpc))

suspend fun SupabaseWorkService.tankDuelLobby(accessToken: String, users: Boolean): TankDuelLobbyResponse =
    tankDuelCall(TankDuelWire.RPC.lobby, TankDuelRequests.lobby(users), accessToken, TankDuelLobbyResponse.serializer())

suspend fun SupabaseWorkService.tankDuelChallenge(
    accessToken: String,
    opponentID: String,
    stake: Long,
    platform: String = TankDuelWire.platform,
): TankDuelActionResponse = tankDuelCall(
    TankDuelWire.RPC.challenge, TankDuelRequests.challenge(opponentID, stake, platform), accessToken,
    TankDuelActionResponse.serializer(),
)

suspend fun SupabaseWorkService.tankDuelCancel(accessToken: String, matchID: String): TankDuelActionResponse =
    tankDuelCall(TankDuelWire.RPC.cancel, TankDuelRequests.match(matchID), accessToken, TankDuelActionResponse.serializer())

suspend fun SupabaseWorkService.tankDuelRespond(
    accessToken: String,
    matchID: String,
    accept: Boolean,
    platform: String = TankDuelWire.platform,
): TankDuelActionResponse = tankDuelCall(
    TankDuelWire.RPC.respond, TankDuelRequests.respond(matchID, accept, platform), accessToken,
    TankDuelActionResponse.serializer(),
)

/** 보고 한 건 — 본문은 [TankDuelRequests.report]. */
suspend fun SupabaseWorkService.tankDuelReport(accessToken: String, body: JsonObject): TankDuelActionResponse =
    tankDuelCall(TankDuelWire.RPC.report, body, accessToken, TankDuelActionResponse.serializer())

/** 상태(참가자 전용). 읽기처럼 보이지만 서버가 시간 · 자리 비움 판정을 돌려 판을 닫을 수 있다. */
suspend fun SupabaseWorkService.tankDuelState(accessToken: String, matchID: String): TankDuelActionResponse =
    tankDuelCall(TankDuelWire.RPC.state, TankDuelRequests.match(matchID), accessToken, TankDuelActionResponse.serializer())

/** 기권 — [reason] 은 null 또는 `lost_state`(판 도중 다시 켜진 앱). */
suspend fun SupabaseWorkService.tankDuelResign(accessToken: String, matchID: String, reason: String? = null): TankDuelActionResponse =
    tankDuelCall(TankDuelWire.RPC.resign, TankDuelRequests.resign(matchID, reason), accessToken, TankDuelActionResponse.serializer())

suspend fun SupabaseWorkService.tankDuelRanking(accessToken: String, scope: String? = null, teamID: String? = null): TankDuelRankingResponse =
    tankDuelCall(TankDuelWire.RPC.ranking, TankDuelRequests.ranking(scope, teamID), accessToken, TankDuelRankingResponse.serializer())

/** 서버 문(정수 하나 — 기본은 안드로이드 문). 닫혀 있으면 2147483647. 빈 본문 `{}`(인자 없는 함수). */
suspend fun SupabaseWorkService.tankDuelMinBuild(accessToken: String, rpc: String = TankDuelWire.doorRPC): Long =
    duelRPC(rpc, encode(JsonObject(emptyMap())), accessToken, Long.serializer())
