// 원본: Sources/CheckMobileKit/Messages/MessagesRules.swift @ 1b8260d (+ Components/MobileComponentModels.swift:41-49 PresenceStatus)
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.foundation.platform.Collation
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.rules.format.roundedHalfAwayFromZero
import com.yehsung.aingcheck.core.rules.text.AingStickerText
import com.yehsung.aingcheck.core.rules.text.ChatMarkdown
import com.yehsung.aingcheck.core.rules.text.Graphemes
import com.yehsung.aingcheck.core.rules.text.MessageBody
import com.yehsung.aingcheck.core.rules.text.MessageHistoryReadSnapshot
import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.rules.text.MessageOptimisticRead
import com.yehsung.aingcheck.core.rules.text.MessageThread
import com.yehsung.aingcheck.core.rules.text.ChatListTime
import com.yehsung.aingcheck.core.rules.text.MessageThreadBuilder
import com.yehsung.aingcheck.core.rules.text.MessageUnreadRules
import com.yehsung.aingcheck.core.rules.text.MessageUnreadSummarySnapshot
import com.yehsung.aingcheck.core.rules.text.StatusMessage
import com.yehsung.aingcheck.core.rules.text.TextScalars
import com.yehsung.aingcheck.core.wire.CenterLabel
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftURL
import com.yehsung.aingcheck.core.wire.messages.MessageThreadSummary
import com.yehsung.aingcheck.core.wire.models.MessagePokeLogEntry
import com.yehsung.aingcheck.core.wire.models.MessageSendOutcome
import com.yehsung.aingcheck.core.wire.models.MessageUnreadSummary
import com.yehsung.aingcheck.core.wire.models.PokeDirectoryEntry
import com.yehsung.aingcheck.core.wire.models.PokeDirectoryRow
import com.yehsung.aingcheck.core.wire.models.sortedForPokeDisplay
import kotlin.math.abs
import kotlinx.datetime.TimeZone

/*
 * 메시지 탭의 **순수 규칙**(SPEC-ios §3.3 · SPEC-ios-build D4). 스토어와 화면이 같은 표를 읽고, 시험이 헤드리스로 잰다.
 *
 * 코어(W1-c `MessageRules`)에 이미 있는 것 — 묶기·정렬·날짜 구분선·안 읽음 상대·읽음 경계·안내 문구 — 은 **그대로 부른다.**
 * 여기 있는 것은 폰 화면만의 규칙이다: 탭 배지 숫자 · 보내는 중 말풍선 정리 · 입력 카운터 · 사람 찾기 · 대화 줄 모양 · 바닥 따라가기.
 * 달력은 언제나 KST 다([MessagesTime.kst] — Swift `MobileRelativeTime.kst`).
 */
// INV-MessagesRules-6c27a9b4 이식: 이 파일(과 이 모듈)에는 로그(print · Logger)가 없다 — 메시지 본문은 사람이 쓴 문장이다.

/** 요약 한 번의 사실(Swift `MessageUnreadSummarySnapshot` — 개수까지 든 전선 요약). W1-c 규칙에는 [forRules] 로 넘긴다. */
data class MessagesSummarySnapshot(val serial: Int, val summary: MessageUnreadSummary) {
    val forRules: MessageUnreadSummarySnapshot get() = MessageUnreadSummarySnapshot(serial, summary.unreadPeerIDs)
}

// ---------------------------------------------------------------- 탭 배지 숫자

object MessagesBadgeRules {
    /**
     * 안 읽은 **메시지 수**(탭 배지). 판정 재료와 선택 규칙은 `MessageUnreadRules.unreadPeerIDs` 와 **같다** —
     * 서버 스냅샷(이력의 읽음 칸 · 요약) 중 더 나중에 띄운 쪽, 그 스냅샷이 모르는 낙관 읽음은 뺀다.
     * 그래서 "점이 하나라도 있다 ⇔ 숫자 > 0" 이 늘 성립한다.
     */
    fun unreadCount(
        history: List<MessageEntry>,
        historySnapshot: MessageHistoryReadSnapshot?,
        summary: MessagesSummarySnapshot?,
        optimistic: Map<String, MessageOptimisticRead>,
        legacyStamps: Map<String, Double>,
    ): Int = unreadCountsByPeerAll(history, historySnapshot, summary, optimistic, legacyStamps, dropZero = false).values.sum()

    /**
     * 상대별 안 읽은 메시지 수(목록 줄 오른쪽 개수 배지). [unreadCount] 와 **같은 갈래 · 같은 재료**다: 값의 합 = [unreadCount],
     * 키 ⊆ `MessageUnreadRules.unreadPeerIDs`. 0 인 상대는 넣지 않는다.
     */
    fun unreadCountsByPeer(
        history: List<MessageEntry>,
        historySnapshot: MessageHistoryReadSnapshot?,
        summary: MessagesSummarySnapshot?,
        optimistic: Map<String, MessageOptimisticRead>,
        legacyStamps: Map<String, Double>,
    ): Map<String, Int> = unreadCountsByPeerAll(history, historySnapshot, summary, optimistic, legacyStamps, dropZero = true)

    private fun unreadCountsByPeerAll(
        history: List<MessageEntry>,
        historySnapshot: MessageHistoryReadSnapshot?,
        summary: MessagesSummarySnapshot?,
        optimistic: Map<String, MessageOptimisticRead>,
        legacyStamps: Map<String, Double>,
        dropZero: Boolean,
    ): Map<String, Int> {
        val counts = LinkedHashMap<String, Int>()
        val useHistory = when {
            historySnapshot == null && summary == null -> {
                for (peer in MessageUnreadRules.legacyUnreadPeerIDs(history, legacyStamps)) {
                    val stamp = legacyStamps[peer]
                    val count = history.count { entry ->
                        entry.peerUserID == peer && !entry.isMine && (stamp == null || entry.createdAt > stamp)
                    }
                    if (count > 0) counts[peer] = count
                }
                return counts
            }
            summary == null -> true
            historySnapshot == null -> false
            else -> historySnapshot.serial > summary.serial
        }
        if (useHistory && historySnapshot != null) {
            val order = MessageUnreadRules.effectiveOrder(history, historySnapshot.serverOrder)
            for (entry in history) {
                if (entry.isMine || entry.isUnread != true) continue
                val record = optimistic[entry.peerUserID]
                if (record != null && !record.isKnown(historySnapshot.serial) && MessageUnreadRules.isCovered(entry, record, order)) continue
                counts[entry.peerUserID] = (counts[entry.peerUserID] ?: 0) + 1
            }
            return counts
        }
        summary ?: return counts
        for (peer in summary.summary.peers) {
            if (dropZero && peer.count <= 0) continue
            val record = optimistic[peer.peerUserID]
            if (record != null && !record.isKnown(summary.serial)) continue
            counts[peer.peerUserID] = (counts[peer.peerUserID] ?: 0) + peer.count.toInt()
        }
        return counts
    }
}

// ---------------------------------------------------------------- 보내는 중 말풍선

/**
 * 보내기 버튼을 누른 순간부터 서버 이력이 그 말을 들고 올 때까지 대화 끝에 서는 **자리 말풍선**.
 * 이력(`history`)과 따로 살고 화면만 끝에 붙여 그린다 — 읽음 경계·안 읽음 계산·정렬은 이 값을 모른다.
 */
data class MessagesPendingOutgoing(
    val id: String,
    val peerUserID: String,
    /** 정규화한 본문(`MessageBody.validate` 의 ok 값 — 서버로 보낸 그 글자). */
    val body: String,
    val createdAt: SwiftDate,
    val state: State,
    /** 〔판 16 다음 · 답장〕 답장으로 보내는 중이면 기기가 쥔 원글 요약(보내는 중 말풍선이 곧바로 원글을 그린다 · 보낸 뒤엔 서버 값이 이긴다). */
    val replyTo: com.yehsung.aingcheck.core.wire.models.ChatReplyTo? = null,
) {
    sealed interface State {
        /** 〔판 20 · 대표 #d_slXtli4QPfdV〕 앞 글의 답을 기다리는 중(아직 안 나갔다). 화면은 [sending] 과 같다. */
        data object queued : State

        /** 서버 왕복 중. */
        data object sending : State

        /** 〔판 20〕 보내지 못했다 — 줄은 남고 느낌표 · [다시 보내기]. 다시 보내도 같은 번호([id])다. */
        data object failed : State

        /** 서버가 받았다(ok). 번호는 응답을 받은 순간의 일련번호 — 그보다 **나중에 띄운** 이력이 반영되면 사라진다. */
        data class sent(val settledSerial: Int) : State
    }
}

object MessagesPendingRules {
    /** 본문이 같은 새 서버 행을 "그 자리 말풍선의 진짜 행"으로 볼 시각 창(초). */
    const val bodyMatchWindowSeconds: Double = 600.0

    /**
     * 이력 응답(`appliedSerial` 로 띄운 것)을 반영한 뒤 남길 자리 말풍선.
     *  1. 응답을 받은 뒤(`sent`)에 띄운 이력이 반영됐으면 → 서버가 그 말을 안다. 지운다.
     *  2. 이번 응답에 **처음 나타난** 내 말(같은 상대 · 같은 본문 · 시각 창 안)이 있으면 → 그 행이 진짜다. 하나씩 짝지어 지운다.
     *  3. 나머지는 남긴다.
     */
    fun reconcile(
        pending: List<MessagesPendingOutgoing>,
        previousHistoryIDs: Set<String>,
        applied: List<MessageEntry>,
        appliedSerial: Int,
    ): List<MessagesPendingOutgoing> {
        if (pending.isEmpty()) return emptyList()
        val claimed = HashSet<String>()
        val kept = ArrayList<MessagesPendingOutgoing>()
        for (item in pending) {
            val state = item.state
            // 아직 안 나간 말은 이 응답에 있을 수 없다 — 짝지으면 같은 글을 잇달아 보낼 때 뒤 글이 안 나간 채 사라진다.
            if (state == MessagesPendingOutgoing.State.queued) {
                kept += item
                continue
            }
            val match = applied.firstOrNull { entry ->
                entry.isMine && entry.peerUserID == item.peerUserID && entry.body == item.body &&
                    entry.id !in previousHistoryIDs && entry.id !in claimed &&
                    abs(entry.createdDate.timeIntervalSince(item.createdAt)) <= bodyMatchWindowSeconds
            }
            if (match != null) {
                claimed += match.id
                continue
            }
            if (state is MessagesPendingOutgoing.State.sent && appliedSerial > state.settledSerial) continue
            kept += item
        }
        return kept
    }
}

