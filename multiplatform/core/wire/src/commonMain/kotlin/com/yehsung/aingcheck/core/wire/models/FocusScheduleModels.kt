// 계약: .claude/feature-survey-1218/deferred/server/A11-focus-schedule-contract.md · 아이폰 1.0.27 Sources/CheckCore/Group/FocusSchedule.swift
// 〔판 16 다음 · 미룬 A11 · 대표 #d_tovf0RgIypgx〕 정한 시간에 집중 모드를 저절로 켜기 — 예약 읽기 · 저장의 와이어.
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.encoding.Decoder

/** 예약 한 벌(서버 `schedule` 칸). 시각은 한국 시각의 분(0~1439) · 요일 비트 월=1 … 일=64(시작하는 날 기준). */
@Serializable(with = FocusSchedule.Serializer::class)
data class FocusSchedule(val startMin: Int, val endMin: Int, val days: Int, val enabled: Boolean) {
    object Serializer : SwiftDecodableSerializer<FocusSchedule>("FocusSchedule") {
        override fun deserialize(decoder: Decoder): FocusSchedule {
            val c = SwiftDecoding.keyed(decoder)
            return FocusSchedule(c.int("start_min"), c.int("end_min"), c.int("days"), c.bool("enabled"))
        }
    }
}

/**
 * `my_focus_schedule()` · `set_focus_schedule(...)` 응답(둘이 같은 모양). 칸마다 따로 읽는다 — 예약 칸 · 시각 칸이 이상한 꼴이면 그 칸만 null.
 * [until] 은 서버 글자 그대로(예약으로 켜졌을 때만 · ISO8601 '+09:00').
 */
@Serializable(with = FocusScheduleResponse.Serializer::class)
data class FocusScheduleResponse(
    val status: String? = null,
    val schedule: FocusSchedule? = null,
    val focusMode: Boolean? = null,
    val bySchedule: Boolean? = null,
    val until: String? = null,
    val field: String? = null,
) {
    object Serializer : SwiftDecodableSerializer<FocusScheduleResponse>("FocusScheduleResponse") {
        override fun deserialize(decoder: Decoder): FocusScheduleResponse {
            val c = SwiftDecoding.keyed(decoder)
            return FocusScheduleResponse(
                status = c.lossyString("status"),
                schedule = c.lossy("schedule", FocusSchedule.Serializer),
                focusMode = c.lossyBool("focus_mode"),
                bySchedule = c.lossyBool("by_schedule"),
                until = c.lossyString("until"),
                field = c.lossyString("field"),
            )
        }
    }
}

/** `set_focus_schedule(p_start_min, p_end_min, p_days, p_enabled)`. */
@Serializable
data class SetFocusScheduleRequest(
    @SerialName("p_start_min") val pStartMin: Int,
    @SerialName("p_end_min") val pEndMin: Int,
    @SerialName("p_days") val pDays: Int,
    @SerialName("p_enabled") val pEnabled: Boolean,
)
