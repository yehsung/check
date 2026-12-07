// 계약: server-contract.md §3-11 report_target · §13-6 J · §13-7(11-26 '신고는 차단보다 먼저') · 서버 초안 20261127100500_g1_05_social_rpc.sql(report_target 본문)
// 맞춤: 아이폰 1.0.20(ios-1020-restructure 0227aae8) · restructure-1125/r4/mobile-1126-2344/report-profile-alignment.md
package com.yehsung.aingcheck.core.rules.text

import com.yehsung.aingcheck.core.wire.messages.GroupPhotoPath
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.core.wire.models.ReportTargetKind
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RPCStatusWords

/*
 * 〔판 10 · 다듬기 3〕 그룹 길 신고(`report_target` — 그룹 이름 · 그룹 대화방 글 · 사람 'profile' · 대결 판 · 대기방)의 한 벌.
 *
 * - 이유는 서버 CHECK 넷(`spam` · `harassment` · `inappropriate` · `other`)만 — 1:1 신고 [ContentReportReason] 그대로(화면 글자도 같다).
 * - '기타'를 고르면 직접 적기 칸. 눈금은 1:1 신고와 같은 [ContentReportDetail](유니코드 스칼라 = 서버 char_length) 200 — 넘치면 **보내지 않고**
 *   '자세한 내용은 200자까지예요'(잘라 보내지 않는다). 보이는 글자가 없으면 null. 다른 이유면 상세를 싣지 않는다.
 * - 결과 문구는 아래 표 하나(아이폰과 같은 글자). **이 글자는 group 모드 길에서만 쓴다**(대표 DV-09) — legacy `report_content` 길은
 *   판 9 문구([BlockReportText] — Swift 골든이 잠근다) 그대로다.
 *
 * INV-BlockReportRules-6d651a0c 와 같은 약속: 신고 자유 입력은 사람이 쓴 문장이다 — 이 파일에 로그를 두지 않는다(길이만 잰다).
 */

object GroupReportText {
    // ── 시트 제목(아이폰 GroupsText)
    const val groupTitle = "이 그룹을 신고할까요?"
    const val messageTitle = "이 글을 신고할까요?"
    fun profileTitle(name: String): String = "${name}님을 신고할까요?"

    // ── 시트 몸통
    const val detailPlaceholder = "직접 적기"
    val detailOverflow: String = BlockReportText.reportDetailOverflow(ContentReportDetail.maxLength)
    const val send = "신고하기"
    const val sending = BlockReportText.reportSending

    // ── 사람 시트(그룹 사람별 순위 줄 — 내 줄 빼고)
    const val sendMessage = "메시지 보내기"
    const val report = "신고"
    const val block = "차단"
    const val reportAndBlock = "신고하고 차단"
    /** [신고하고 차단] 시트의 단추 위 한 줄(1:1 신고의 차단 설명과 같은 뒤 절). */
    const val reportAndBlockNote = "신고한 뒤 차단해요 · 차단하면 서로 메시지를 주고받을 수 없어요"

    // ── 결과(서버 status → 한 줄)
    const val done = "신고를 받았어요 · 운영자가 확인해요"
    const val rateLimited = BlockReportText.reportRateLimited
    /** `invalid`(닿을 수 없는 사람 · 안 보이는 그룹 · 사라진 글 등 — read-spec §1-4 공통 문구). */
    const val invalid = "지금은 할 수 없어요"
    /** 그 밖(invalid_reason · too_long · unauthorized · 모르는 낱말 · 본문 없음). */
    const val retryLater = "잠시 뒤 다시 시도해 주세요"

    /** `report_target` 응답 status → 한 줄. */
    fun result(status: String?): String = when (RPCStatus.recognized(status, RPCStatusWords.reportTarget)) {
        RPCStatus.ok -> done
        RPCStatus.rateLimit -> rateLimited
        RPCStatus.invalid -> invalid
        else -> retryLater
    }

    /** 거절이면 그 한 줄, `ok` 면 null(보냈다). */
    fun refusal(status: String?): String? = if (RPCStatus.isOK(status)) null else result(status)

