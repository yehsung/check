// 원본: Sources/CheckMobileKit/Messages/MessagesBlockStore.swift @ 1b8260d
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.blockUser
import com.yehsung.aingcheck.core.net.fetchBlocks
import com.yehsung.aingcheck.core.net.reportContent
import com.yehsung.aingcheck.core.net.reportTarget
import com.yehsung.aingcheck.core.net.unblockUser
import com.yehsung.aingcheck.core.rules.text.BlockReportAction
import com.yehsung.aingcheck.core.rules.text.BlockReportFailure
import com.yehsung.aingcheck.core.rules.text.BlockReportRules
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.rules.text.ContentReportDetail
import com.yehsung.aingcheck.core.rules.text.GroupReportRules
import com.yehsung.aingcheck.core.rules.text.GroupReportText
import com.yehsung.aingcheck.core.rules.text.ServiceErrorFacts
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RPCStatusWords
import com.yehsung.aingcheck.core.wire.models.ReportTargetKind
import kotlinx.coroutines.launch

/*
 * 차단·신고 동작(SPEC-block-report 작업 P). 상태는 [MessagesStore] 본체에, 문구·규칙은 코어 `BlockReportRules`(맥과 한 벌)에 있다.
 *
 * ── 이 확장이 지키는 것 ──
 * ① **차단 직후 화면은 서버를 기다리지 않는다.** 확인 시트를 지나면 그 상대를 곧바로 숨기고 대화·목록·배지·사람 찾기에서 사라진다.
 *    실패하면 숨김을 되돌리고 목록 위에 이유 한 줄을 세운다 — **대화는 그대로 돌아온다.**
 * ② **확인 없이는 차단하지 않는다.** [blockPeer] 를 부르는 곳은 확인 시트 하나다(화면 갈래 W3-a 가 지킨다).
 * ③ **서버가 아직 없는 창**에서는 "고장"이 아니라 "아직"이라고 말한다(`BlockReportText.serverNotReady`).
 * ④ 세대 가드: 로그아웃 뒤 도착한 응답은 다음 계정의 숨김·목록·문구를 건드리지 않는다.
 */
// INV-MessagesBlockStore-ca3a6fda 이식: 신고 본문은 사람이 쓴 문장이다 — 이 파일(과 모듈)에 로그(print · Logger)를 두지 않는다.

/** Swift `BlockReportRules.classify(Error)` 의 앞단 — 전선 오류를 규칙이 읽는 사실로(rules 는 net 을 볼 수 없다). */
fun serviceErrorFacts(error: Throwable): ServiceErrorFacts {
    if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return ServiceErrorFacts.cancelled
    val serviceError = error as? SupabaseWorkServiceError ?: return ServiceErrorFacts.notServiceError
    return when (serviceError) {
        SupabaseWorkServiceError.DatabaseSchemaMissing -> ServiceErrorFacts.databaseSchemaMissing
        is SupabaseWorkServiceError.InvalidResponse -> ServiceErrorFacts.invalidResponse(serviceError.statusCode)
        is SupabaseWorkServiceError.RateLimited -> ServiceErrorFacts.rateLimited
        else -> ServiceErrorFacts.otherServiceError
    }
}

internal fun blockFailure(error: Throwable): BlockReportFailure = BlockReportRules.classify(serviceErrorFacts(error))

/** 한 사람을 차단한다(확인 시트가 부르는 유일한 문). 낙관적으로 숨기고 왕복을 띄운다 — 화면은 성공을 기다리지 않는다. */
fun MessagesStore.blockPeer(peerID: String) {
    if (!isSignedIn || peerID.isEmpty() || peerID == context.sessionStore.userID) return
    if (blockingPeerID != null) return
    val generation = context.generation
    blockNotice = null
    blockNoticeIsError = false
    blockingPeerID = peerID
    // 숨기는 즉시 묶음·배지·점·사람 찾기에서 사라진다(`visibleHistory` 한 곳이 거른다). 읽음 표시도 더 올라가지 않는다.
    hiddenBlockedPeerIDs = hiddenBlockedPeerIDs + peerID
    val service = context.service
    scope.launch {
        try {
            context.withSessionRetry { session -> service.blockUser(session.accessToken, peerID) }
            if (generation != context.generation) return@launch
            blockingPeerID = null
            // 차단 목록 화면은 다음에 설 때 서버에서 다시 받는다(지어내 넣지 않는다 — 별명·시각을 모른다).
            blocksLoaded = false
            onPeerBlocked?.invoke(peerID)
        } catch (error: Throwable) {
            if (generation != context.generation) return@launch
            blockingPeerID = null
            val failure = blockFailure(error)
            // 되돌리기: 숨긴 대화가 그대로 돌아온다.
            hiddenBlockedPeerIDs = hiddenBlockedPeerIDs - peerID
            BlockReportRules.notice(failure, BlockReportAction.block)?.let {
                blockNotice = it
                blockNoticeIsError = true
            }
        }
    }
}

