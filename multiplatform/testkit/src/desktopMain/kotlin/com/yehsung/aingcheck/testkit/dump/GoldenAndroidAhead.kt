// 원본: 없음 — 안드로이드가 세 기기 가운데 먼저 더한 와이어 칸을 Swift 골든 대조에서만 뺀다.
package com.yehsung.aingcheck.testkit.dump

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject

/**
 * 〔판 14 · 그룹 게임 잠그기 — CONTRACT-GGL §6-1〕 대결 로비 · 판 사람 줄의 `game_blocked`(Kotlin `gameBlocked` · 알까기 `isGameBlocked`)는
 * **안드로이드가 세 기기 가운데 처음** 읽는다. 골든을 뽑는 Swift(공용 층)는 맥 0.4.6 · 아이폰 1.0.25 가 같은 칸을 더하기 전까지 이 칸이 없다.
 * 일일 미션 줄의 `blocked`(§5)도 같다. 그래서 Kotlin 덤프에서 **이 이름만** 뺀 뒤 대조한다. Swift 가 같은 이름으로 싣고 골든을 다시 뽑으면 이 빼기를 걷는다
 * (걷지 않으면 Swift 쪽에만 칸이 남아 대조가 빨강이 된다 — 걷을 때를 알려 준다). 디코드 자체는 `LobbyGameBlockedTest` · `GameBlocksWireTest` 가 잰다.
 */
object GoldenAndroidAhead {
    val keys: Set<String> = setOf("gameBlocked", "isGameBlocked")

    /**
     * 일일 미션 줄(`DailyMissionStatus` — 덤프에 `game` · `row` 가 함께 있는 칸)의 `blocked`(CONTRACT-GGL §5 · 막힌 게임 미션).
     * `blocked` 는 흔한 이름이라 모든 칸에서 빼지 않고 이 꼴의 칸에서만 뺀다.
     */
    private fun isDailyMission(o: JsonObject): Boolean = "game" in o && "row" in o

    /**
     * 〔판 14 · A45 로그인한 기기〕 기기 등록 응답(`RegisterDeviceResponse` — `deviceId` · `pushPrefs` · `status` 가 함께 있는 칸)의 `reason`
     * (`unauthorized` 의 까닭 `device_removed` · `session_ended`). 안드로이드가 먼저 읽는다. 흔한 이름이라 이 꼴의 칸에서, **값이 null 일 때만** 뺀다
     * (값이 있으면 그대로 대조 — Swift 골든에 칸이 생기면 걷는다).
     */
    private fun isRegisterDevice(o: JsonObject): Boolean = "deviceId" in o && "pushPrefs" in o && "status" in o

    /** 덤프 나무에서 [keys] 칸 · 일일 미션 줄의 `blocked` · 기기 등록 응답의 빈 `reason` 을 뺀다(다른 칸 · 순서는 그대로). */
    fun strip(e: JsonElement): JsonElement = when (e) {
        is JsonObject -> JsonObject(
            e.filter { (k, v) ->
                k !in keys && !(k == "blocked" && isDailyMission(e)) && !(k == "reason" && v is JsonNull && isRegisterDevice(e))
            }.mapValues { (_, v) -> strip(v) },
        )
        is JsonArray -> JsonArray(e.map(::strip))
        else -> e
    }
}
