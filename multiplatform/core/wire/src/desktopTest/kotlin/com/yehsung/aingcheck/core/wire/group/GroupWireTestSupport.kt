// 계약: server-contract.md §3 · checkcore-group-layer.md §8 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) — 시험 도우미
package com.yehsung.aingcheck.core.wire.group

import com.yehsung.aingcheck.core.wire.json.SwiftJson
import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.SerializationStrategy
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

/** 응답 디코드(서비스와 같은 SwiftJson 길). */
internal fun <T> decodeWire(deserializer: DeserializationStrategy<T>, json: String): T = SwiftJson.decode(deserializer, json)

/**
 * 요청 본문을 Swift 초안 시험(`ContractDecodeTests.requestBodies`)과 같은 꼴로 — **키 정렬 · 빈칸 없음**(Swift `.sortedKeys`).
 * 그 시험의 기대 글자를 그대로 골든 씨앗으로 견준다.
 */
internal fun <T> sortedBody(serializer: SerializationStrategy<T>, value: T): String = sortedJson(SwiftJson.parse(SwiftJson.encode(serializer, value)))

internal fun sortedJson(element: JsonElement): String = sorted(element).toString()

private fun sorted(element: JsonElement): JsonElement = when (element) {
    is JsonObject -> JsonObject(element.entries.sortedBy { it.key }.associateTo(LinkedHashMap()) { it.key to sorted(it.value) })
    is JsonArray -> JsonArray(element.map { sorted(it) })
    else -> element
}