/**
 * 〔판 15 · 배너 ··· §2-3〕 결과 한 줄을 화면 뿌리로 옮긴다 — 배너에서 연 신고 · 차단의 결과는 셸 토스트가 그리므로 메시지 탭 안에서 또 보이지 않게
 * 스토어 문구를 비우고 돌려준다(글 · 오류인가). 문구가 없으면 null.
 */
fun MessagesStore.takeBlockNotice(): Pair<String, Boolean>? {
    val text = blockNotice ?: return null
    val isError = blockNoticeIsError
    blockNotice = null
    blockNoticeIsError = false
    return text to isError
}

/** 차단 목록의 [차단 해제]. 성공하면 목록에서 그 줄을 빼고 숨김도 푼다. */
fun MessagesStore.unblock(userID: String) {
    if (!isSignedIn || userID.isEmpty() || userID in unblockingUserIDs) return
    val generation = context.generation
    blockedListNotice = null
    unblockingUserIDs = unblockingUserIDs + userID
    val service = context.service
    scope.launch {
        try {
            context.withSessionRetry { session -> service.unblockUser(session.accessToken, userID) }
            if (generation != context.generation) return@launch
            unblockingUserIDs = unblockingUserIDs - userID
            blockedPeople = blockedPeople.filter { it.userID != userID }
            // 숨김을 푼다 — 서버가 다시 내려 주는 이력에 그 사람의 대화가 있으면 목록에 돌아온다.
            hiddenBlockedPeerIDs = hiddenBlockedPeerIDs - userID
            requestActivityRefresh(includeHistory = true)
            loadDirectory(force = true)
        } catch (error: Throwable) {
            if (generation != context.generation) return@launch
            unblockingUserIDs = unblockingUserIDs - userID
            BlockReportRules.notice(blockFailure(error), BlockReportAction.unblock)?.let { blockedListNotice = it }
        }
    }
}

/** 차단 목록 조회(`list_blocks`). 서버가 함수를 모르면 **빈 목록 + "아직 준비되지 않았어요"** 다. */
fun MessagesStore.loadBlocks(force: Boolean = false) {
    if (!isSignedIn || blocksLoading) return
    if (!force && blocksLoaded) return
    val generation = context.generation
    blocksLoading = true
    blocksFailed = false
    val service = context.service
    scope.launch {
        try {
            val rows = context.withSessionRetry { session -> service.fetchBlocks(session.accessToken) }
            if (generation != context.generation) return@launch
            blocksLoading = false
            blockedPeople = rows
            blocksLoaded = true
            blocksFailed = false
            blocksServerNotReady = false
        } catch (error: Throwable) {
            if (generation != context.generation) return@launch
            blocksLoading = false
            when (blockFailure(error)) {
                BlockReportFailure.cancelled -> return@launch
                BlockReportFailure.serverNotReady -> {
                    blockedPeople = emptyList()
                    blocksLoaded = true
                    blocksServerNotReady = true
                }
                BlockReportFailure.network, BlockReportFailure.rejected -> blocksFailed = true
            }
        }
    }
}

/** 차단 목록 화면이 섰다(스로틀 없음). */
fun MessagesStore.blockedListDidAppear() {
    blockedListNotice = null
    loadBlocks(force = true)
}