// ---------------------------------------------------------------- 보내기 결과 문구

object MessagesSendRules {
    /** 네트워크·서버 장애·함수 없음. 맥 `WorkTimerStore.sendMessage` 의 catch 문장과 **같은 글자**다. */
    const val connectionNotice = "연결이 불안정해요. 잠시 후 다시 시도해 주세요"

    /**
     * 전송 왕복이 "모호하게" 실패했는가 — 서버의 답을 못 받아 **말이 저장됐는지 모르는** 것들. 전송 실패(Swift URLError 의 Kotlin 꼴 =
     * [AuthErrorRules.isTransport] — 취소는 그 안에 없다)와 HTTP 5xx 다. 4xx·429 는 서버가 **답을 준** 것이라 넣지 않는다(429 를 되치면 장애 때 요청만 는다).
     */
    fun isAmbiguousFailure(error: Throwable): Boolean =
        (error is SupabaseWorkServiceError.InvalidResponse && error.statusCode in 500..599) || AuthErrorRules.isTransport(error)

    /** 서버 status → 입력칸 위 한 줄. 성공은 null. `flood` 는 조용한 일반 안내로 접는다(카운트다운 금지). */
    fun notice(outcome: MessageSendOutcome, maxLength: Long?): String? = when (outcome) {
        MessageSendOutcome.Ok -> null
        MessageSendOutcome.NotWorking -> MessageNoticeText.notWorking
        MessageSendOutcome.TargetNotWorking -> MessageNoticeText.targetNotWorking
        MessageSendOutcome.TargetFocused -> MessageNoticeText.targetFocused
        MessageSendOutcome.TooLong -> MessageNoticeText.tooLong(maxLength?.toInt())
        MessageSendOutcome.NotText -> MessageNoticeText.notText
        MessageSendOutcome.Blackout -> MessageNoticeText.blackout
        MessageSendOutcome.Flood, MessageSendOutcome.Invalid -> MessageNoticeText.invalid
        // 내 집중으로 거절(서버 20261108121000). iOS `MessagesSendRules.notice` 와 같은 코어 문장 — 미리 막을 때의 사유 줄과 같은 글자다.
        MessageSendOutcome.SenderFocused -> MessageNoticeText.senderFocused
        // 〔판 10 · WP-11〕 정지(두 모드) · 금칙어(group) — 미리 막을 때(MessagesSendBlock.suspended)와 같은 문장.
        MessageSendOutcome.Suspended -> MessageNoticeText.suspended
        MessageSendOutcome.ForbiddenWord -> MessageNoticeText.forbiddenWord
    }

    /**
     * 〔판 10 · WP-11〕 group 모드의 `invalid` — 그 상대가 지금 읽기만으로 보이면(can_send=false · 명부에 없음) '같은 그룹이 아니라서'. 아니면 지금 문구.
     * 서버는 그룹 밖을 '없는 사람'(invalid)으로 답하고 이유 칸을 붙이지 않는다(계약 §0-5 ③) — 이유는 클라가 아는 읽기만 사실로만 말한다.
     */
    fun notice(outcome: MessageSendOutcome, maxLength: Long?, isGroupMode: Boolean, reachable: Boolean): String? =
        if (outcome == MessageSendOutcome.Invalid && isGroupMode && !reachable) MessageNoticeText.notSameGroup else notice(outcome, maxLength)
}

/**
 * 서버의 확정 답을 못 받은 전송 하나. 같은 상대·같은 본문을 창 안에 다시 보내면 새 키 대신 이 키를 쓴다 — 앞의 것이 실은 저장됐으면 서버가
 * `duplicate` 로 걸러 한 통으로 남는다.
 */
data class MessagesUnconfirmedSend(
    val peerUserID: String,
    /** 정규화한 본문(자리 말풍선 `body` 와 같은 값). */
    val body: String,
    /** 전송 멱등 키 = 그때 자리 말풍선의 id. */
    val key: String,
    /** 마지막으로 모호하게 실패한 시각. */
    val failedAt: SwiftDate,
)

// ---------------------------------------------------------------- 입력칸

object MessagesComposerRules {
    /** 카운터를 보이기 시작하는 길이(코드포인트). */
    const val counterThreshold = 180

    /** "185/200" — 180 미만이면 null. 눈금은 `MessageBody.length`(서버 char_length 와 같은 코드포인트)다. */
    fun counterText(draft: String): String? {
        val length = MessageBody.length(draft)
        if (length < counterThreshold) return null
        return "$length/${MessageBody.maxLength}"
    }

    fun isOverflowing(draft: String): Boolean = MessageBody.length(draft) > MessageBody.maxLength

    const val placeholder = "메시지 입력"

    /** 손가락으로 누르는 자리의 최소 변(pt · HIG 44 — Android 48dp 와 화면 갈래가 맞춘다). */
    const val minimumTouchTarget: Double = 44.0
    const val sendButtonMaxDiameter: Double = 52.0
    const val sendGlyphRatio: Double = 0.4
    const val sendVisibleRatio: Double = 0.73

    data class SendButtonMetrics(val diameter: Double, val glyphSize: Double) {
        val visibleDiameter: Double get() = roundedHalfAwayFromZero(diameter * sendVisibleRatio)
        val visibleGlyphSize: Double
            get() = minOf(roundedHalfAwayFromZero(glyphSize * 0.85), roundedHalfAwayFromZero(visibleDiameter * 0.5))
    }

    fun sendButtonMetrics(scaledDiameter: Double): SendButtonMetrics {
        val scaled = if (scaledDiameter.isFinite()) scaledDiameter else minimumTouchTarget
        val diameter = minOf(maxOf(scaled, minimumTouchTarget), sendButtonMaxDiameter)
        return SendButtonMetrics(diameter, roundedHalfAwayFromZero(diameter * sendGlyphRatio))
    }

    /** [보내기]를 눌렀을 때 화면이 할 일. **한글 조합 중에는 보내지 않는다**(조합을 먼저 확정하고 다시 판정해 보낸다). */
    enum class SendAction { none, commitThenSend, send }

    fun sendAction(isComposing: Boolean, canSendCommittedDraft: Boolean): SendAction = when {
        isComposing -> SendAction.commitThenSend
        canSendCommittedDraft -> SendAction.send
        else -> SendAction.none
    }

    /**
     * 입력칸 위(또는 이모티콘 시트 안) 한 줄(판 7 · iOS 1.0.17 `noticeLine`): **집중 사유가 먼저이고 늘 뜬다**, 없으면 지난 결과 문구.
     * 집중은 상태라 지금 일이고 결과는 지난 일이다(맥 `CheckMessageView` 입력줄의 noticeLine 과 같은 순서). 한 줄만 돌려준다 — 두 줄이 서면
     * 입력줄이 자라 마지막 말풍선을 덮는다.
     */
    fun noticeLine(focus: MessagesFocusBlock?, sendNotice: String?): String? {
        if (focus != null) return focus.notice
        if (sendNotice.isNullOrEmpty()) return null
        return sendNotice
    }

    /**
     * 〔판 10 · WP-11〕 막힘 사유([MessagesSendBlock] — 정지 · 탈퇴 · 같은 그룹 아님)가 집중보다 **앞선다**(상태가 더 오래 간다 — 집중은 끄면 풀린다).
     * 없으면 판 7 의 [noticeLine] 그대로.
     */
    fun noticeLine(block: MessagesSendBlock?, focus: MessagesFocusBlock?, sendNotice: String?): String? =
        block?.notice ?: noticeLine(focus, sendNotice)

    /**
     * 〔판 10 · WP-17〕 이 폰에서 집중을 끌 수 있으면([focusToggleable] — `set_focus_mode` 가 있는 서버) 내 집중 사유는 '맥에서'를 뺀
     * [MessageNoticeText.senderFocusedToggleable] 이다. 막힘 사유 · 상대 집중 · 지난 결과의 순서는 위 세 인자 판 그대로.
     */
    fun noticeLine(block: MessagesSendBlock?, focus: MessagesFocusBlock?, sendNotice: String?, focusToggleable: Boolean): String? {
        if (block == null && focus == MessagesFocusBlock.myself && focusToggleable) return MessageNoticeText.senderFocusedToggleable
        return noticeLine(block, focus, sendNotice)
    }
}

// ---------------------------------------------------------------- 사람 찾기

object MessagesDirectoryRules {
    private val choseong: List<Int> = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ".map { it.code }

    /**
     * 이름 검색. 빈 검색어면 전부(**안 읽음 먼저 → 근무 중 먼저 → 이름순** — 와이어 `sortedForPokeDisplay`).
     * - 보통 검색: 대소문자·발음 구별 없이 이름에 들어 있으면.
     * - 초성 검색: 검색어가 한글 자음(ㄱ~ㅎ)만이면 이름의 초성열에 들어 있으면("ㅎㄱ" → "한결").
     *
     * `unreadPeerIDs` 는 **메시지 안 읽음 ∪ 안 본 찌르기**다(합치는 자리는 스토어 `sortUnreadPeerIDs`). 명부 엔트리는 자기 `isWorking` 을
     * 서버에서 들고 오므로 근무 축은 언제나 '안다'(`workKnown = true`).
     */
    // INV-MessagesRules-51241256 이식: 기본값을 달지 않는다 — unreadPeerIDs · collation 둘 다 부르는 쪽이 언제나 넘긴다.
    fun filter(
        entries: List<PokeDirectoryEntry>,
        query: String,
        unreadPeerIDs: Set<String>,
        collation: Collation,
    ): List<PokeDirectoryEntry> {
        val trimmed = TextScalars.trimmingWhitespacesAndNewlines(query)
        val sorted = entries.sortedForPokeDisplay(unreadPeerIDs = unreadPeerIDs, workKnown = true, collation = collation)
        if (trimmed.isEmpty()) return sorted
        val compact = SwiftStrings.scalars(trimmed).filter { !TextScalars.isWhiteSpaceProperty(it) }
        if (compact.isNotEmpty() && compact.all { it in choseong }) {
            val needle = codePointsToString(compact)
            return sorted.filter { initials(it.name).contains(needle) }
        }
        return sorted.filter { SearchFolding.contains(it.name, trimmed) }
    }

