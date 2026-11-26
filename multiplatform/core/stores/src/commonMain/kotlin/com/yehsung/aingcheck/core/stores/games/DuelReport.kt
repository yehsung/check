// 계약: server-contract.md §1-10(content_reports.target_kind duel_match · duel_room) · §3-11 · §13-6 A(report_target 은 legacy 에서도 ok)
//       · §13-6 J(서명 — 기본값 있는 넷은 값이 있을 때만 키) · WBS §1-3 '신고' 줄 · 가정 A-25 · SF-11
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.net.reportTarget
import com.yehsung.aingcheck.core.rules.text.BlockReportAction
import com.yehsung.aingcheck.core.rules.text.BlockReportRules
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.rules.text.ContentReportDetail
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.blockFailure
import com.yehsung.aingcheck.core.stores.messages.blockPeer
import com.yehsung.aingcheck.core.stores.messages.reportOpensFeedbackInstead
import com.yehsung.aingcheck.core.stores.messages.submitReport
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.ReportTargetKind

// 대결 화면의 [신고]·[차단] 입구(판 화면 · 끝난 판 · 기다리는 방 줄 — SF-11). 신고 시트 · 차단 확인은 메시지 탭과 같은 것을 쓰고,
// **보내는 길만** 모드로 가른다:
//  · group — `report_target(p_kind='duel_match'|'duel_room', p_reason, p_target_user, p_ref)`(서버가 그 판 · 방을 붙여 운영자에게 보인다).
//    `report_target` 에는 차단 칸이 없어 '신고하면서 차단'이면 차단을 따로 부른다(`block_user` — 메시지 탭 차단과 같은 문).
//  · legacy — 지금처럼 `report_content`(사람 신고, 차단은 서버가 같은 트랜잭션에서).
// group 인데 함수가 없으면(PGRST202 — 서버 묶음이 덜 올라간 창) legacy 길로 한 번 접는다(신고가 사라지지 않게).

/**
 * 대결 신고 대상 — **사람** + 그 사람과 얽힌 판 · 방. [kind] 는 [ReportTargetKind.duelMatch] · [ReportTargetKind.duelRoom], [ref] 는 판 id 또는 방 id
 * (서버 `p_ref` 뜻 — 계약 §13-6 J '세부는 G05 에서'. 우리는 uuid 소문자 글자를 그대로 싣는다).
 */
data class DuelReportTarget(val peerID: String, val peerName: String, val kind: String, val ref: String?) {
    companion object {
        fun match(peerID: String, peerName: String, matchID: String?): DuelReportTarget =
            DuelReportTarget(peerID.lowercase(), peerName, ReportTargetKind.duelMatch, matchID?.lowercase()?.takeIf { it.isNotEmpty() })

        fun room(peerID: String, peerName: String, roomID: String?): DuelReportTarget =
            DuelReportTarget(peerID.lowercase(), peerName, ReportTargetKind.duelRoom, roomID?.lowercase()?.takeIf { it.isNotEmpty() })
    }
}

/** 신고 길 판정(순수 — 시험이 값으로 잰다). */
object DuelReportRoute {
    /** group 모드면 `report_target`, 아니면 `report_content`(가정 A-25). */
    fun usesReportTarget(isGroupMode: Boolean): Boolean = isGroupMode

    /** `report_target` 거절 → 시트에 세울 한 줄(null = 보냈다). 모르는 낱말은 일반 실패로 접는다. */
    fun notice(status: String?): String? = when (RPCStatus.recognized(status, com.yehsung.aingcheck.core.wire.models.RPCStatusWords.reportTarget)) {
        RPCStatus.ok -> null
        RPCStatus.invalidReason -> BlockReportText.reportReasonRequired
        RPCStatus.tooLong -> BlockReportText.reportDetailOverflow(ContentReportDetail.maxLength)
        RPCStatus.rateLimit -> BlockReportText.reportRateLimited
        RPCStatus.unauthorized -> BlockReportRules.notice(com.yehsung.aingcheck.core.rules.text.BlockReportFailure.rejected, BlockReportAction.report)
        else -> BlockReportRules.notice(com.yehsung.aingcheck.core.rules.text.BlockReportFailure.rejected, BlockReportAction.report)
    }
}

/**
 * 대결 신고 한 건. 보냈으면 true — 화면은 그때만 시트를 닫는다(실패하면 시트를 열어 둔 채 [MessagesStore.reportNotice] 한 줄).
 * 판정 · 상한 · 보내는 중 깃발은 메시지 신고([submitReport])와 같은 칸을 쓴다(시트가 같은 것을 읽는다).
 */
suspend fun MessagesStore.submitDuelReport(
    target: DuelReportTarget,
    reason: ContentReportReason?,
    detail: String,
    alsoBlock: Boolean,
): Boolean {
    val groupMode = context.serverGate.state.isGroupMode
    if (!DuelReportRoute.usesReportTarget(groupMode)) return submitReport(target.peerID, reason, detail, null, alsoBlock)
    if (!isSignedIn || target.peerID.isEmpty() || isSendingReport) return false
    // 〔WP-17 검토〕 정지된 계정은 보내지 않는다 — 시트([reportOpensFeedbackInstead])와 짝(legacy 길은 submitReport 가 같은 판정을 한다).
    if (reportOpensFeedbackInstead) {
        reportNotice = BlockReportText.reportSuspended
        return false
    }
    if (reason == null) {
        reportNotice = BlockReportText.reportReasonRequired
        return false
    }
    if (!ContentReportDetail.isWithinLimit(detail)) {
        reportNotice = BlockReportText.reportDetailOverflow(ContentReportDetail.maxLength)
        return false
    }
    val generation = context.generation
    isSendingReport = true
    reportNotice = null
    val service = context.service
    val response = try {
        context.withSessionRetry { session ->
            service.reportTarget(
                session.accessToken, kind = target.kind, targetUserID = target.peerID, ref = target.ref,
                reason = reason.rawValue, detail = ContentReportDetail.payload(detail),
            )
        }
    } catch (error: Throwable) {
        if (generation != context.generation) return false
        isSendingReport = false
        BlockReportRules.notice(blockFailure(error), BlockReportAction.report)?.let { reportNotice = it }
        return false
    }
    if (generation != context.generation) return false
    isSendingReport = false
    // 함수가 없는 서버(group 인데 묶음이 덜 올라간 창) — 사람 신고로 한 번 접는다.
    if (response == null) return submitReport(target.peerID, reason, detail, null, alsoBlock)
    val notice = DuelReportRoute.notice(response.status)
    if (notice != null) {
        reportNotice = notice
        return false
    }
    // report_target 에는 차단 칸이 없다 — 확인을 지난 시트의 '신고하면서 차단'이므로 차단 문을 바로 부른다(낙관적으로 숨긴다).
    if (alsoBlock) blockPeer(target.peerID)
    blockNotice = BlockReportText.reportSentNotice
    blockNoticeIsError = false
    return true
}