/**
 * 〔판 10 · WP-17〕 신고 시트 대상 넓히기(kind · ref · team — 계약 §3-11 `report_target` · §13-6 J · §13-7). 사람 · 메시지 신고([MessagesStore.submitReport] 의
 * `route` 없음)는 두 모드 모두 `report_content` 그대로이고, 이 값이 있으면 **group 모드에서만** `report_target(p_kind, p_reason, p_target_user = 그 사람,
 * p_ref, p_team_id)` 로 보낸다(가정 A-25 — legacy 는 `report_content` 만). [ref] · [teamID] 는 값이 있을 때만 키(§13-6 J).
 */
data class ReportRoute(val kind: String, val ref: String? = null, val teamID: String? = null) {
    companion object {
        /** 그 사람과 둔 판(오목 채팅 서랍 ⋯ 등) — p_ref = 판 id(소문자 uuid · §13-7 '대결 p_ref'). */
        fun duelMatch(matchID: String): ReportRoute = ReportRoute(ReportTargetKind.duelMatch, matchID.lowercase())
    }
}

/**
 * 〔판 10 · WP-17〕 신고 응답 status → 시트 한 줄(null = 보냈다). report_content · report_target 이 같은 낱말을 쓴다(§13-6 J — + invalid).
 * 〔다듬기 3〕 이 표는 **report_content 길**(legacy · 1:1 사람 · 메시지 신고)만 쓴다 — report_target 길(group)의 문구는 [GroupReportText] 표다.
 */
object MessagesReportRules {
    /**
     * - `ok` · **status 를 못 읽음(null)** → 보냈다(2xx 본문 모양이 성공을 실패로 만들지 않는다 — 판 9 는 본문을 통째로 버렸다).
     * - `rate_limit` → '오늘은 더 신고할 수 없어요'(**성공 문구는 뜨지 않는다** — 판 9 결함).
     * - `invalid` → 메시지 · 판 · 방을 실었으면 '이미 사라진 글이에요', 사람만이면 '이미 떠났거나 신고할 수 없는 사람이에요'.
     * - `invalid_reason` · `too_long` → 시트의 그 칸 문구. 그 밖(unauthorized · 모르는 낱말) → 일반 실패.
     */
    fun notice(status: String?, carriesSubject: Boolean): String? {
        if (status == null) return null
        return when (RPCStatus.recognized(status, RPCStatusWords.reportTarget)) {
            RPCStatus.ok -> null
            RPCStatus.rateLimit -> BlockReportText.reportRateLimited
            RPCStatus.invalid -> if (carriesSubject) BlockReportText.reportTargetGone else BlockReportText.reportPersonGone
            RPCStatus.invalidReason -> BlockReportText.reportReasonRequired
            RPCStatus.tooLong -> BlockReportText.reportDetailOverflow(ContentReportDetail.maxLength)
            else -> BlockReportRules.notice(com.yehsung.aingcheck.core.rules.text.BlockReportFailure.rejected, BlockReportAction.report)
        }
    }

    /** group 이고 넓힌 대상이 있으면 `report_target`, 아니면 `report_content`(가정 A-25). */
    fun usesReportTarget(isGroupMode: Boolean, route: ReportRoute?): Boolean = isGroupMode && route != null
}

/** 정지된 계정이면 신고 시트 대신 제보 탭(계약 §3-11 '정지된 사람: 개인 기능 + 제보 탭만' · WBS WP-17). 시트 셋(1:1 · 대결 · 대화방)이 이 값을 본다. */
val MessagesStore.reportOpensFeedbackInstead: Boolean get() = isSendSuspended