    /** 이름의 초성열(한글 음절만 초성으로 바꾸고, 나머지 글자는 그대로 · 공백(White_Space)은 뺀다). */
    fun initials(name: String): String {
        val out = ArrayList<Int>()
        for (scalar in SwiftStrings.scalars(name)) {
            if (TextScalars.isWhiteSpaceProperty(scalar)) continue
            out += if (scalar in 0xAC00..0xD7A3) choseong[(scalar - 0xAC00) / 588] else scalar
        }
        return codePointsToString(out)
    }
}

internal fun codePointsToString(cps: List<Int>): String {
    val sb = StringBuilder()
    for (cp in cps) {
        if (cp >= 0x10000) {
            val v = cp - 0x10000
            sb.append((0xD800 + (v shr 10)).toChar())
            sb.append((0xDC00 + (v and 0x3FF)).toChar())
        } else {
            sb.append(cp.toChar())
        }
    }
    return sb.toString()
}

/** 플랫폼 정준 분해(NFD — JVM·ART `java.text.Normalizer`). 범주 판정은 번들 표가 한다. */
internal expect fun canonicalDecomposition(text: String): String

/**
 * Foundation `range(of:options: [.caseInsensitive, .diacriticInsensitive]) != nil` 자리. 발음 구별 부호(범주 Mn — 번들 표)를 걷고
 * 대소문자를 접은 뒤 포함 여부를 본다. **한글 음절은 분해하지 않는다**(분해하면 "하" 가 "한" 안에서 찾아진다 — Foundation 은 음절 단위다).
 * 골든 `messages/store-rules` 의 directory 사례가 Swift 답과 대조한다.
 */
object SearchFolding {
    fun fold(text: String): String {
        val out = ArrayList<Int>(text.length)
        for (cp in SwiftStrings.scalars(text)) {
            val pieces = if (cp in 0xAC00..0xD7A3) intArrayOf(cp) else SwiftStrings.scalars(canonicalDecomposition(codePointsToString(listOf(cp))))
            for (p in pieces) {
                if (TextScalars.generalCategory(p) == "Mn") continue
                out += p
            }
        }
        return codePointsToString(out).lowercase()
    }

    fun contains(haystack: String, needle: String): Boolean = fold(haystack).contains(fold(needle))
}

// ---------------------------------------------------------------- 근무 상태(Components/MobileComponentModels.swift:41-49)

/** 사람 점이 말하는 근무 상태: working 초록 · pending 앰버(연결 끊김 — 우리 팀만 안다) · off 점 없음. */
enum class PresenceStatus(val rawValue: String) { working("working"), pending("pending"), off("off") }

// ---------------------------------------------------------------- 콕/메시지 4단 정렬 · 찌르기가 낀 대화 목록 (1.0.13)
//
// 사용자 결정(2026-10-23): 1. 근무중+안읽음 2. 근무안함+안읽음 3. 근무중+다읽음 4. 근무안함+다읽음 · "안 본 찌르기도 '안 읽음'으로 친다".
// 맥(0.3.65)과 같은 규칙이다. 폰에는 목록이 둘이다: 대화 목록(같은 무리 안은 최근순) · 사람 찾기 명부(같은 무리 안은 이름순).

// INV-MessagesRules-1caea24e 이식: 줄을 세우는 규칙은 여기 한 벌뿐이다(MessagesThreadListRules.rows) — 화면은 MessagesStore.threadItems(now) 를 그대로 그린다.

/**
 * 대화 목록 한 줄(1.0.13). 코어 대화(`MessageThread`) + 그 사람과 오간 찌르기 + **다 정해진 표시값**.
 */
// INV-MessagesRules-cc38d25c 이식: 찌르기만 있는 사람도 한 줄이 선다(그때 thread.messages 는 빈 배열) — 시험 threadRowsStandForPokeOnlyPeers.
data class MessagesThreadItem(
    val thread: MessageThread<MessageEntry>,
    val pokes: List<MessagePokeLogEntry>,
    /** 목록 정렬·오른쪽 위 시각의 기준 = **찌르기를 포함한 마지막 활동**. */
    val lastActivityAt: SwiftDate,
    val previewText: String,
    val lastIsMine: Boolean,
    /** 미리보기가 **찌르기 문구**인가(그 문구는 주어를 이미 말해 "나: "를 덧붙이지 않는다). */
    val previewIsPoke: Boolean,
    val timeText: String,
    /** 굵게 · 위로 올리는 기준 = 안 읽은 메시지 ∪ 안 본 찌르기. */
    val isUnread: Boolean,
    /** 개수 배지. **메시지** 안 읽음에만 선다(찌르기뿐이면 null). */
    val countBadge: String?,
    /** 정렬 무리(근무를 알면 0…3, 모르면 0·2). */
    val group: Int,
    /** 〔판 10 · WP-11〕 읽기만(같은 그룹 아님 · 탈퇴) — 줄에 '읽기만' 칩. 맨 끝(기본값 — 기존 생성 호출부 그대로). */
    val isReadOnly: Boolean = false,
    /** 〔판 10 · WP-11〕 상대가 탈퇴했다 — 이름은 '탈퇴한 사용자'(이미 [thread] 에 들었다) · 사진 · 캐릭터 없음. */
    val isPeerDeleted: Boolean = false,
) {
    val previewNeedsMinePrefix: Boolean get() = lastIsMine && !previewIsPoke
    val id: String get() = thread.peerUserID
    val peerUserID: String get() = thread.peerUserID
    val peerName: String get() = thread.peerName
    val peerAvatarURL: String? get() = thread.peerAvatarURL
}

object MessagesThreadListRules {
    const val unseenPokeAccessibilityLabel = "안 본 찌르기"

    /** Swift `Date.distantPast`(0001-01-01 — 활동이 없는 줄의 정렬 자리). */
    val distantPast: SwiftDate = SwiftDate.fromReferenceDate(-63_114_076_800.0)

    /**
     * 대화 목록 줄 전체 — 재료 모으기(스레드 ∪ 찌르기) → 표시값 → 4단 정렬. **화면이 지나는 유일한 자리**다.
     * - `messageUnreadPeerIDs`: 안 읽은 **메시지**가 있는 상대(숫자 배지의 근거).
     * - `pokeUnreadPeerIDs`: 안 **본** 찌르기가 있는 상대(낙관 읽음을 뺀 값).
     * - `chronology`: 서버 시각 순위(같은 초의 메시지·찌르기 선후). 대화 화면과 **같은 표**.
     */
    fun rows(
        threads: List<MessageThread<MessageEntry>>,
        pokes: List<MessagePokeLogEntry>,
        chronology: Map<String, Int>,
        messageUnreadPeerIDs: Set<String>,
        pokeUnreadPeerIDs: Set<String>,
        unreadCounts: Map<String, Int>,
        workingPeerIDs: Set<String>,
        workKnown: Boolean,
        now: SwiftDate,
        zone: TimeZone = MessagesTime.kst,
        chatMarkdown: Boolean = false,
        /** 〔판 10 · WP-11〕 읽기만 상대(줄 칩). 기본 빈 집합 = 판 9 그대로. */
        readOnlyPeerIDs: Set<String> = emptySet(),
        /** 〔판 10 · WP-11〕 탈퇴한 상대 — 이름 '탈퇴한 사용자' · 사진 없음(찌르기만 있는 줄도 같다). */
        deletedPeerIDs: Set<String> = emptySet(),
        /**
         * 〔다음 판 12-05〕 24시간 머리 · 찌르기에 없는 상대의 30일 줄(마지막 말 한 줄 — 부르는 쪽이 머리 · 찌르기 · 차단 · 확성기를 이미 걸렀다).
         * 말풍선 없는 줄로 서고(그 대화는 열 때 지난 쪽을 받는다), 안 읽음 재료가 아니다(점 · 개수 없음 — 무리는 '다 읽음'). 기본 빈 목록 = 판 11 그대로.
         */
        archived: List<MessageThreadSummary> = emptyList(),
    ): List<MessagesThreadItem> {
        val unread = MessagesSortRules.combinedUnreadPeerIDs(messageUnreadPeerIDs, pokeUnreadPeerIDs)
        // 〔판 10 · WP-11〕 탈퇴한 상대의 찌르기 줄도 '탈퇴한 사용자'(미리 보기 "○○님이 콕 찔렀어요" · 찌르기만 있는 줄의 이름 · 사진).
        val namedPokes = MessagesReachRules.namingDeleted(pokes, deletedPeerIDs)
        val drafted = items(threads, namedPokes, chronology, zone, chatMarkdown) + archivedItems(threads, namedPokes, archived, chatMarkdown)
        val decorated = drafted.map { item ->
            val peer = item.peerUserID
            val isUnread = peer in unread
            val deleted = peer in deletedPeerIDs
            item.copy(
                thread = if (deleted) item.thread.copy(peerName = MessagesReachText.deletedUser, peerAvatarURL = null) else item.thread,
                timeText = MessagesListRules.timeText(item.lastActivityAt, now, zone),
                isUnread = isUnread,
                // INV-MessagesRules-616eea1f 이식: 숫자는 메시지 안 읽음에만(찌르기뿐인 행은 null — 배지는 메시지만 센다).
                countBadge = if (peer in messageUnreadPeerIDs) MessagesListRules.countBadge(true, unreadCounts[peer]) else null,
                group = MessagesSortRules.rank(isUnread, peer in workingPeerIDs, workKnown),
                isReadOnly = deleted || peer in readOnlyPeerIDs,
                isPeerDeleted = deleted,
            )
        }
        return MessagesSortRules.sortedThreads(decorated)
    }

