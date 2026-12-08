// 원본: 없음 — 〔판 14 · B15 · 대표 #d_M2r92tNfmYOb '지금 하기' · 운영 들어감 #d_Kt39EhArfGP3(12-08 07:39)〕 제보 답장을 주고받는 이력.
// 안드로이드가 먼저 세운다 — 아이폰 · 맥은 `android-v14-b15-done.md` 를 따른다. 계약: .claude/feature-survey-1206/server/B15-feedback-reply-thread-contract.md(07:40 판).
//
// 서버 RPC 둘(제보자): feedback_threads(내 제보들의 줄 · 스위치 · 못 쓰는 까닭) · feedback_follow_up(내 제보에 한 줄 이어 쓰기).
// 이어 쓰기 스위치 `feedback_followup_on` 은 운영에서 **꺼져 있다** — 꺼진 동안 화면은 지금(답장 한 줄)과 같다([FeedbackThreadRules.shownThread]).
// 제보 본문 · 이어 쓴 글은 사용자가 쓴 글이다 — 로그 · print 금지.
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.core.wire.text.WireScalars
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

object FeedbackThreadWire {
    const val threadsPath = "/rest/v1/rpc/feedback_threads"
    const val followUpPath = "/rest/v1/rpc/feedback_follow_up"
    /** 한 번에 물을 수 있는 제보 수(서버 200 — 목록 상한 50 이라 넘지 않는다). */
    const val maxIDs = 200
    /** 서버가 `body_max` 를 주지 않을 때의 이어 쓰기 상한(제보 본문과 같다). */
    const val defaultBodyMax = 1000

    /** feedback_threads 응답 → 결과. 쓸 수 없는 줄 · 제보는 그것만 버린다. */
    fun threads(response: FeedbackThreadsResponse): FeedbackThreadsOutcome = when (response.status) {
        "ok" -> {
            val byReport = LinkedHashMap<String, FeedbackThread>()
            for (row in response.threads.orEmpty()) {
                val thread = thread(row) ?: continue
                byReport[thread.reportID] = thread
            }
            FeedbackThreadsOutcome.Ok(FeedbackThreads(response.followupOn == true, response.bodyMax?.takeIf { it > 0 } ?: defaultBodyMax, byReport))
        }
        "unauthorized" -> FeedbackThreadsOutcome.Unauthorized
        "invalid" -> FeedbackThreadsOutcome.Invalid
        else -> FeedbackThreadsOutcome.Unknown(response.status)
    }

    /** feedback_follow_up 응답 → 결과. */
    fun followUp(response: FeedbackFollowUpResponse): FeedbackFollowUpOutcome = when (val status = response.status) {
        "ok" -> FeedbackFollowUpOutcome.Ok(
            line = response.line?.let(::line),
            duplicate = response.duplicate == true,
            reopened = response.reopened == true,
            status = response.reportStatus?.let(FeedbackStatus::of),
        )
        "invalid" -> FeedbackFollowUpOutcome.Invalid(response.reason, response.max)
        "unauthorized" -> FeedbackFollowUpOutcome.Unauthorized
        null -> FeedbackFollowUpOutcome.Blocked(null, null)
        else -> FeedbackFollowUpOutcome.Blocked(status, response.max)
    }

    /** 제보 id 를 맞대는 꼴 — 앞뒤 빈칸(Swift 표) 걷고 소문자. 응답 · 요청 · 찾기가 같은 꼴을 쓴다. */
    fun reportKey(id: String): String = WireScalars.trimWhitespace(id).lowercase()

    fun thread(row: FeedbackThreadRow): FeedbackThread? {
        val id = row.reportId?.let(::reportKey)?.ifEmpty { null } ?: return null
        val block = row.block?.ifEmpty { null }
        return FeedbackThread(
            reportID = id,
            status = row.reportStatus?.let(FeedbackStatus::of),
            canFollowUp = row.canFollowUp == true && block == null,
            block = block ?: if (row.canFollowUp == true) null else BLOCK_UNKNOWN,
            reopens = row.reopens == true,
            lines = row.lines.orEmpty().mapNotNull(::line),
        )
    }

    /** 줄 하나 — id · 보낸 쪽(admin · reporter 밖이면 버린다) · 글이 있어야 한다. 시각은 못 읽어도 줄은 남긴다. */
    fun line(row: FeedbackLineRow): FeedbackLine? {
        val id = row.lineId ?: return null
        val author = FeedbackLineAuthor.of(row.from) ?: return null
        val body = row.body ?: return null
        return FeedbackLine(id, author, body, row.createdAt?.let(SwiftISO8601::parse))
    }