/**
 * 신고 한 건. 보냈으면 true — 화면은 그때만 시트를 닫는다. 실패하면 시트를 **열어 둔 채** 이유 한 줄을 세운다(사용자가 쓴 글이 사라지지 않게).
 *  · `report_content`(사람 · 메시지 — 두 모드): `alsoBlock` 이면 서버가 같은 트랜잭션에서 차단까지 한다.
 *  · 〔판 10 · WP-17〕 [route] 가 있고 group 모드면 `report_target`. 거기에는 차단 칸이 없어 '신고하면서 차단'은 **신고가 받아들여진 뒤** `block_user` 를
 *    따로 부른다(§13-7 '신고는 차단보다 먼저' — 차단한 뒤에는 profile 신고가 invalid). 함수가 없는 서버(PGRST202)면 `report_content` 로 한 번 접는다.
 *  · 〔판 10 · WP-17〕 응답 status 를 읽는다 — `rate_limit` · `invalid` 등은 거절이다(판 9 는 본문을 버려 '신고를 접수했어요'를 띄웠다). 거절이면 차단도 하지 않는다.
 *  · 〔다듬기 3〕 report_target 길(group)은 그룹 길 신고 한 벌을 따른다: 직접 적기는 '기타'일 때만 싣고(200자 — 넘치면 보내지 않음) · 결과 문구는
 *    [GroupReportText] 표(ok '신고를 받았어요 · 운영자가 확인해요' …). report_content 길(legacy · 1:1)의 문구는 판 9 그대로(Swift 골든).
 *  · 정지된 계정은 보내지 않는다(시트가 제보 탭 안내로 바뀐다 — [reportOpensFeedbackInstead]).
 */
suspend fun MessagesStore.submitReport(
    peerID: String,
    reason: ContentReportReason?,
    detail: String,
    messageID: String?,
    alsoBlock: Boolean,
    route: ReportRoute? = null,
): Boolean {
    if (!isSignedIn || peerID.isEmpty() || isSendingReport) return false
    if (reportOpensFeedbackInstead) {
        reportNotice = BlockReportText.reportSuspended
        return false
    }
    if (reason == null) {
        reportNotice = BlockReportText.reportReasonRequired
        return false
    }
    val groupPath = route != null && MessagesReportRules.usesReportTarget(isGroupMode, route)
    // 〔다듬기 3〕 group 길은 '기타'일 때만 직접 적기를 잰다 · 싣는다(숨은 칸의 글은 보내지 않는다). legacy 길은 판 9 그대로.
    if (groupPath) {
        GroupReportRules.overflowNotice(reason, detail)?.let {
            reportNotice = it
            return false
        }
    } else if (!ContentReportDetail.isWithinLimit(detail)) {
        reportNotice = BlockReportText.reportDetailOverflow(ContentReportDetail.maxLength)
        return false
    }
    val generation = context.generation
    isSendingReport = true
    reportNotice = null
    val service = context.service
    val payload = if (groupPath) GroupReportRules.detailPayload(reason, detail) else ContentReportDetail.payload(detail)
    // ── report_target(group + 넓힌 대상) ──
    if (route != null && groupPath) {
        val response = try {
            context.withSessionRetry { session ->
                service.reportTarget(
                    session.accessToken, kind = route.kind, targetUserID = peerID, ref = route.ref, teamID = route.teamID,
                    reason = reason.rawValue, detail = payload,
                )
            }
        } catch (error: Throwable) {
            if (generation != context.generation) return false
            isSendingReport = false
            GroupReportText.failure(blockFailure(error))?.let { reportNotice = it }
            return false
        }
        if (generation != context.generation) return false
        if (response != null) {
            isSendingReport = false
            GroupReportText.refusal(response.status)?.let {
                reportNotice = it
                return false
            }
            // 신고가 받아들여진 뒤에만 차단한다(확인을 지난 시트의 '신고하면서 차단' — 낙관적으로 숨기고 block_user 를 띄운다).
            if (alsoBlock) blockPeer(peerID)
            blockNotice = GroupReportText.done
            blockNoticeIsError = false
            return true
        }
        // 함수가 없는 서버(group 인데 묶음이 덜 올라간 창) — 사람 신고로 한 번 접는다(신고가 사라지지 않게).
    }
    // ── report_content(사람 · 메시지) ──
    return try {
        val response = context.withSessionRetry { session ->
            service.reportContent(session.accessToken, peerID, reason, payload, messageID, alsoBlock)
        }
        if (generation != context.generation) return false
        isSendingReport = false
        MessagesReportRules.notice(response.status, carriesSubject = !messageID.isNullOrEmpty())?.let {
            // 거절(rate_limit · invalid …) — 서버는 차단도 하지 않았다(상한 · 대상 검사가 넣기 · 차단보다 앞선다). 시트는 열린 채.
            reportNotice = it
            return false
        }
        if (alsoBlock) {
            if (response.blocked == false) {
                // 〔WP-17 검토〕 신고는 받아들였는데 서버가 '차단 안 함'이라 말했다 — 숨긴 척하지 않고 차단 문을 따로 부른다(실패면 숨김을 되돌리고 이유 한 줄).
                blockPeer(peerID)
            } else {
                // 서버가 이미 차단했다(또는 본문을 못 읽은 2xx — 판 9 관용) — 화면도 같은 순간에 걷어낸다.
                hiddenBlockedPeerIDs = hiddenBlockedPeerIDs + peerID
                blocksLoaded = false
            }
        }
        blockNotice = BlockReportText.reportSentNotice
        blockNoticeIsError = false
        true
    } catch (error: Throwable) {
        if (generation != context.generation) return false
        isSendingReport = false
        BlockReportRules.notice(blockFailure(error), BlockReportAction.report)?.let { reportNotice = it }
        false
    }
}