    /** 〔다음 판 12-05〕 30일 줄 → 목록 줄 재료. 머리 · 찌르기에 이미 선 상대는 한 번 더 거른다(같은 사람이 두 줄로 서지 않게 — 머리가 이긴다). */
    internal fun archivedItems(
        threads: List<MessageThread<MessageEntry>>,
        pokes: List<MessagePokeLogEntry>,
        archived: List<MessageThreadSummary>,
        chatMarkdown: Boolean = false,
    ): List<MessagesThreadItem> {
        if (archived.isEmpty()) return emptyList()
        val known = HashSet<String>()
        for (thread in threads) known += thread.peerUserID
        for (poke in pokes) known += poke.peerUserID
        val out = ArrayList<MessagesThreadItem>()
        for (row in archived) {
            if (!known.add(row.peerUserID)) continue
            val thread = MessageThread<MessageEntry>(row.peerUserID, row.peerName, row.peerAvatarURL, emptyList())
            out += draft(thread, emptyList(), row.lastAt, MessagesListRules.preview(row.lastBody, chatMarkdown), row.lastIsMine)
        }
        return out
    }

    /** 코어 대화 + 찌르기 기록 → 목록 줄 재료(표시값·정렬 전). 들어온 찌르기 배열의 순서를 믿지 않는다(`MessagePokeLogRules.sorted`). */
    internal fun items(
        threads: List<MessageThread<MessageEntry>>,
        pokes: List<MessagePokeLogEntry>,
        chronology: Map<String, Int>,
        zone: TimeZone,
        chatMarkdown: Boolean = false,
    ): List<MessagesThreadItem> {
        fun plain(thread: MessageThread<MessageEntry>): MessagesThreadItem {
            val last = thread.lastMessage
            return draft(thread, emptyList(), last?.createdDate ?: distantPast, last?.let { MessagesListRules.preview(it.body, chatMarkdown) } ?: "",
                last?.isMine ?: false)
        }
        if (pokes.isEmpty()) return threads.map(::plain)
        val ordered = MessagePokeLogRules.sorted(pokes, chronology)
        val byPeer = LinkedHashMap<String, MutableList<MessagePokeLogEntry>>()
        for (poke in ordered) byPeer.getOrPut(poke.peerUserID) { mutableListOf() } += poke
        val items = threads.mapTo(ArrayList()) { thread -> item(thread, byPeer[thread.peerUserID] ?: emptyList(), chronology, zone, chatMarkdown) }
        val known = threads.map { it.peerUserID }.toSet()
        val pokeOnlyOrder = ArrayList<String>()
        for (poke in ordered) if (poke.peerUserID !in known && poke.peerUserID !in pokeOnlyOrder) pokeOnlyOrder += poke.peerUserID
        for (peer in pokeOnlyOrder) {
            val own = byPeer[peer] ?: emptyList()
            // 이름·아바타는 **가장 최근 행의 것**이다(코어 `MessageThreadBuilder.threads` 와 같은 규약).
            val latest = own.lastOrNull() ?: continue
            val thread = MessageThread<MessageEntry>(peer, latest.peerName, latest.peerAvatarURL?.absoluteString, emptyList())
            items += item(thread, own, chronology, zone, chatMarkdown)
        }
        return items
    }

    private fun item(
        thread: MessageThread<MessageEntry>,
        pokes: List<MessagePokeLogEntry>,
        chronology: Map<String, Int>,
        zone: TimeZone,
        chatMarkdown: Boolean,
    ): MessagesThreadItem {
        val lastMessage = thread.lastMessage
        val lastPoke = pokes.lastOrNull()
        val anchor = lastMessage?.createdDate ?: lastPoke?.createdAt
            ?: return draft(thread, pokes, distantPast, "", false)
        // INV-MessagesRules-d44e1c07 이식: "어느 쪽이 더 최근인가"는 코어 병합 규칙(두 줄짜리 타임라인의 마지막 줄)에 묻는다 — 같은 초 선후를 여기서 다시 적지 않는다.
        val lines = MessageConversationTimeline.lines(
            messages = listOfNotNull(lastMessage),
            pokes = listOfNotNull(lastPoke),
            chronology = chronology,
            now = anchor.timeIntervalSince1970,
            zone = zone,
        )
        return when (val last = lines.lastOrNull()) {
            is MessageConversationLine.poke -> draft(
                thread, pokes, last.entry.createdAt, MessagesSortRules.pokePreview(last.entry, zone), last.entry.isMine, previewIsPoke = true,
            )
            is MessageConversationLine.bubble -> draft(
                thread, pokes, last.entry.createdDate, MessagesListRules.preview(last.entry.body, chatMarkdown), last.entry.isMine, previewIsPoke = false,
            )
            else -> draft(thread, pokes, anchor, "", false)
        }
    }

    private fun draft(
        thread: MessageThread<MessageEntry>,
        pokes: List<MessagePokeLogEntry>,
        lastActivityAt: SwiftDate,
        previewText: String,
        lastIsMine: Boolean,
        previewIsPoke: Boolean = false,
    ): MessagesThreadItem = MessagesThreadItem(
        thread = thread, pokes = pokes, lastActivityAt = lastActivityAt, previewText = previewText,
        lastIsMine = lastIsMine, previewIsPoke = previewIsPoke, timeText = "", isUnread = false, countBadge = null, group = 0,
    )

    /**
     * 목록 줄 보이스오버. 안 읽음이 **찌르기뿐**이면 "안 읽은 메시지"라고 말하지 않는다.
     * 상대가 집중 중이면(판 7 · 대표 답 #d_6A32rmcoJZZd "말 걸 수 있는 줄 전부" · `MessagesStore.focusedPeerIDs`) 근무 줄 뒤에 "집중 중" — 줄의
     * '집중' 칩을 소리로 옮긴다(줄은 clearAndSetSemantics 한 덩이). 아니면 지금과 한 글자도 같다(iOS 1.0.17 1776440d 와 같은 자리).
     */
    fun accessibilityText(row: MessagesThreadItem, presenceLine: String?, isFocused: Boolean = false): String {
        val parts = arrayListOf(row.peerName)
        if (presenceLine != null) parts += presenceLine
        if (isFocused) parts += MessagesFocusText.accessibility
        // 〔판 10 · WP-11〕 '읽기만' 칩을 소리로(아니면 판 9 문장 그대로).
        if (row.isReadOnly) parts += MessagesReachText.readOnlyChip
        val badge = row.countBadge
        if (badge != null) parts += "안 읽은 메시지 ${badge}개" else if (row.isUnread) parts += unseenPokeAccessibilityLabel
        parts += (if (row.previewNeedsMinePrefix) "나: " else "") + row.previewText
        parts += row.timeText
        return parts.joinToString(", ")
    }
}

object MessagesSortRules {
    /** 정렬이 쓰는 안 읽음 = **안 읽은 메시지 ∪ 안 본 찌르기**. */
    // INV-MessagesRules-10485b92 이식: 이 합친 집합을 "안 읽은 메시지 N"·탭 배지·줄 개수 배지에 먹이지 않는다(그 수는 메시지 전용) — 시험 countBadgeIsMessageOnly.
    fun combinedUnreadPeerIDs(messages: Set<String>, pokes: Set<String>): Set<String> = if (pokes.isEmpty()) messages else messages + pokes

    /** 근무 중으로 치는 상태. **pending(앰버 점 · 연결 끊김)도 근무중이다**. */
    fun isWorking(presence: MessagesPeerPresence?): Boolean = when (presence?.status) {
        PresenceStatus.working, PresenceStatus.pending -> true
        PresenceStatus.off, null -> false
    }

    fun workingPeerIDs(board: MessagesPresenceBoard): Set<String> {
        if (!board.isKnown) return emptySet()
        return board.peers.filter { isWorking(it.value) }.keys.toSet()
    }

    /** 무리 번호(작을수록 위). 근무 여부를 **모르는 동안**에는 근무 축을 쓰지 않는다(안 읽음만으로 두 무리 — 0 · 2). */
    fun rank(isUnread: Boolean, isWorking: Boolean, workKnown: Boolean): Int {
        if (!workKnown) return if (isUnread) 0 else 2
        if (isUnread) return if (isWorking) 0 else 1
        return if (isWorking) 2 else 3
    }

    /** 대화 목록 4단 정렬: 무리 → 최근순(찌르기 포함 마지막 활동) → id(결정성). */
    fun sortedThreads(items: List<MessagesThreadItem>): List<MessagesThreadItem> = items.sortedWith { lhs, rhs ->
        if (lhs.group != rhs.group) return@sortedWith lhs.group.compareTo(rhs.group)
        if (lhs.lastActivityAt != rhs.lastActivityAt) return@sortedWith rhs.lastActivityAt.compareTo(lhs.lastActivityAt)
        SwiftStrings.compare(lhs.peerUserID, rhs.peerUserID)
    }

    /**
     * 목록 미리보기용 찌르기 한 줄 — 대화 줄과 **같은 문구**에서 시각 꼬리만 뗀다(`MessagePokeLogText.line` 에서 `clockText` 꼬리를 뗀다 —
     * "콕 찔렀어요"를 여기 다시 적지 않는다).
     */
    fun pokePreview(entry: MessagePokeLogEntry, zone: TimeZone = MessagesTime.kst): String {
        val full = MessagePokeLogText.line(entry, zone)
        val tail = " · " + MessageThreadBuilder.clockText(entry.createdAt.timeIntervalSince1970, zone)
        return if (full.endsWith(tail)) full.dropLast(tail.length) else full
    }
}

