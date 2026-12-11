// 〔판 14 · 아이폰 1.0.25 fc97437a 와 같은 규칙 · 대표 12-11 #82D48453 "근무시작 버튼을 눌러도 근무시작 상태로 표시가 바로 안바뀌어"〕
// 근무 시작 · 끝내기를 누르면 서버 답을 기다리지 않고 카드 · 단추 · 표정이 바뀐다. 화면만의 기록 — 서버에 시각을 싣지 않는 규칙(PhoneWorkController 머리말)은 그대로다.
package com.yehsung.aingcheck.core.stores.now

import com.yehsung.aingcheck.core.wire.SwiftDate

/**
 * 방금 누른 근무. [working] = 시작(true) · 끝내기(false). [pressedAt] = 누른 시각(앱 시계 — 시작이면 오늘 누적을 여기부터 이어 세고, 끝내기면 여기서 멈춘다).
 * [origin] = 카드 글의 출처(시작일 때만). [confirmedAfterRefresh] = 서버가 받았을 때까지 떠난 새로고침 수(null = 아직 답을 기다린다).
 */
data class NowPendingWork(
    val working: Boolean,
    val pressedAt: SwiftDate,
    val origin: NowWorkOrigin,
    val confirmedAfterRefresh: Int? = null,
) {
    /** 받은 값으로 만든 카드([card] — 지금 시각 · [atPress] — 누른 시각)에 누른 쪽을 얹는다. 둘이 같으면 부르지 않는다. */
    fun card(over: NowMyCard, atPress: NowMyCard?, now: SwiftDate): NowMyCard {
        if (working) {
            // 근무 안 함 카드의 누적은 닫힌 몫이라 시각에 따라 늘지 않는다 — 누른 때부터 흐른 시간을 더한다(서버 세션 시작 = 서버 now ≈ 누른 때).
            val elapsed = maxOf(0, now.timeIntervalSince(pressedAt).toInt())
            return over.copy(
                isWorking = true, isStale = false, sessionStartedAt = pressedAt,
                todaySeconds = over.todaySeconds + elapsed, weekSeconds = over.weekSeconds + elapsed, origin = origin,
            )
        }
        // 누른 때의 누적에서 멈춘다(서버가 닫는 시각 = 서버 now ≈ 누른 때).
        val frozen = atPress ?: over
        return over.copy(
            isWorking = false, isStale = false, sessionStartedAt = null,
            todaySeconds = frozen.todaySeconds, weekSeconds = frozen.weekSeconds, origin = NowWorkOrigin.unknown,
        )
    }
}