    /** 서버가 못 쓴다고만 하고 까닭을 비웠을 때(앞으로를 위한 방어). */
    const val BLOCK_UNKNOWN = "unknown"
}

/** 줄을 쓴 쪽. */
enum class FeedbackLineAuthor(val rawValue: String) {
    Admin("admin"), Reporter("reporter");

    companion object {
        fun of(raw: String?): FeedbackLineAuthor? = entries.firstOrNull { it.rawValue == raw }
    }
}

/** 주고받은 줄 하나(오래된 것부터). 운영자가 거둔 줄은 서버가 빼고 준다. */
data class FeedbackLine(val id: Long, val author: FeedbackLineAuthor, val body: String, val createdAt: SwiftDate?)

/** 내 제보 하나의 이력. [block] = 지금 못 이어 쓰는 까닭(서버 낱말 — `off` · `rate_limited` · `wait_reply` · `thread_full` · `closed` …). */
data class FeedbackThread(
    val reportID: String,
    val status: FeedbackStatus?,
    val canFollowUp: Boolean,
    val block: String?,
    val reopens: Boolean,
    val lines: List<FeedbackLine>,
) {
    val hasReporterLines: Boolean get() = lines.any { it.author == FeedbackLineAuthor.Reporter }

    /** 보낸 줄을 붙인다 — 같은 id 가 이미 있으면 그대로(두 번 누름 · 다시 보내기). */
    fun appending(line: FeedbackLine): FeedbackThread = if (lines.any { it.id == line.id }) this else copy(lines = lines + line)
}

/** feedback_threads 한 번의 결과 — 스위치 · 글자 상한 · 제보 id(소문자)별 이력. */
data class FeedbackThreads(val followUpOn: Boolean, val bodyMax: Int, val byReport: Map<String, FeedbackThread>) {
    fun thread(reportID: String): FeedbackThread? = byReport[FeedbackThreadWire.reportKey(reportID)]

    fun replacing(thread: FeedbackThread): FeedbackThreads = copy(byReport = byReport + (thread.reportID to thread))
}

sealed interface FeedbackThreadsOutcome {
    data class Ok(val threads: FeedbackThreads) : FeedbackThreadsOutcome
    data object Unauthorized : FeedbackThreadsOutcome
    data object Invalid : FeedbackThreadsOutcome
    data class Unknown(val status: String?) : FeedbackThreadsOutcome
}

sealed interface FeedbackFollowUpOutcome {
    /** 저장됨. [duplicate] 면 이미 있던 줄(새 줄 없음). [reopened] 면 처리 끝난 제보가 다시 열렸다. */
    data class Ok(val line: FeedbackLine?, val duplicate: Boolean, val reopened: Boolean, val status: FeedbackStatus?) : FeedbackFollowUpOutcome
    /** 앱 거르기와 어긋남 — `report_id` · `empty` · `too_long`(+ max). */
    data class Invalid(val reason: String?, val max: Int?) : FeedbackFollowUpOutcome
    /** 못 씀 — `off` · `not_found` · `rate_limited` · `wait_reply` · `thread_full` · `closed` · 모르는 낱말. */
    data class Blocked(val code: String?, val max: Int?) : FeedbackFollowUpOutcome
    data object Unauthorized : FeedbackFollowUpOutcome
}

/**
 * 화면 판정(순수). **스위치가 꺼져 있으면 지금과 같다**: 이어 쓴 글이 없는 제보는 답장 한 줄(`admin_note`)로 그리고 입력 칸이 없다.
 * 줄 목록으로 그리는 때 = 스위치가 켜졌거나, 그 제보에 이미 이어 쓴 글이 있을 때(켰다가 끈 뒤에도 내 글이 사라지지 않게).
 */
object FeedbackThreadRules {
    fun shownThread(threads: FeedbackThreads?, reportID: String): FeedbackThread? {
        val all = threads ?: return null
        val thread = all.thread(reportID) ?: return null
        return if (all.followUpOn || thread.hasReporterLines) thread else null
    }

    /** 이어 쓰기 칸을 보이는가 — 스위치가 켜졌고 서버가 지금 쓸 수 있다고 했을 때만. */
    fun composerShown(threads: FeedbackThreads?, thread: FeedbackThread?): Boolean =
        threads?.followUpOn == true && thread?.canFollowUp == true