// ---------------------------------------------------------------- 목록 · 라우트

/** 메시지 탭 내비게이션 경로의 원소(Swift `MessagesDestination` — 탭이 정한다, 라우터는 모른다). */
sealed interface MessagesDestination {
    data class conversation(val peerID: String) : MessagesDestination
}

/**
 * 딥링크 중 메시지 탭 몫(Swift `AingRoute` 의 `.messages` · `.message(peerID:)` 두 갈래). 라우트 타입 `AingRoute` 는 앱 셸(W1-g
 * androidApp …/routing)에 있어 스토어 층이 볼 수 없다 — 셸·메시지 화면(W3-a)이 `AingRoute.Messages → list`, `AingRoute.Message(p) → conversation(p)`,
 * 그 밖의 라우트는 null 로 옮겨 [MessagesListRules.destinations] 를 부른다(순위 탭의 [com.yehsung.aingcheck.core.stores.rankings.RankingsBoard] 와 같은 처리).
 */
sealed interface MessagesRouteTarget {
    data object list : MessagesRouteTarget
    data class conversation(val peerID: String) : MessagesRouteTarget
}

object MessagesListRules {
    /** 딥링크 → 메시지 탭 경로(Swift `destinations(for:)`). 메시지 탭 라우트가 아니면(null) null. 목록은 빈 경로(목록 맨 위). */
    fun destinations(route: MessagesRouteTarget?): List<MessagesDestination>? = when (route) {
        null -> null
        MessagesRouteTarget.list -> emptyList()
        is MessagesRouteTarget.conversation -> listOf(MessagesDestination.conversation(route.peerID))
    }

    /**
     * 목록 한 줄 미리보기: 줄바꿈·연속 공백을 한 칸으로 접는다. 아잉이 이모티콘을 **먼저** 거친다(목록은 그림을 못 그린다).
     * [chatMarkdown](판 7 · 폰만 — [MessagesStore.chatMarkdown]): 서식 기호(`## ` · `**` · `[글](주소)`)도 벗긴다 — [ChatMarkdown.plainPreview]
     * (iOS 1.0.17 MessagesListRules.preview 와 같은 함수 · 이모티콘 규칙을 먼저 거치므로 아래 순서는 그대로다). 꺼져 있으면(Windows) 예전 글자 그대로.
     */
    // INV-MessagesRules-5f8f5138 이식: 순서가 거꾸로면 안 된다 — 이모티콘 판정(AingStickerText.preview)이 정규화 원문을 먼저 보고, 접기는 그 뒤다.
    fun preview(body: String, chatMarkdown: Boolean = false): String {
        val text = if (chatMarkdown) ChatMarkdown.plainPreview(body) else AingStickerText.preview(body)
        // Swift `split(whereSeparator: { $0.isWhitespace || $0.isNewline })` — 글자(그래핌)의 첫 스칼라가 White_Space 면 가르개(줄바꿈 넷도 White_Space).
        val words = ArrayList<String>()
        val current = StringBuilder()
        for (cluster in Graphemes.clusters(text)) {
            val first = SwiftStrings.scalars(cluster).firstOrNull()
            if (first != null && TextScalars.isWhiteSpaceProperty(first)) {
                if (current.isNotEmpty()) {
                    words += current.toString()
                    current.clear()
                }
            } else {
                current.append(cluster)
            }
        }
        if (current.isNotEmpty()) words += current.toString()
        return words.joinToString(" ")
    }

    /**
     * 목록 줄 오른쪽 위 시각 — 〔판 14 · F16〕 세 기기 공용 규칙 [ChatListTime] 하나(오늘 · 앞선 시각 "13:58" · "어제" · "9월 8일" · 지난해 "2025. 12. 4.").
     * 1:1 대화 목록과 그룹 대화방 목록(TeamChatStore)이 함께 부른다.
     */
    fun timeText(date: SwiftDate, now: SwiftDate, zone: TimeZone = MessagesTime.kst): String =
        ChatListTime.text(date.timeIntervalSince1970, now.timeIntervalSince1970, zone)

    /** 큰 제목 아래 한 줄("안 읽은 메시지 3"). 0 이면 null. */
    fun subtitle(unreadCount: Int): String? = if (unreadCount > 0) "안 읽은 메시지 $unreadCount" else null

    /** 목록 줄 개수 배지. 점 집합에 있으면 최소 1 · 없으면 null · 100 부터 "99+". */
    fun countBadge(isUnread: Boolean, count: Int?): String? {
        if (!isUnread) return null
        val value = maxOf(count ?: 0, 1)
        return if (value > 99) "99+" else "$value"
    }
}

// ---------------------------------------------------------------- 대화 줄

/** 대화 화면 한 줄(코어 `MessageConversationTimeline.lines` 위에 폰의 모양 결정을 얹은 것). */
sealed interface MessagesConversationItem {
    val id: String

    /** 바닥 따라가기의 "마지막 줄이 내 것인가"(자리 말풍선은 언제나 내 것). */
    val isMine: Boolean

    data class day(val key: String, val label: String) : MessagesConversationItem {
        override val id: String get() = "day-$key"
        override val isMine: Boolean get() = false
    }

    data class bubble(val line: MessagesBubbleLine) : MessagesConversationItem {
        override val id: String get() = line.entry.id
        override val isMine: Boolean get() = line.entry.isMine
    }

    /** 찌르기 기록 줄 — **말풍선이 아니다.** 답장·읽음 표시·복사·신고 대상이 아니다. */
    data class poke(val line: MessagesPokeLogLine) : MessagesConversationItem {
        override val id: String get() = line.id
        override val isMine: Boolean get() = line.entry.isMine
    }

    /** [opensGap] — 위를 묶음 사이만큼 띄운다([MessagesConversationRules.opensGap]). [timeText] — 곁에 서는 시각(보내지 못한 줄 · 같은 분에 이어진 줄은 null). */
    data class pending(val item: MessagesPendingOutgoing, val opensGap: Boolean = false, val timeText: String? = null) : MessagesConversationItem {
        override val id: String get() = "pending-${item.id}"
        override val isMine: Boolean get() = true
    }
}

/** 대화창 찌르기 줄 하나(그릴 값만). 글자·아이콘은 전부 [MessagePokeLogText] 가 쥔다(맥과 한 벌). */
data class MessagesPokeLogLine(val entry: MessagePokeLogEntry, val text: String, val symbol: String) {
    /** 말풍선 id 와 겹치지 않게. */
    val id: String get() = "poke-${entry.id}"
}

data class MessagesBubbleLine(
    val entry: MessageEntry,
    /** "14:05"(KST 24시간제). */
    val clockText: String,
    /** 같은 쪽·같은 분의 다음 말풍선이 이어지면 마지막 것에만 찍는다. */
    val showsTime: Boolean,
    /** 말한 쪽이 바뀐 첫 말풍선(앞 줄이 다른 쪽 말풍선). */
    val startsGroup: Boolean,
    /** 내 말풍선 옆 **1**(서버가 읽음을 알고 · 내 말이고 · readByPeer == false). */
    val showsUnreadOne: Boolean,
    /** 위를 묶음 사이만큼 띄운다([MessagesConversationRules.opensGap]). */
    val opensGap: Boolean,
)

data class MessagesEmptyState(val symbol: String, val title: String, val hint: String?, val showsRetry: Boolean)

data class MessagesConversationHeader(
    val title: String,
    /** 이니셜 아바타에 넘길 이름. null = 이름을 모른다 → 일반 인물 아이콘(가짜 이니셜 금지). */
    val avatarName: String?,
    val accessibilityLabel: String,
) {
    companion object {
        const val fallbackTitle = "대화"
        const val resolvingAccessibilityLabel = "대화 상대를 불러오는 중"
        const val unknownAccessibilityLabel = "이름을 불러오지 못한 대화"
        const val unknownAvatarSymbol = "person.crop.circle"
    }
}

object MessagesConversationRules {
    const val unreadOneText = "1"
    const val unreadOneAccessibilityLabel = "안 읽음"

    fun showsUnreadOne(entry: MessageEntry, receiptsAvailable: Boolean): Boolean =
        receiptsAvailable && entry.isMine && entry.readByPeer == false

    /**
     * 이 말 위를 묶음 사이만큼 띄우는가 — 묶음의 첫 말([startsRun])이거나, 바로 윗말에 시각이 보인다([timeAbove]). 같은 사람이 이어 보낸 말이라도
     * 시각 글자와 아래 사진이 붙어 보이지 않게 한다. 말의 종류(글 · 이모티콘 · 사진)는 보지 않는다. 1:1 과 그룹 대화방이 이 하나를 쓴다(아이폰 · 맥과 같은 규칙).
     */
    fun opensGap(startsRun: Boolean, timeAbove: Boolean): Boolean = startsRun || timeAbove

    /** 바로 윗줄이 시각을 찍은 말인가(날짜 · 찌르기 줄은 아니다 — 제 여백이 따로 있다). */
    private fun showsTime(item: MessagesConversationItem?): Boolean = when (item) {
        is MessagesConversationItem.bubble -> item.line.showsTime
        is MessagesConversationItem.pending -> item.timeText != null
        else -> false
    }

    /** 보내는 중인 [item] 이 윗말([clock])의 시각을 넘겨받는가 — 같은 분이면 그렇다. 보내지 못한 줄은 시각이 없어 넘겨받지 않는다. */
    private fun takesTime(item: MessagesPendingOutgoing?, clock: String, zone: TimeZone): Boolean =
        item != null && item.state != MessagesPendingOutgoing.State.failed && MessageThreadBuilder.clockText(item.createdAt.timeIntervalSince1970, zone) == clock

    /** 찌르기 줄 한 줄(글자·아이콘은 코어). 달력을 **반드시 넘긴다**(KST — 기기 시간대가 다른 사람만 말풍선과 갈리지 않게). */
    fun pokeLine(entry: MessagePokeLogEntry, zone: TimeZone = MessagesTime.kst): MessagesPokeLogLine =
        MessagesPokeLogLine(entry, MessagePokeLogText.line(entry, zone), MessagePokeLogText.symbol(entry.kind))