/**
 * 〔판 10 · 다듬기 3〕 사람 신고 — 그룹 화면 사람별 순위 줄(내 줄 빼고)의 사람 시트 [신고] · [신고하고 차단](아이폰 1.0.20 GroupPersonSheet).
 * `report_target(p_kind='profile', p_reason, p_target_user, p_detail)` — **`p_ref` · `p_team_id` 는 싣지 않는다**(초안 profile 갈래가 쓰지 않는다).
 *  · 이유는 서버 넷 · '기타'일 때만 직접 적기(200자 — 넘치면 보내지 않고 '자세한 내용은 200자까지예요', 자르지 않는다) · 빈 글은 null.
 *  · [alsoBlock]([신고하고 차단]) 이면 **신고가 ok 로 돌아온 뒤에만** [blockPeer] 를 부른다(§13-7 '신고는 차단보다 먼저' — 차단한 뒤엔 그 사람에게 닿지 않아
 *    신고가 invalid). 신고가 거절되거나 실패하면 차단하지 않는다.
 *  · 결과 문구는 [GroupReportText] 표. 정지된 계정은 보내지 않는다(시트는 제보 탭 안내 — [reportOpensFeedbackInstead]).
 *  · 함수가 없는 서버면 보내지 않고 '잠시 뒤 다시 시도해 주세요'(사람 시트는 group 모드 화면에만 선다 — 옛 길로 접지 않는다).
 * 보냈으면 true — 시트는 그때만 닫는다.
 */
suspend fun MessagesStore.submitProfileReport(peerID: String, reason: ContentReportReason?, detail: String, alsoBlock: Boolean): Boolean {
    if (!isSignedIn || peerID.isEmpty() || isSendingReport) return false
    if (peerID.lowercase() == context.sessionStore.userID?.lowercase()) return false
    if (reportOpensFeedbackInstead) {
        reportNotice = BlockReportText.reportSuspended
        return false
    }
    if (reason == null) {
        reportNotice = BlockReportText.reportReasonRequired
        return false
    }
    GroupReportRules.overflowNotice(reason, detail)?.let {
        reportNotice = it
        return false
    }
    val generation = context.generation
    isSendingReport = true
    reportNotice = null
    val service = context.service
    val payload = GroupReportRules.detailPayload(reason, detail)
    val response = try {
        context.withSessionRetry { session ->
            service.reportTarget(session.accessToken, kind = ReportTargetKind.profile, targetUserID = peerID, reason = reason.rawValue, detail = payload)
        }
    } catch (error: Throwable) {
        if (generation != context.generation) return false
        isSendingReport = false
        GroupReportText.failure(blockFailure(error))?.let { reportNotice = it }
        return false
    }
    if (generation != context.generation) return false
    isSendingReport = false
    val refusal = if (response == null) GroupReportText.retryLater else GroupReportText.refusal(response.status)
    if (refusal != null) {
        reportNotice = refusal
        return false
    }
    // 신고가 받아들여졌다 — 이제야 차단한다(낙관적으로 숨기고 block_user 를 띄운다 · 실패하면 숨김을 되돌리고 이유 한 줄).
    if (alsoBlock) blockPeer(peerID)
    blockNotice = GroupReportText.done
    blockNoticeIsError = false
    return true
}

/** 신고 시트가 닫혔다 — 실패 문구를 비운다. */
fun MessagesStore.reportSheetDidDisappear() {
    reportNotice = null
}
