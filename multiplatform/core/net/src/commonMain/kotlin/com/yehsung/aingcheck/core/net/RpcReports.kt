// 계약: server-contract.md §3-11 · §13-6 J (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §4-1(reportTarget) · Q8
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.models.ReportTargetRequest
import com.yehsung.aingcheck.core.wire.models.ReportTargetResponse

// 그룹·사람·대결 신고(`report_target`). 1:1 메시지 신고는 지금 `report_content`(RpcCore.kt) 그대로.
// 본문은 여섯 키를 늘 싣는다 — 계약 §3-11 과 §13-6 J 의 서명이 달라도 둘 다 맞게([ReportTargetRequest] 머리 주석).

/** 신고 RPC 경로. */
object ReportRPCPaths {
    const val reportTarget = "/rest/v1/rpc/report_target"
}

/**
 * `report_target(p_kind, p_reason, p_target_user, p_ref, p_team_id, p_detail)` — kind ∈ [com.yehsung.aingcheck.core.wire.models.ReportTargetKind].
 * 없음(함수 없는 서버) → null → 신고 단추 숨김. 상태값은 report_content 와 같음 + invalid. 하루 10건(서버 상한).
 */
suspend fun SupabaseWorkService.reportTarget(
    accessToken: String,
    kind: String,
    targetUserID: String?,
    ref: String?,
    teamID: String?,
    reason: String,
    detail: String?,
): ReportTargetResponse? =
    groupLayerRPC(
        ReportRPCPaths.reportTarget,
        encode(ReportTargetRequest.serializer(), ReportTargetRequest(kind, targetUserID, ref, teamID, reason, detail)),
        accessToken, ReportTargetResponse.serializer(),
    )