    /**
     * 시간순 이력(한 사람) + 그 사람과 오간 **찌르기** + 보내는 중 자리 말풍선 → 화면 줄. 끼워 넣기·날짜 줄은 코어
     * (`MessageConversationTimeline.lines`)가 한다 — 그 병합은 안정 병합이라 찌르기를 `MessagePokeLogRules.sorted` 에 먼저 통과시킨다.
     */
    fun items(
        messages: List<MessageEntry>,
        pokes: List<MessagePokeLogEntry>,
        chronology: Map<String, Int>,
        pending: List<MessagesPendingOutgoing>,
        receiptsAvailable: Boolean,
        now: SwiftDate,
        zone: TimeZone = MessagesTime.kst,
    ): List<MessagesConversationItem> {
        val timeline = MessageConversationTimeline.lines(
            messages, MessagePokeLogRules.sorted(pokes, chronology), chronology, now.timeIntervalSince1970, zone,
        )
        fun bubbleEntry(line: MessageConversationLine): MessageEntry? = (line as? MessageConversationLine.bubble)?.entry
        val items = ArrayList<MessagesConversationItem>(timeline.size + pending.size + 1)
        for ((index, item) in timeline.withIndex()) {
            when (item) {
                is MessageConversationLine.day -> items += MessagesConversationItem.day(item.key, item.label)
                is MessageConversationLine.poke -> items += MessagesConversationItem.poke(pokeLine(item.entry, zone))
                is MessageConversationLine.bubble -> {
                    val entry = item.entry
                    val clock = MessageThreadBuilder.clockText(entry.createdAt, zone)
                    // 앞뒤로 **말풍선이 아닌 줄**(날짜 · 찌르기)이 끼면 묶음이 끊긴다.
                    val previous = if (index > 0) bubbleEntry(timeline[index - 1]) else null
                    val next = if (index + 1 < timeline.size) bubbleEntry(timeline[index + 1]) else null
                    val continuesToNext = next?.let { it.isMine == entry.isMine && MessageThreadBuilder.clockText(it.createdAt, zone) == clock } ?: false
                    val startsGroup = previous?.let { it.isMine != entry.isMine } ?: false
                    items += MessagesConversationItem.bubble(
                        MessagesBubbleLine(
                            entry = entry,
                            clockText = clock,
                            showsTime = !continuesToNext,
                            startsGroup = startsGroup,
                            showsUnreadOne = showsUnreadOne(entry, receiptsAvailable),
                            opensGap = opensGap(startsRun = startsGroup, timeAbove = showsTime(items.lastOrNull())),
                        ),
                    )
                }
            }
        }
        if (pending.isNotEmpty()) {
            // 자리 말풍선은 "지금" 보냈다 — 마지막 날짜가 오늘이 아니면 오늘 구분선을 먼저 세운다.
            val n = now.timeIntervalSince1970
            val todayKey = MessageThreadBuilder.dayKey(n, zone)
            val lastDayKey = items.lastOrNull { it is MessagesConversationItem.day }?.let { (it as MessagesConversationItem.day).key }
            if (lastDayKey != todayKey) items += MessagesConversationItem.day(todayKey, MessageThreadBuilder.dayLabel(n, n, zone))
            // 보내는 중인 말도 다 보내졌을 때와 같은 자리에 시각을 세운다 — 같은 분에 이어 보내면 윗말의 시각이 처음부터 새 말로 옮겨 간다(보내질 때 줄이 튀지 않게).
            val above = (items.lastOrNull() as? MessagesConversationItem.bubble)?.line
            if (above != null && above.entry.isMine && takesTime(pending.first(), above.clockText, zone)) {
                items[items.lastIndex] = MessagesConversationItem.bubble(above.copy(showsTime = false))
            }
            for ((index, item) in pending.withIndex()) {
                val clock = MessageThreadBuilder.clockText(item.createdAt.timeIntervalSince1970, zone)
                val shows = item.state != MessagesPendingOutgoing.State.failed && !takesTime(pending.getOrNull(index + 1), clock, zone)
                items += MessagesConversationItem.pending(
                    item, opensGap(startsRun = false, timeAbove = showsTime(items.lastOrNull())), timeText = if (shows) clock else null,
                )
            }
        }
        return items
    }

    /** 빈 자리 문구(맥 `MessagePanelEmptyMessage` 와 같은 갈래·같은 문장). */
    /** 〔다음 판 12-05〕 [olderLoading] — 열 때 받는 최근 한 쪽이 오는 중이면 '불러오는 중'(빈 대화 문장을 먼저 보이지 않는다). */
    fun emptyState(loaded: Boolean, failed: Boolean, olderLoading: Boolean = false): MessagesEmptyState {
        if (failed && !loaded) {
            return MessagesEmptyState("exclamationmark.triangle", "대화를 불러오지 못했어요", MobileLoadText.checkConnection, showsRetry = true)
        }
        if (!loaded || olderLoading) return MessagesEmptyState("hourglass", "불러오는 중…", null, showsRetry = false)
        return MessagesEmptyState("bubble.left.and.bubble.right", "아직 주고받은 메시지가 없어요", "아래에 먼저 한마디 남겨 보세요", showsRetry = false)
    }

    /** 대화 머리. **이름을 모르면 사람처럼 꾸미지 않는다**(일반 인물 아이콘 · 받는 중인지 못 받았는지를 말한다). */
    fun header(peerName: String?, isResolving: Boolean): MessagesConversationHeader {
        val name = peerName?.let(TextScalars::trimmingWhitespacesAndNewlines)
        if (!name.isNullOrEmpty()) return MessagesConversationHeader(name, name, name)
        return MessagesConversationHeader(
            title = MessagesConversationHeader.fallbackTitle,
            avatarName = null,
            accessibilityLabel = if (isResolving) {
                MessagesConversationHeader.resolvingAccessibilityLabel
            } else {
                MessagesConversationHeader.unknownAccessibilityLabel
            },
        )
    }
}

// ---------------------------------------------------------------- 사람들의 근무 여부 · 센터

/** 한 사람의 근무 여부와 센터. [center] 는 **서버값**("seoul") — 글자로 바꾸는 곳은 `CenterLabel` 하나다. */
data class MessagesPeerPresence(val status: PresenceStatus, val center: String?)

/** "지금 근무 중 · 바로 말 걸기" 줄의 한 사람(working 또는 pending). */
data class MessagesWorkingPerson(
    val id: String,
    val name: String,
    val avatarURL: SwiftURL?,
    val status: PresenceStatus,
    val center: String?,
    /** 줄이 실은 착용 캐릭터(얼굴 힌트). 다른 그룹 줄은 null. */
    val character: String? = null,
)

/** 메시지 탭이 그리는 사람들의 근무 판. */
data class MessagesPresenceBoard(
    /** 근무 여부를 한 번이라도 받았는가. false 면 점·"지금 근무 중" 줄을 그리지 않는다. */
    val isKnown: Boolean,
    val peers: Map<String, MessagesPeerPresence>,
    /** 근무 중(나 제외) — 우리 팀(오래 일한 순) 먼저, 그다음 이름순. */
    val working: List<MessagesWorkingPerson>,
    /** 사람별 상태메시지(이미 `StatusMessage.display` 를 지난 값, 없는 사람은 키가 없다). `peers` 와 따로 둔다. */
    val statuses: Map<String, String> = emptyMap(),
    // 집중 중인 사람(판 7)은 이 판에 **칸을 두지 않는다** — 출처는 `MessagesStore.focusedPeerIDs` 하나다(잠금 · 칩 · 대화 목록 줄 ·
    // 지금 탭 근무 중 줄 · 얼굴 띠 TalkBack 모두 — 대표 답 #d_6A32rmcoJZZd). 첫 판은 여기에도 `focused` 칸을 두었는데 읽는 화면이 없고
    // 차단 거르기만 따로라 같은 사실의 출처가 두 벌이었다(iOS 1.0.17 검토 minor · 1776440d 와 같은 정리).
) {
    companion object {
        val unknown: MessagesPresenceBoard = MessagesPresenceBoard(isKnown = false, peers = emptyMap(), working = emptyList())
    }
}

object MessagesPresenceRules {
    /** 지금 탭이 가른 근무 중 한 사람(`NowStore.workingPeople(now)` 의 필요한 칸만). */
    data class Working(val id: String, val name: String, val avatarURL: SwiftURL?, val center: String?, val isStale: Boolean, val character: String? = null)

