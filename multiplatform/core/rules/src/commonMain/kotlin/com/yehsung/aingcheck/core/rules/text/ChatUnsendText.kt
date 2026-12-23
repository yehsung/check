// 〔판 16 다음 · 미룬 A06 · 대표 #d_x50CopV21vH0 · 그림 #d_hSyK06x0Zqj9 · #d_kEYzrwy5au9Z〕 보낸 글 10분 안 지우기 — 글은 아이폰 1.0.27 과 같다
// (모양 · 글 정본 phone-1020/pics-1218/HANDOFF-pics-1218.md A06 절 · 서버 계약 A06-chat-unsend-contract.md).
package com.yehsung.aingcheck.core.rules.text

import kotlinx.datetime.TimeZone

object ChatUnsendText {
    /** 메뉴 줄 · 확인 단추. */
    const val action = "지우기"
    const val cancel = "취소"
    /** 자리표(서버가 바꾼 본문과 같은 글자 — 판정에도 쓴다). */
    const val placeholder = "지운 글이에요"
    const val confirmTitle = "이 글을 지울까요?"
    const val confirmBodyDirect = "상대 화면에도 ‘지운 글이에요’로 바뀌어요. 이미 간 알림은 남아요."
    const val confirmBodyGroup = "그룹원 모두에게 ‘지운 글이에요’로 보여요. 이미 간 알림은 남아요."
    const val tooLate = "보낸 지 10분이 지나 지울 수 없어요"
    /** 그 밖의 실패(앱의 일반 실패 한 줄). */
    const val failed = "잠시 뒤 다시 시도해 주세요"
}

object ChatUnsendRules {
    /** 보낸 뒤 이만큼 안에서만 [지우기]를 세운다(경계는 서버가 판정 — 앱은 넉넉히 보이고 too_late 를 받아도 된다). */
    const val windowMillis: Long = 10 * 60 * 1000L

    /** 자리표로 그릴 글인가 — 본문이 정확히 '지운 글이에요'이고 사진이 없다(계약 §3 · 사람이 직접 쓴 같은 글도 자리표 — 받아들임). */
    fun isPlaceholder(body: String?, hasPhoto: Boolean): Boolean = !hasPhoto && body == ChatUnsendText.placeholder

    /** 아직 지울 수 있는 때인가(서버 시계에 맞춘 지금 · 보낸 때 ms). 보낸 때를 모르면 세우지 않는다. */
    fun isWithinWindow(createdEpochMillis: Long?, nowMillis: Long): Boolean =
        createdEpochMillis != null && nowMillis - createdEpochMillis < windowMillis

    /** 답 상태 → 할 일. */
    enum class Outcome { replaced, tooLate, reload, closeDoor, failed }

    fun outcome(status: String?, serverMissing: Boolean): Outcome = when {
        serverMissing -> Outcome.closeDoor
        status == "ok" -> Outcome.replaced
        status == "too_late" -> Outcome.tooLate
        status == "not_found" || status == "not_member" -> Outcome.reload
        status == "not_enabled" -> Outcome.closeDoor
        else -> Outcome.failed
    }
}

/** 〔A06 둘째 판 · 대표 #d_hSyK06x0Zqj9 '인스타처럼'〕 말풍선 길게 누르기 덮개의 글(아이폰 Pics1218Text 와 같다). */
object ChatPressText {
    /** 흐린 바탕(화면 읽기) — 누르면 닫힌다. */
    const val close = "닫기"
    const val translate = "번역"
    /** 그룹 대화방 카드의 신고 줄(1:1 은 BlockReportText.reportMessageAction '이 메시지 신고하기'). */
    const val reportGroup = "이 글 신고하기"

    /** 카드 맨 위 '오늘 13:52' — 날짜 줄과 같은 말(오늘 · 어제 · 9월 15일) + 말풍선 옆과 같은 24시간 시각. */
    fun timeLine(sentAt: Double, now: Double, zone: TimeZone): String =
        MessageThreadBuilder.dayLabel(sentAt, now, zone) + " " + MessageThreadBuilder.clockText(sentAt, zone)
}
