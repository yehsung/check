// 원본: Sources/CheckMobileKit/Me/MeFeedbackDiagnostics.swift(아이폰 1.0.24 51fa6a0a — B49)
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.net.realtime.IdleReason
import com.yehsung.aingcheck.core.net.realtime.RealtimeState
import com.yehsung.aingcheck.core.rules.text.Graphemes
import com.yehsung.aingcheck.core.session.DeviceRegistrationStatus
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.FeedbackComposer
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime
import kotlin.time.Instant

/**
 * 〔판 14 · B49 · #d_8TIkINy21S33〕 폰 제보 뒤에 자동으로 붙는 진단 줄 — 맥 제보(`FeedbackDiagnostics`)와 **같은 꼴**이다:
 * 빈 줄 + 표식 + '이름표 값' 줄들. 표식이 맥과 한 글자라도 다르면 받은 제보 화면이 사람 글과 기계 줄을 가르지 못한다(시험이 원문과 견준다).
 *
 * 싣는 것(폰 제보의 '알림이 안 와요'를 되묻지 않고 가르는 셋): 알림 권한 · 알림 기기(토큰 있음/없음 · 서버 등록 시각) · 초인종(실시간 연결).
 * 앱 판 · 빌드는 따로 실리는 칸(`app_version` "Android 1.0.0 (14)")에 이미 있어 줄을 겹치지 않는다.
 * ★ 토큰 값 · 기기 id · 계정 같은 개인 값은 싣지 않는다 — 모든 값이 정해진 낱말과 시각뿐이다.
 */
object MeFeedbackDiagnostics {
    /** 맥 `FeedbackDiagnostics.marker` · 아이폰과 같은 글자. */
    const val marker = "— 자동 첨부(연결 상태) —"
    const val pushAuthorizationLabel = "알림 권한"
    const val deviceLabel = "알림 기기"

    /** 맥과 같은 이름표(받은 제보 화면에서 세 기기 줄을 같은 말로 읽는다). */
    const val realtimeLabel = "초인종"

    private val seoul = TimeZone.of("Asia/Seoul")

    /** 진단 한 줄. 값이 비면 null(이름표만 남은 줄은 붙이지 않는다). */
    fun line(label: String, value: String): String? = value.trim().takeIf { it.isNotEmpty() }?.let { "$label $it" }

    /** 서버 제약(코드포인트)과 화면 카운터(자소 묶음) 중 큰 쪽 — 이모지가 섞인 글이 진단 때문에 통째로 거절되지 않게. */
    fun measured(text: String): Int = maxOf(Graphemes.count(text), text.count { !it.isLowSurrogate() })

    /** 보낼 본문. **사용자 글이 먼저고 진단은 남는 자리에만** — 모자라면 뒤에서부터 한 줄씩 버리고, 한 줄도 못 들어가면 글만 보낸다. */
    fun compose(body: String, lines: List<String>, limit: Int = FeedbackComposer.maxBodyLength): String {
        val text = FeedbackComposer.normalized(body)
        val kept = lines.map { it.trim() }.filter { it.isNotEmpty() }.toMutableList()
        val room = limit - measured(text)
        while (kept.isNotEmpty()) {
            val attachment = "\n\n$marker\n" + kept.joinToString("\n")
            if (measured(attachment) <= room) return text + attachment
            kept.removeAt(kept.lastIndex)
        }
        return text
    }

    /**
     * 내가 보낸 제보를 다시 그릴 때의 사람 글 — 맥 `FeedbackDiagnostics.split` 과 같은 규칙(**마지막** 표식 뒤가 비지 않았을 때만 자른다 ·
     * 표식이 없으면 통째로 사람 글). 기계가 붙인 줄이 내 글처럼 보이지 않게.
     */
    fun userText(body: String): String {
        val sep = "\n\n$marker\n"
        val at = body.lastIndexOf(sep)
        if (at < 0 || body.substring(at + sep.length).isBlank()) return body
        return body.substring(0, at)
    }

    /** 초인종 — 맥 · 데스크톱(`DesktopRealtimeDiagnostics.label`)과 같은 어휘. 전송자가 없으면 그 사실을 덧붙인다(가장 조용한 결말이라). */
    fun realtime(state: RealtimeState, transportAvailable: Boolean): String {
        val label = when (state) {
            is RealtimeState.Idle -> when (state.reason) {
                IdleReason.signedOut -> "idle(signedOut)"
                IdleReason.suspended -> "idle(suspended)"
                IdleReason.disabled -> "idle(disabled)"
            }
            is RealtimeState.Connecting -> "connecting(${state.attempt})"
            is RealtimeState.Subscribed -> "subscribed"
            is RealtimeState.Reconnecting -> "reconnecting(${state.backoff.attempt})"
            is RealtimeState.Failed -> "failed(${state.v1})"
        }
        return if (transportAvailable) label else "$label · 전송자 없음"
    }

    /**
     * 알림 기기 — 토큰 **값**은 싣지 않고 있음 · 없음과, 지금 토큰 · 계정 · 판으로 서버에 등록된 서울 시각만(서명이 지금과 다르면 '서버 등록 안 됨').
     * 토큰 받기가 실패했으면 ' · FCM 실패'(아이폰은 'APNs 실패').
     */
    fun device(status: DeviceRegistrationStatus, tokenFetchFailed: Boolean): String {
        val token = if (status.hasToken) "토큰 있음" else "토큰 없음"
        val server = status.registeredAt?.let { "서버 등록 ${registeredAt(it)}" } ?: "서버 등록 안 됨"
        return "$token · $server" + if (tokenFetchFailed) " · FCM 실패" else ""
    }

    /** 서버 등록 시각 — 운영자가 읽는 서울 시각 "12-06 03:12". */
    fun registeredAt(date: SwiftDate): String {
        val t = Instant.fromEpochMilliseconds((date.timeIntervalSince1970 * 1000).toLong()).toLocalDateTime(seoul)
        fun two(n: Int) = n.toString().padStart(2, '0')
        return "${two(t.month.ordinal + 1)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}"
    }
}