    /**
     * 판 만들기. **새 서버 호출이 없다** — 이미 받아 둔 값만 겹친다(뒤가 앞을 덮는다):
     *  1. `messagesDirectory` — 새 대화 시트가 받은 사람 목록(센터는 화면 글자라 서버값으로 되돌린다). null = 못 받음.
     *  2. `nowDirectory` — 지금 탭이 1분마다 받는 같은 목록(서버값 그대로). null = 못 받음.
     *  3. `teamMemberIDs` + `nowWorking` — 지금 탭이 받은 **우리 팀 상태**(가장 정확). 우리 팀원은 이 판정이 목록을 이긴다.
     * 나(`me`)는 판에 넣지 않는다. 다른 팀 근무자 이름 정렬은 [collation](Swift `localizedStandardCompare`).
     */
    fun board(
        nowWorking: List<Working>,
        teamMemberIDs: Set<String>,
        nowDirectory: List<PokeDirectoryRow>?,
        messagesDirectory: List<PokeDirectoryEntry>?,
        me: String?,
        collation: Collation,
    ): MessagesPresenceBoard {
        val isKnown = nowDirectory != null || messagesDirectory != null || teamMemberIDs.isNotEmpty()
        if (!isKnown) return MessagesPresenceBoard.unknown
        val peers = LinkedHashMap<String, MessagesPeerPresence>()
        val names = HashMap<String, Pair<String, SwiftURL?>>()
        for (entry in messagesDirectory ?: emptyList()) {
            if (entry.userID == me) continue
            peers[entry.userID] = MessagesPeerPresence(
                if (entry.isWorking) PresenceStatus.working else PresenceStatus.off,
                CenterLabel.serverValue(entry.center),
            )
            names[entry.userID] = entry.name to entry.avatarURL
        }
        for (row in nowDirectory ?: emptyList()) {
            if (row.userId == me) continue
            peers[row.userId] = MessagesPeerPresence(
                if (row.isWorking) PresenceStatus.working else PresenceStatus.off,
                row.center ?: peers[row.userId]?.center,
            )
            names[row.userId] = row.displayName to (SwiftURL.parse(row.avatarUrl) ?: names[row.userId]?.second)
        }
        for (id in teamMemberIDs) {
            if (id == me) continue
            val current = peers[id] ?: continue
            peers[id] = MessagesPeerPresence(PresenceStatus.off, current.center)
        }
        val working = ArrayList<MessagesWorkingPerson>()
        val seen = HashSet<String>()
        for (person in nowWorking) {
            if (person.id == me || !seen.add(person.id)) continue
            val status = if (person.isStale) PresenceStatus.pending else PresenceStatus.working
            val center = person.center ?: peers[person.id]?.center
            peers[person.id] = MessagesPeerPresence(status, center)
            working += MessagesWorkingPerson(person.id, person.name, person.avatarURL ?: names[person.id]?.second, status, center, person.character)
        }
        val others = peers
            .filter { (id, presence) -> presence.status == PresenceStatus.working && id !in seen }
            .map { (id, presence) ->
                MessagesWorkingPerson(id, names[id]?.first ?: "", names[id]?.second, PresenceStatus.working, presence.center)
            }
            .sortedWith { lhs, rhs ->
                val order = collation.compare(lhs.name, rhs.name)
                if (order != 0) order else SwiftStrings.compare(lhs.id, rhs.id)
            }
        return MessagesPresenceBoard(true, peers, working + others, statuses(nowDirectory, messagesDirectory, me))
    }

    /**
     * 상태메시지 겹치기 — 판과 같은 순서(뒤가 앞을 덮는다). **목록에 있는 사람은 그 목록의 값이 답이다**: 뒤 목록에 그 사람이 있고 상태가
     * 없으면 앞 목록의 옛 상태를 지운다(Swift 사전에 nil 을 넣으면 키가 지워진다). 나(`me`)는 넣지 않는다.
     */
    fun statuses(nowDirectory: List<PokeDirectoryRow>?, messagesDirectory: List<PokeDirectoryEntry>?, me: String?): Map<String, String> {
        val result = LinkedHashMap<String, String>()
        for (entry in messagesDirectory ?: emptyList()) {
            if (entry.userID == me) continue
            val value = entry.statusMessage
            if (value == null) result.remove(entry.userID) else result[entry.userID] = value
        }
        for (row in nowDirectory ?: emptyList()) {
            if (row.userId == me) continue
            val value = StatusMessage.display(row.statusMessage)
            if (value == null) result.remove(row.userId) else result[row.userId] = value
        }
        return result
    }

    /**
     * "지금 근무 중 · 바로 말 걸기" 얼굴 띠 한 칸의 TalkBack("하린, 근무 중" · "하린, 연결 끊김, 집중 중"). 띠는 52dp 얼굴과 이름뿐이라 칩을 달지 않고
     * **소리로만** 집중을 말한다(대표 답 #d_6A32rmcoJZZd — 얼굴 띠는 보이스오버 말만 · iOS 1.0.17 1776440d `workingAccessibilityText`).
     * 집중이 아니면 판 7 전 문장 그대로다.
     */
    fun workingAccessibilityText(person: MessagesWorkingPerson, isFocused: Boolean): String {
        val parts = arrayListOf(person.name, if (person.status == PresenceStatus.pending) "연결 끊김" else "근무 중")
        if (isFocused) parts += MessagesFocusText.accessibility
        return parts.joinToString(", ")
    }

    /** 대화 머리 이름 아래 한 줄("근무 중 · 서울" · "연결 끊김" · "근무 안 함 · 부산"). 근무 여부를 모르면 null. */
    fun headerLine(presence: MessagesPeerPresence?): String? {
        presence ?: return null
        val state = when (presence.status) {
            PresenceStatus.working -> "근무 중"
            PresenceStatus.pending -> "연결 끊김"
            PresenceStatus.off -> "근무 안 함"
        }
        val center = CenterLabel.display(presence.center) ?: return state
        return "$state · $center"
    }
}

// ---------------------------------------------------------------- 집중 모드(판 7 · 대표 요청 5·6 — 맥 `FocusSendBlock` · iOS 1.0.17 의 Android 짝)

/**
 * 집중 모드가 보내기(글 · 이모티콘)를 막는 사유. **규칙은 [MessagesFocusRules.block] 한 곳**이고, 스토어 짝 게이트(`canSend` · `canSendSticker` ·
 * `sendDraft` · `sendSticker`)와 화면(입력줄 [보내기] · 사유 줄 · 이모티콘 시트)이 전부 그 답을 본다(memory client-gates-come-in-pairs).
 *
 *  · [myself] — 내가 집중 중(요청 6 "자기는 못받으면서 남들한텐 할 수 있는게 안맞음"). 누구에게도 못 보낸다. 서버도 `sender_focused` 로 거절한다
 *    (20261108121000 · 11-03 운영). 〔판 10 · WP-17〕 폰도 `set_focus_mode` RPC 로 켜고 끈다(profiles PATCH 의 focus_mode 는 여전히 금지 호출).
 *    이 값의 문장은 끌 단추가 없을 때(함수 없는 서버 · Windows)의 "맥에서 끄라"이고, 끌 수 있으면 화면은 [MessagesFocusRules.offAction] 줄
 *    ('집중을 끄면 보낼 수 있어요 [끄기]')과 [MessagesComposerRules.noticeLine] 네 인자 판을 쓴다.
 *  · [peer] — 명부가 상대를 집중이라 말한다(요청 5 — 서버 `target_focused` 를 **보내기 전에** 알린다).
 *
 * 문장은 코어 `MessageNoticeText` 다 — **서버가 거절했을 때 뜨는 문장과 같은 글자**라([MessagesSendRules.notice]) 미리 막혔을 때와 보낸 뒤 거절됐을 때
 * 사용자가 읽는 말이 같다(원본 iOS `MessagesFocusBlock` · wt-phone-1017 62f9115c).
 */
enum class MessagesFocusBlock {
    myself, peer;

    /** 입력칸 위 사유 줄 · 이모티콘 시트 한 줄([MessagesComposerRules.noticeLine]). `sendNotices` 에는 적지 않는다(`MessagesStore.sendDraft` 주석). */
    val notice: String
        get() = when (this) {
            myself -> MessageNoticeText.senderFocused
            peer -> MessageNoticeText.targetFocused
        }
}

/**
 * 집중 표시 글자(맥 · iOS 와 같은 두 자리 · 같은 글자 — 맥 `PokeDirectoryRowView` '집중' · `MessagePeerFocusChip` '집중 중' · iOS `MessagesFocusText`).
 * 칩 부품은 화면 갈래의 `FocusChip` 하나다(사람 줄 셋 + 대화 이름표 — 대표 답 #d_6A32rmcoJZZd "말 걸 수 있는 줄 전부").
 */
object MessagesFocusText {
    /**
     * 사람 줄 칩(근무 중 · 근무 안 함과 나란한 **상태 이름**) — 새 대화 시트 사람 줄 · 메시지 탭 대화 목록 줄 · 지금 탭 근무 중 줄
     * (대표 답 #d_6A32rmcoJZZd). 세 줄 모두 이름 뒤 센터 배지 옆에 서는 같은 모양이라 같은 글자다.
     */
    const val personChip = "집중"

    /** 대화 이름표 칩 — 이름 옆에 홀로 서는 자리라 "집중" 두 글자만 두면 이름의 일부로 읽힌다(맥 `MessagePeerFocusChip.text` 와 같은 판단). */
    const val conversationChip = "집중 중"

    /** TalkBack 이 사람 줄 · 이름표 · 얼굴 띠 문장에 덧붙이는 말(칩 하나를 따로 읽는 자리 — 지금 탭 근무 중 줄 — 에서는 칩 자신의 이름이기도 하다). */
    const val accessibility = "집중 중"

    // ── 〔판 10 · WP-17〕 폰 집중 켜고 끄기(계약 §3-1 `set_focus_mode` · SF-05 · 가정 A-08 "나 탭 설정 스위치 + 대화 화면 [끄기]") ──
    /** 입력줄 위 · 대화 목록 위 한 줄(내가 집중 중이고 이 폰에서 끌 수 있을 때). 옆에 [offAction]. */
    const val offPrompt = "집중을 끄면 보낼 수 있어요"
    const val offAction = "끄기"
    /** 〔WP-17 검토〕 지금 탭 오른쪽 위 [집중] 단추(layout-B) — 꺼짐 · 켜짐 글자(TalkBack 상태 설명도 같은 글자). */
    const val buttonOff = "집중"
    const val buttonOn = "집중 중"
    /** 나 탭 → 설정 '집중 모드' 스위치. */
    const val settingsTitle = "집중 모드"
    const val settingsDetail = "켜 두면 찌르기 · 메시지 · 게임 신청을 받지 않아요 · 나도 찌르기와 메시지를 보낼 수 없어요"
    /** 서버 `denied`(운영자가 집중을 막은 계정 — 거부 목록 트리거). */
    const val deniedOn = "지금은 집중 모드를 켤 수 없어요"
    const val deniedOff = "지금은 집중 모드를 끌 수 없어요"
    /** 연결 · 서버 오류 · 모르는 낱말(Windows 집중 단계 `CHANGE_FAILED_NOTICE` 와 같은 글자). */
    const val changeFailed = "집중 모드를 바꾸지 못했어요. 잠시 후 다시 시도해 주세요"
}

