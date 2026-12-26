// 원본: Sources/CheckCore/DuelLobbyRequest.swift(duelLobbyRPC) @ 7c9847c97 — 가벼운 로비 한 번.
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.games.DuelLightLobbyRequest
import kotlinx.serialization.DeserializationStrategy

/**
 * 로비 한 번. [users] 가 참이면 옛 본문([fullBody]) 그대로, 거짓이면 가벼운 본문이다. 가벼운 부름을 서버가 모르면(404 · PGRST202) 옛 본문으로
 * **한 번만** 다시 부른다 — 함수를 못 찾았으므로 첫 부름에 실행된 것은 없다. 그때 온 답은 전체지만 부른 쪽은 가벼운 답으로 다룬다(사람 목록을
 * 안 덮을 뿐이다). 다른 오류(500 · 401 …)는 그대로 던진다.
 */
suspend fun <T> SupabaseWorkService.duelLobbyRPC(
    name: String, protocolVersion: Long, fullBody: ByteArray, users: Boolean, accessToken: String, response: DeserializationStrategy<T>,
    retriesDeadlockOnce: Boolean = false,
): T {
    if (!users) {
        try {
            val light = encode(DuelLightLobbyRequest.serializer(), DuelLightLobbyRequest(pProtocol = protocolVersion, pUsers = false))
            return duelRPC(name, light, accessToken, response, retriesDeadlockOnce)
        } catch (e: SupabaseWorkServiceError) {
            val missing = e == SupabaseWorkServiceError.DatabaseSchemaMissing || (e is SupabaseWorkServiceError.InvalidResponse && e.statusCode == 404)
            if (!missing) throw e
        }
    }
    return duelRPC(name, fullBody, accessToken, response, retriesDeadlockOnce)
}
