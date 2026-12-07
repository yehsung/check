// 원본: Sources/CheckMobileKit/Me/MeStoreFeedback.swift `feedbackDiagnosticsLines`(아이폰 1.0.24 51fa6a0a — B49)
package com.yehsung.aingcheck.feature.phone.push

import com.yehsung.aingcheck.core.net.realtime.RealtimeState
import com.yehsung.aingcheck.core.session.DeviceRegistrationStatus
import com.yehsung.aingcheck.core.stores.me.MeFeedbackDiagnostics

/**
 * 〔판 14 · B49 · #d_8TIkINy21S33〕 폰 제보에 실을 진단 줄 셋 — 알림 권한 · 알림 기기 · 초인종 차례(자리가 모자라면 뒤에서부터 빠진다 — 폰 제보는
 * '알림이 안 와요'가 가장 많아 알림 두 줄을 앞에 둔다). 값은 정해진 낱말과 시각뿐(토큰 값 · 기기 id 없음). 폰 조립(PhoneAppModel)이 MeStore 에 꽂는다.
 */
object PhoneFeedbackDiagnostics {
    /** 알림 권한 — 허용 · 거부 · 안 물음 · 모름(안드로이드엔 iOS 의 조용히 · 임시 허용이 없다). */
    fun pushAuthorization(status: PhonePushAuthorization): String = when (status) {
        PhonePushAuthorization.authorized -> "허용"
        PhonePushAuthorization.denied -> "거부"
        PhonePushAuthorization.notDetermined -> "안 물음"
        PhonePushAuthorization.unknown -> "모름"
    }

    fun lines(
        authorization: PhonePushAuthorization,
        device: DeviceRegistrationStatus,
        tokenFetchFailed: Boolean,
        realtime: RealtimeState,
        transportAvailable: Boolean,
    ): List<String> = listOfNotNull(
        MeFeedbackDiagnostics.line(MeFeedbackDiagnostics.pushAuthorizationLabel, pushAuthorization(authorization)),
        MeFeedbackDiagnostics.line(MeFeedbackDiagnostics.deviceLabel, MeFeedbackDiagnostics.device(device, tokenFetchFailed)),
        MeFeedbackDiagnostics.line(MeFeedbackDiagnostics.realtimeLabel, MeFeedbackDiagnostics.realtime(realtime, transportAvailable)),
    )
}