    /** 던져진 오류(왕복 실패) → 한 줄. 취소는 말하지 않는다 · 연결 문제는 1:1 과 같은 '연결을 확인…' · 그 밖은 [retryLater]. */
    fun failure(failure: BlockReportFailure): String? = when (failure) {
        BlockReportFailure.cancelled -> null
        BlockReportFailure.network -> BlockReportRules.notice(BlockReportFailure.network, BlockReportAction.report)
        BlockReportFailure.serverNotReady, BlockReportFailure.rejected -> retryLater
    }
}

object GroupReportRules {
    /** 서버가 받는 이유 넷(이 순서로 그린다). */
    val reasons: List<ContentReportReason> = ContentReportReason.entries

    /** 화면 글자(1:1 신고 · 운영자 화면과 같다). */
    fun label(reason: ContentReportReason): String = reason.label

    /** '기타'면 직접 적기 칸이 선다. */
    fun showsDetail(reason: ContentReportReason?): Boolean = reason == ContentReportReason.other

    /** 직접 적기가 상한 안인가(칸이 없는 이유면 늘 참 — 숨은 글은 보내지 않는다). */
    fun isDetailWithinLimit(reason: ContentReportReason?, raw: String): Boolean = !showsDetail(reason) || ContentReportDetail.isWithinLimit(raw)

    /** 넘쳤으면 '자세한 내용은 200자까지예요', 아니면 null. */
    fun overflowNotice(reason: ContentReportReason?, raw: String): String? = if (isDetailWithinLimit(reason, raw)) null else GroupReportText.detailOverflow

    /** 보낼 `p_detail` — '기타'일 때만, 보이는 글자가 없으면 null. **자르지 않는다**(넘친 글은 [isDetailWithinLimit] 가 먼저 막는다). */
    fun detailPayload(reason: ContentReportReason?, raw: String): String? = if (showsDetail(reason)) ContentReportDetail.payload(raw) else null

    /** 이유를 골랐고 · 보내는 중이 아니고 · 직접 적기가 상한 안. */
    fun canSubmit(reason: ContentReportReason?, raw: String, isSending: Boolean): Boolean =
        reason != null && !isSending && isDetailWithinLimit(reason, raw)

    /** 직접 적기 칸 눈금 'n/200'(1:1 신고와 같은 셈 — 유니코드 스칼라). */
    fun counterText(raw: String): String = "${ContentReportDetail.length(raw)}/${ContentReportDetail.maxLength}"

    /**
     * 〔판 13 · 그룹 사진 CONTRACT §2-6 · §8-5-2 · §8-5-3 · §8-7〕 그룹 신고에서 고를 것. 둘이면 '무엇을 신고할까요?' 고르기, 하나면 그 시트로 바로, 없으면
     * 입구(깃발 · 줄)를 세우지 않는다.
     * - [nameReportable] = 이름을 신고할 수 있나(이름 가린 줄 · 그룹장 자기 그룹이면 거짓 — 서버가 늘 invalid).
     * - [photoGateOpen] = `features.team_photo` 가 열렸고 그 자리가 사진 신고를 받는 자리인가(공개 찾기 · 리그의 내 그룹 줄은 거짓).
     * - [photoMine] = 그 사진을 내가 올렸다(`team_mine.photo_mine`). 역할로 넓게 빼지 않는다 — 그룹장이 부그룹장이 올린 사진을 신고할 수 있다.
     */
    fun targets(nameReportable: Boolean, photoPath: String?, photoGateOpen: Boolean, photoMine: Boolean): List<GroupReportTarget> = buildList {
        if (nameReportable) add(GroupReportTarget.Name)
        if (photoGateOpen && GroupPhotoPath.isServerShaped(photoPath) && !photoMine) add(GroupReportTarget.Photo)
    }
}

/** 〔판 13 · 그룹 사진〕 그룹 신고의 대상(서버 `p_kind`). */
enum class GroupReportTarget(val kind: String) {
    Name(ReportTargetKind.teamName),
    Photo(ReportTargetKind.teamPhoto),
    ;

    companion object {
        fun ofKind(kind: String?): GroupReportTarget? = entries.firstOrNull { it.kind == kind }
    }
}
