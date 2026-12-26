// 원본: Sources/CheckCore/DuelLobbyRequest.swift @ 7c9847c97 — 가벼운 로비 본문(체스 · 뒤집기 · 테트리스 · 마작 · 큐브 · 윷이 함께 쓴다).
package com.yehsung.aingcheck.core.wire.games

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/**
 * 가벼운 로비(받은 초대 · 내 판만) 본문 `{p_protocol, p_users:false}`. 서버는 사람 목록 · 관전 목록 · 공개 방 · 전적을 굽지 않는다(빈 배열 · null).
 * 순위와 함께 쓰는 `*ProtocolRequest` 에 `p_users` 를 더하지 않는다 — PostgREST 는 본문의 키 집합으로 함수를 골라 순위가 404 로 죽는다.
 * 전체 로비는 옛 본문(`{p_protocol}`) 그대로다: 서버 기본값이 참이고, 이 인자를 모르는 서버에서도 한 번에 된다.
 */
@Serializable
data class DuelLightLobbyRequest(
    @SerialName("p_protocol") val pProtocol: Long,
    @SerialName("p_users") val pUsers: Boolean,
)
