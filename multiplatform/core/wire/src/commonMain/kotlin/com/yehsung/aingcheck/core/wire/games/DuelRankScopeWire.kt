// 계약: server-contract.md §3-9 `*_ranking` · §13-6 G(서명 `(p_protocol int default 0, p_scope text default null, p_team_id uuid default null)`)
//       · §13-6 H(반환 모양은 그대로 — need_opt_in 은 클라가 자기 스위치로 판단) · 서버 초안 duel/server-drafts/20261127100552_g1_05c_duel_ranking_scope.sql
//       · 맥 restructure/duel-1126 DuelRankScope.swift
package com.yehsung.aingcheck.core.wire.games

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// 대결 순위 8종의 범위(그룹 / 전체). 새 인자 둘은 **값이 있을 때만** 키를 싣는다 — legacy(둘 다 null)면 지금 본문 `{p_protocol}` 과 글자까지 같다.
// 서버는 legacy 모드에서 두 인자를 보지 않고, group 모드에서 p_scope 가 없으면 'group'(기본)으로 읽는다. 그래서 legacy 질의가 두 모드의 기본이다.
// 스위치 한 쌍(그룹/전체 고르기 화면)은 WP-10 몫 — 이 층은 본문 꼴과 범위 값만 준다.

/** 순위 범위 낱말(서버 글자 그대로). */
object DuelRankScope {
    const val group: String = "group"
    const val global: String = "global"
}

/**
 * 순위 조회 범위 한 벌. [scope] null = 서버 기본(legacy 규칙 · group 모드면 'group'). [teamID] 는 scope 가 group 일 때만 뜻이 있다
 * (null = 내 모든 그룹 — 가정 A-11). 다른 scope 에서 넘긴 teamID 는 버린다(서버도 보지 않는다).
 */
data class DuelRankQuery(val scope: String? = null, val teamID: String? = null) {
    /** 본문에 실을 그룹 id(소문자). scope 가 group 이 아니면 null. */
    val effectiveTeamID: String? get() = if (scope == DuelRankScope.group) teamID?.lowercase()?.takeIf { it.isNotEmpty() } else null

    /** 지금 본문과 같은가(새 키 없음). */
    val isLegacy: Boolean get() = scope == null && effectiveTeamID == null

    companion object {
        val legacy: DuelRankQuery = DuelRankQuery()
        fun group(teamID: String? = null): DuelRankQuery = DuelRankQuery(DuelRankScope.group, teamID)
        val global: DuelRankQuery = DuelRankQuery(DuelRankScope.global)
    }
}

/** 범위를 싣는 순위 본문 `{p_protocol[, p_scope][, p_team_id]}` — null 칸은 키째 빠진다(SwiftJson `explicitNulls = false`). */
@Serializable
data class DuelRankingRequest(
    @SerialName("p_protocol") val pProtocol: Long,
    @SerialName("p_scope") val pScope: String? = null,
    @SerialName("p_team_id") val pTeamId: String? = null,
) {
    companion object {
        fun of(protocolVersion: Long, query: DuelRankQuery): DuelRankingRequest =
            DuelRankingRequest(protocolVersion, query.scope, query.effectiveTeamID)
    }
}
