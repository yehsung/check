// 원본: Sources/CheckCore/BumpSoccerDuelWire.swift 의 `extension SupabaseWorkService`(호출 여덟 개 + 문) @ 4cec2889(ios-soccer-1206) — Android
//
// 몸통은 공용 [SupabaseWorkService.duelRPC] 하나다. 교착 재시도는 쓰기 · 판정을 돌리는 조회(challenge · cancel · respond · report · state · resign)에
// 켜고, 로비 · 순위는 끈다 — 맥 `BumpSoccerDuelWire.RPC.retriesDeadlockOnce` 와 같은 표. 본문은 [BumpSoccerDuelRequests] 가 손으로 짠다.
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelActionResponse
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelLobbyResponse
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelRankingResponse
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelRequests
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelWire
import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.JsonObject

private suspend fun <T> SupabaseWorkService.bumpSoccerCall(rpc: String, body: JsonObject, accessToken: String, response: DeserializationStrategy<T>): T =
    duelRPC(rpc, encode(body), accessToken, response, BumpSoccerDuelWire.RPC.retriesDeadlockOnce(rpc))

suspend fun SupabaseWorkService.bumpSoccerLobby(accessToken: String, users: Boolean): BumpSoccerDuelLobbyResponse =
    bumpSoccerCall(BumpSoccerDuelWire.RPC.lobby, BumpSoccerDuelRequests.lobby(users), accessToken, BumpSoccerDuelLobbyResponse.serializer())

suspend fun SupabaseWorkService.bumpSoccerChallenge(
    accessToken: String,
    opponentID: String,
    stake: Long,
    platform: String = BumpSoccerDuelWire.platform,
): BumpSoccerDuelActionResponse = bumpSoccerCall(
    BumpSoccerDuelWire.RPC.challenge, BumpSoccerDuelRequests.challenge(opponentID, stake, platform), accessToken,
    BumpSoccerDuelActionResponse.serializer(),
)

suspend fun SupabaseWorkService.bumpSoccerCancel(accessToken: String, matchID: String): BumpSoccerDuelActionResponse =
    bumpSoccerCall(BumpSoccerDuelWire.RPC.cancel, BumpSoccerDuelRequests.match(matchID), accessToken, BumpSoccerDuelActionResponse.serializer())

suspend fun SupabaseWorkService.bumpSoccerRespond(
    accessToken: String,
    matchID: String,
    accept: Boolean,
    platform: String = BumpSoccerDuelWire.platform,
): BumpSoccerDuelActionResponse = bumpSoccerCall(
    BumpSoccerDuelWire.RPC.respond, BumpSoccerDuelRequests.respond(matchID, accept, platform), accessToken,
    BumpSoccerDuelActionResponse.serializer(),
)

/** 보고 한 건 — 본문은 [BumpSoccerDuelRequests.report]. */
suspend fun SupabaseWorkService.bumpSoccerReport(accessToken: String, body: JsonObject): BumpSoccerDuelActionResponse =
    bumpSoccerCall(BumpSoccerDuelWire.RPC.report, body, accessToken, BumpSoccerDuelActionResponse.serializer())

/** 상태(참가자 전용). 읽기처럼 보이지만 서버가 시간 · 자리 비움 판정을 돌려 판을 닫을 수 있다. */
suspend fun SupabaseWorkService.bumpSoccerState(accessToken: String, matchID: String): BumpSoccerDuelActionResponse =
    bumpSoccerCall(BumpSoccerDuelWire.RPC.state, BumpSoccerDuelRequests.match(matchID), accessToken, BumpSoccerDuelActionResponse.serializer())

/** 기권 — [reason] 은 null 또는 `lost_state`(판 도중 다시 켜진 앱). */
suspend fun SupabaseWorkService.bumpSoccerResign(accessToken: String, matchID: String, reason: String? = null): BumpSoccerDuelActionResponse =
    bumpSoccerCall(BumpSoccerDuelWire.RPC.resign, BumpSoccerDuelRequests.resign(matchID, reason), accessToken, BumpSoccerDuelActionResponse.serializer())

suspend fun SupabaseWorkService.bumpSoccerRanking(accessToken: String, scope: String? = null, teamID: String? = null): BumpSoccerDuelRankingResponse =
    bumpSoccerCall(BumpSoccerDuelWire.RPC.ranking, BumpSoccerDuelRequests.ranking(scope, teamID), accessToken, BumpSoccerDuelRankingResponse.serializer())

/** 서버 문(정수 하나 — 기본은 안드로이드 문). 닫혀 있으면 2147483647. 빈 본문 `{}`(인자 없는 함수). */
suspend fun SupabaseWorkService.bumpSoccerMinBuild(accessToken: String, rpc: String = BumpSoccerDuelWire.doorRPC): Long =
    duelRPC(rpc, encode(JsonObject(emptyMap())), accessToken, Long.serializer())