object MessagesFocusRules {
    /**
     * 보내기를 막는 사유. **내 집중이 앞이다**(서버 조각 순서와 같다 — 내가 풀어야 하는 사정이 있으면 상대 사정은 아직 의미가 없다).
     * [myFocus] 는 내 집중 서버값이고 **null 은 "모른다"이며 막지 않는다**(서버가 최종 판정 — 아직 받은 적 없음 · 행이나 칸이 없음).
     * 모름을 켜짐으로 읽으면 RLS·일시 장애 한 번에 폰 메시지 전체가 잠긴다.
     */
    fun block(myFocus: Boolean?, peerFocused: Boolean): MessagesFocusBlock? = when {
        myFocus == true -> MessagesFocusBlock.myself
        peerFocused -> MessagesFocusBlock.peer
        else -> null
    }

    /**
     * 집중 중인 사람들 — 상태메시지([MessagesPresenceRules.statuses])와 **같은 겹치기**다: 새 대화 시트 목록 → 지금 탭 목록(1분마다 받는 더 새 값).
     * **목록에 있는 사람은 그 목록의 값이 답이다**: 뒤 목록이 그 사람을 집중 아님(또는 칸 없음)이라 말하면 앞 목록의 옛 집중을 지운다 —
     * 방금 집중을 끈 사람이 시트가 받아 둔 옛 값으로 계속 잠기지 않게. 칸이 없거나 null 이면 집중 아님이다(`toPokeDirectoryEntries` 와 같은
     * 해석 — 옛 7칸 서버에서 전원이 잠기면 안 된다). 나([me])는 넣지 않는다.
     *
     * [hidden](차단해 화면에서 걷어낸 사람)은 넣지 않는다 — 메시지 판(`MessagesStore.hidingBlocked`)이 근무 점 · 상태메시지를 걷는 것과 같은
     * 규칙이다. 지금 탭 근무 중 줄은 차단한 팀원도 그대로 세우므로(팀 명단과 같은 약속) 이 값을 묻는다. 서버는 서로 차단한 사람을 명부에서
     * 빼므로 보통은 재료부터 없고, 방금 차단해 옛 명부를 쥔 창만 이것이 막는다(iOS 1.0.17 1776440d 와 같은 거르기).
     */
    fun focusedPeerIDs(
        nowDirectory: List<PokeDirectoryRow>?,
        messagesDirectory: List<PokeDirectoryEntry>?,
        me: String?,
        hidden: Set<String> = emptySet(),
    ): Set<String> {
        val latest = LinkedHashMap<String, Boolean>()
        for (entry in messagesDirectory ?: emptyList()) {
            if (entry.userID == me) continue
            latest[entry.userID] = entry.isFocused
        }
        for (row in nowDirectory ?: emptyList()) {
            if (row.userId == me) continue
            latest[row.userId] = row.focusMode ?: false
        }
        return latest.filter { (id, focused) -> focused && id !in hidden }.keys
    }

    /**
     * 지금 탭 60초 틱에서 내 집중을 다시 물을까 — **켜짐으로 알고 있고 메시지 화면(대화 목록 · 대화)이 떠 있을 때만**(맥
     * `refreshMyFocusModeIfFocused` 가 "켜져 있다고 알 때만 · 콕/대화 화면이 열린 동안의 틱"인 것과 같은 규약). 꺼짐·모름이면 묻지 않는다(요청 0)
     * — 반대 방향(맥에서 켬)은 화면이 설 때 · 앱이 앞으로 올 때의 조회와 서버 `sender_focused` 가 맡는다. 메시지 화면이 없으면 이 값을 쓰는
     * 화면이 없다(대화 목록 위 한 줄 [listNotice] · 입력줄 잠금).
     */
    fun rechecksOnTick(myFocus: Boolean?, messagesShown: Boolean): Boolean = myFocus == true && messagesShown

    /**
     * 〔판 10 · WP-17〕 입력줄 · 대화 목록 위에 '집중을 끄면 보낼 수 있어요 [끄기]' 줄을 세울까 — 막힘 사유([MessagesSendBlock] — 정지 · 탈퇴 ·
     * 같은 그룹 아님)가 없고 · 막는 것이 **내** 집중이고 · 이 폰에서 끌 수 있을 때(`set_focus_mode` 가 있는 서버 — PGRST202 면 숨김).
     * 상대 집중([MessagesFocusBlock.peer])은 내가 끌 수 없으니 세우지 않는다.
     */
    fun offAction(block: MessagesSendBlock?, focus: MessagesFocusBlock?, focusToggleable: Boolean): Boolean =
        block == null && focus == MessagesFocusBlock.myself && focusToggleable

    /**
     * 메시지 탭 대화 목록 위 한 줄(판 7 · 대표 답 #d_6A32rmcoJZZd "내가 집중 중이면 메시지 탭 위에 한 줄"). **켜짐으로 알 때만** 선다 —
     * 모름(null)은 막지 않으므로 말하지도 않는다. 문장은 입력줄 사유 · 서버 거절(`sender_focused`)과 **같은 글자**다([MessagesFocusBlock.myself])
     * — 목록에서 읽은 말과 대화에서 막혔을 때 읽는 말이 같아야 같은 사정으로 읽힌다. 판 7 의 폰에는 [집중 끄기] 단추가 없었다
     * (대표 답 #d_ldP912RctnTt "안내만 (단추 없음)") — 그래서 이 문장이 "맥에서 끄라"다(iOS 1.0.17 1776440d `listNotice`).
     * 〔판 10 · WP-17〕 대표 결정 SF-05(폰도 켜고 끄기)로 끌 수 있으면 화면은 이 문장 대신 [offAction] 줄('집중을 끄면 보낼 수 있어요 [끄기]')을 세운다.
     */
    fun listNotice(myFocus: Boolean?): String? = if (myFocus == true) MessagesFocusBlock.myself.notice else null
}

// ---------------------------------------------------------------- 바닥 따라가기

/**
 * 대화 스크롤의 **바닥 따라가기**(맥 v0.3.31 M4 `MessageScrollFollow` 와 같은 규칙).
 *  · 바닥 근처(60dp 안)에서 보고 있으면 새 말이 오는 대로 따라 내려간다.
 *  · 위로 올려 옛 말을 읽는 중이면 끌어내리지 않는다 — "새 글 N개 ↓" 버튼을 세운다(N = 그동안 온 남의 글 수).
 *  · 내가 보낸 말은 어디서 보냈든 따라간다(새로 붙은 줄 가운데 하나라도 내 것이면 — 마지막 줄 하나만 보지 않는다).
 *  · **내용이 자라서 멀어진 것은 "위로 올렸다"가 아니다**(위에 지난 글이 붙거나 키보드로 틀이 줄어도).
 * 〔판 13 · 대표 12-06 "단톡 읽다가 새 글 올라올때 맨밑으로 스크롤 강제로 안 내려가게 해주세요"〕 1:1 과 그룹 대화방이 이 한 벌을 쓴다(인계
 * HANDOFF-대화방-손보기.md 6번 — 세 기기 같은 규칙 · 같은 단추 글).
 */
class MessagesScrollFollow {
    var isNearBottom: Boolean = true
        private set
    var showsNewMessageButton: Boolean = false
        private set

    /** 바닥을 떠난 뒤 온 남의 글 수(단추 글 "새 글 N개 ↓"). 바닥에 닿거나 단추를 누르거나 내 글로 따라가면 0. */
    var unseenCount: Int = 0
        private set
    private var lastContentHeight: Double? = null

    /** `distanceToBottom` = 내용 바닥 − 보이는 영역 바닥(0 이하 = 바닥). 틀이 줄어 바닥이 멀어진 것도 "올림"이 아니다. */
    fun measured(contentHeight: Double, distanceToBottom: Double, viewportChanged: Boolean = false) {
        if (!(contentHeight > 0)) return
        val grew = lastContentHeight?.let { abs(it - contentHeight) > 0.5 } ?: true
        lastContentHeight = contentHeight
        if (distanceToBottom <= nearBottomThreshold) {
            isNearBottom = true
            showsNewMessageButton = false
            unseenCount = 0
        } else if (!grew && !viewportChanged) {
            isNearBottom = false
        }
    }

    /**
     * 아래에 새 줄이 붙었다([arrived] = 그 가운데 남의 글 수 · [isMine] = 그 가운데 내 것이 있다). 바닥으로 따라가야 하면 true,
     * 못 따라가면 버튼을 세우고 개수를 더한다.
     */
    fun lastItemChanged(isMine: Boolean, arrived: Int = 1): Boolean {
        if (isNearBottom || isMine) {
            isNearBottom = true
            showsNewMessageButton = false
            unseenCount = 0
            return true
        }
        unseenCount += arrived.coerceAtLeast(0)
        showsNewMessageButton = true
        return false
    }

    fun jumpedToBottom() {
        isNearBottom = true
        showsNewMessageButton = false
        unseenCount = 0
    }

    companion object {
        const val nearBottomThreshold: Double = 60.0
        const val newMessageButtonMinHeight: Double = MessagesComposerRules.minimumTouchTarget

        /** 단추에 쓰는 개수의 상한 — 넘으면 "99+". */
        const val countCap: Int = 99

        /** 단추 글: 0 이면 "새 글 ↓", 1~99 "새 글 N개 ↓", 100 부터 "새 글 99+개 ↓"(세 기기 같은 글). */
        fun newMessageButtonTitle(count: Int): String = when {
            count <= 0 -> "새 글 ↓"
            count > countCap -> "새 글 ${countCap}+개 ↓"
            else -> "새 글 ${count}개 ↓"
        }

        /** 단추의 TalkBack 이름: "새 글로 이동" · "새 글 N개로 이동". */
        fun newMessageButtonAccessibility(count: Int): String = when {
            count <= 0 -> "새 글로 이동"
            count > countCap -> "새 글 ${countCap}+개로 이동"
            else -> "새 글 ${count}개로 이동"
        }
    }
}