    /** 칸 대신 보일 한 줄(스위치가 켜졌는데 못 쓸 때). 스위치가 꺼졌으면 아무것도 말하지 않는다. */
    fun blockLine(threads: FeedbackThreads?, thread: FeedbackThread?): String? {
        if (threads?.followUpOn != true || thread == null || thread.canFollowUp) return null
        return FeedbackThreadText.block(thread.block)
    }

    /** 이어 쓸 글(앞뒤 빈칸 · 줄바꿈을 걷은 것 — 서버도 같이 걷는다). */
    fun normalized(text: String): String = swiftTrim(text)

    /** 서버 `char_length` 와 같은 셈(코드포인트). */
    fun codePoints(text: String): Int {
        var n = 0
        var i = 0
        while (i < text.length) {
            i += if (text[i].isHighSurrogate() && i + 1 < text.length && text[i + 1].isLowSurrogate()) 2 else 1
            n += 1
        }
        return n
    }

    fun isSendable(text: String, bodyMax: Int): Boolean = codePoints(normalized(text)) in 1..bodyMax

    fun counterText(text: String, bodyMax: Int): String = "${codePoints(text)}/$bodyMax"
}

/** 이력 · 이어 쓰기 문구(세 기기 같은 글 — 계약 'block 값' 표의 권하는 문구). */
object FeedbackThreadText {
    const val adminTitle = FeedbackText.replyBlockTitle
    const val mineTitle = "내가 이어 쓴 글"
    const val placeholder = "답장에 이어서 쓸 말을 적어 주세요"
    const val sendAction = "이어 쓰기"
    const val sending = FeedbackText.sending
    const val reopensHint = "이어 쓰면 제보가 다시 열려요"
    const val sendFailed = "이어 쓴 글을 보내지 못했어요. 잠시 뒤 다시 보내 주세요."
    const val empty = "이어 쓸 말을 적어 주세요."
    const val unavailable = "지금은 이어 쓸 수 없어요."
    fun tooLong(max: Int): String = "${max}자까지 쓸 수 있어요."
    fun lineCount(n: Int): String = "주고받은 글 ${n}개"

    fun block(code: String?): String = when (code) {
        "rate_limited" -> "오늘은 더 이어 쓸 수 없어요. 내일 다시 써 주세요."
        "wait_reply" -> "운영자 답을 기다리는 중이에요. 답이 오면 다시 쓸 수 있어요."
        "thread_full" -> "이 제보는 더 쓸 수 없어요. 새 제보로 보내 주세요."
        "closed" -> "처리가 끝난 제보예요. 새 제보로 보내 주세요."
        else -> unavailable
    }
}

@Serializable
data class FeedbackThreadsRequest(@SerialName("p_report_ids") val reportIds: List<String>)

@Serializable
data class FeedbackFollowUpRequest(@SerialName("p_report_id") val reportId: String, @SerialName("p_body") val body: String)

/** feedback_threads 응답 — 전부 옵셔널(칸 하나가 비어도 죽지 않는다). */
@Serializable
data class FeedbackThreadsResponse(
    @SerialName("status") val status: String? = null,
    @SerialName("followup_on") val followupOn: Boolean? = null,
    @SerialName("body_max") val bodyMax: Int? = null,
    @SerialName("threads") val threads: List<FeedbackThreadRow>? = null,
)

@Serializable
data class FeedbackThreadRow(
    @SerialName("report_id") val reportId: String? = null,
    @SerialName("report_status") val reportStatus: String? = null,
    @SerialName("can_follow_up") val canFollowUp: Boolean? = null,
    @SerialName("block") val block: String? = null,
    @SerialName("reopens") val reopens: Boolean? = null,
    @SerialName("lines") val lines: List<FeedbackLineRow>? = null,
)

@Serializable
data class FeedbackLineRow(
    @SerialName("line_id") val lineId: Long? = null,
    @SerialName("from") val from: String? = null,
    @SerialName("body") val body: String? = null,
    @SerialName("created_at") val createdAt: String? = null,
)

@Serializable
data class FeedbackFollowUpResponse(
    @SerialName("status") val status: String? = null,
    @SerialName("duplicate") val duplicate: Boolean? = null,
    @SerialName("reopened") val reopened: Boolean? = null,
    @SerialName("report_status") val reportStatus: String? = null,
    @SerialName("line") val line: FeedbackLineRow? = null,
    @SerialName("reason") val reason: String? = null,
    @SerialName("max") val max: Int? = null,
)
