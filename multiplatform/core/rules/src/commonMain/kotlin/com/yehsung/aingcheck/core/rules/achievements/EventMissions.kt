// 원본: Sources/CheckCore/EventMissions.swift @ b72e9bc0(맥 0.4.0 — 크리스마스 근무 미션 → 순록 아잉이)
package com.yehsung.aingcheck.core.rules.achievements

import com.yehsung.aingcheck.core.rules.character.DevAingMission
import com.yehsung.aingcheck.core.rules.format.SwiftKeyed
import com.yehsung.aingcheck.core.rules.format.SwiftValue
import com.yehsung.aingcheck.core.rules.text.TextScalars
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

// MARK: - 기간 이벤트 미션(크리스마스 근무 미션 → 순록 아잉이) — 안드로이드 판 13(맥 0.4.0 을 따라잡기)
//
// 대표(2026-11-23 #d_NIXcpCrxw7xF) "근무 미션 · 12-14~25 · 맥 먼저" → 기능 조사 결재 #d_KHHsREmO0EVL "추천한 11가지부터 하기"(A01 — 폰에서도
// 보고 받게). 서버 정본은 저장소 밖 초안 `xmas-aing/reindeer-server/reindeer_aing_event.sql`. 요점만:
//   · `achievements_status()` 응답(과 모든 받기 응답)에 **새 최상위 키** `event_missions`(배열)가 붙는다. `character_missions` 에 넣지
//     않는다 — 옛 맥 0.3.81~0.3.88 · 폰 1.0.18 · 안드로이드 판 8~12 가 그 키를 줄로 그린다(새 키는 옛 앱이 버린다).
//   · 항목: {key, character_id, title, subtitle, target_seconds, progress_seconds, starts_at, ends_at, claim_until,
//            state: "open"|"ended", achieved, claimed, sort}. 시각은 KST 고정 오프셋 ISO-8601("2026-12-14T00:00:00+09:00").
//     보이는 때는 starts_at ≤ 지금 < claim_until 뿐이다(시작 전 · 받기 마감 뒤엔 빈 배열). ends_at 뒤에는 state 'ended' · 진행 멈춤.
//   · 받기 `event_mission_claim(p_key, p_protocol)` — 응답 = 상태 모양 + `status`(achievement_character_claim 과 같은 낱말 +
//     not_open · closed) · `claimed_now:[{key, title, character_id}]` · (needs_update 면) `min_protocol`.
//
// 이 파일이 지키는 것(맥과 같은 규약):
// ① 디코드가 통째로 죽지 않는다 — 칸이 없거나 모양이 틀린 항목은 그 항목만 버린다(키 · 캐릭터 · 제목 · 목표가 없으면 그릴 수 없다).
//    키가 없는 옛 서버는 빈 목록이다.
// ② "받았다"는 서버가 말한다 — 클라가 시간을 재서 [받기]를 세우지 않는다(`achieved && !claimed` 만). 받음은 늦게 온 옛 응답에 되돌아가지
//    않는다([AchievementStatus.merged]).
// ③ 화면 문구(제목 · 부제)는 서버 글자다. 진행 숫자("N/20시간") · 끝남 · 실패 안내만 여기([EventMissionCopy])에 있다.

/** 이벤트 미션 한 줄(`event_missions[]` 항목 하나). 생성은 [of] 로만 — 값을 자르는 규칙이 거기 있다. */
data class EventMission(
    val key: String,
    /** 보상 캐릭터 id(지금은 `aing_reindeer`). */
    val characterID: String,
    val title: String,
    /** 부제(비어 있을 수 있다). */
    val subtitle: String,
    /** 목표 초(1 이상). */
    val targetSeconds: Long,
    /** 진행 초(0 이상 — 목표를 넘을 수 있다: 서버는 자르지 않는다). */
    val progressSeconds: Long,
    val startsAt: SwiftDate?,
    val endsAt: SwiftDate?,
    val claimUntil: SwiftDate?,
    val phase: Phase,
    /** 채웠다. **받았으면 언제나 참이다.** */
    val achieved: Boolean,
    val claimed: Boolean,
    /** 화면 순서(작을수록 위). 없으면 맨 뒤. */
    val sort: Long,
) {
    /** 서버 `state` — 기간 중(running ← "open" — `open` 은 코틀린 낱말이라 이름만 다르다) · 기간 끝(ended, 받기 마감 전까지 항목이 남는다 · 진행은 멈춘 값). */
    enum class Phase(val wire: String) {
        running("open"), ended("ended");

        companion object {
            fun fromWire(raw: String?): Phase? = entries.firstOrNull { it.wire == raw }
        }
    }

    /** 줄이 그리는 상태(다섯 그림 중 넷 — '끝남 · 채움'은 [claimable] 그대로다: 받기 마감 전이니 [받기]가 선다). */
    enum class RowState {
        /** 기간 중 · 아직 못 채웠다 — 진행 막대 · "N/20시간". */
        inProgress,
        /** 채웠고 아직 안 받았다 — [받기 + 초상](기간 중이든 끝났든). */
        claimable,
        /** 받았다 — "✓ 받음". */
        claimed,
        /** 기간이 끝났는데 못 채웠다 — 흐리게 '끝났어요'(받기 없음). */
        endedUnmet,
    }

    /** [받기]가 서는 줄 — 채웠고 아직 안 받았다(기간이 끝났어도 항목이 보이는 동안은 받기 마감 전이다). */
    val isClaimable: Boolean get() = achieved && !claimed

    val isEnded: Boolean get() = phase == Phase.ended

    val rowState: RowState
        get() = when {
            claimed -> RowState.claimed
            achieved -> RowState.claimable
            isEnded -> RowState.endedUnmet
            else -> RowState.inProgress
        }

    /** 진행 막대 채움 0…1. 채웠으면 1. */
    val fraction: Double
        get() = if (achieved) 1.0 else (progressSeconds.toDouble() / targetSeconds.toDouble()).coerceIn(0.0, 1.0)

    /** 목표 시간(시간 단위 — 올림: 72000초 = 20). 화면이 목표를 실제보다 작게 말하지 않게. */
    val targetHours: Long get() = maxOf(1L, (targetSeconds + 3_599) / 3_600)

    /** 진행 시간(시간 단위 — 내림 · 목표에서 자른다: 19시간 59분은 19, 채웠다고 말하지 않는다). */
    val progressHours: Long get() = minOf(targetHours, progressSeconds / 3_600)

    /** 받은 것으로 굳힌 사본([AchievementStatus.merged]). */
    fun markedClaimed(): EventMission =
        copy(progressSeconds = maxOf(progressSeconds, targetSeconds), achieved = true, claimed = true)

    companion object {
        /** Swift `init(...)` — 목표는 1 이상 · 진행은 0 이상 · 받았으면 채운 것. */
        fun of(
            key: String, characterID: String, title: String, subtitle: String = "", targetSeconds: Long,
            progressSeconds: Long = 0, startsAt: SwiftDate? = null, endsAt: SwiftDate? = null, claimUntil: SwiftDate? = null,
            phase: Phase = Phase.running, achieved: Boolean = false, claimed: Boolean = false, sort: Long = Long.MAX_VALUE,
        ): EventMission = EventMission(
            key, characterID, title, subtitle, maxOf(1L, targetSeconds), maxOf(0L, progressSeconds), startsAt, endsAt, claimUntil,
            phase, achieved || claimed, claimed, sort,
        )

        /**
         * 관대한 항목 디코드. 키 · 캐릭터 · 제목 · 목표(1 이상)가 없으면 null — 그 항목만 버린다(날것의 키나 0 목표를 그리지 않는다).
         * 받음 · 달성 칸이 없거나 모양이 틀리면 **아니다**(받았다고 그리면 안 준 캐릭터를 준 것처럼, 채웠다고 그리면 서버가 안 줄 [받기]를 세운다).
         */
        internal fun lossy(element: JsonElement): EventMission? {
            val obj = element as? JsonObject ?: return null
            val c = SwiftKeyed(obj)
            val key = c.lossyString("key")?.takeIf { it.isNotEmpty() } ?: return null
            val characterID = c.lossyString("characterId")?.takeIf { it.isNotEmpty() } ?: return null
            val title = c.lossyString("title")?.let(TextScalars::trimmingWhitespacesAndNewlines)?.takeIf { it.isNotEmpty() } ?: return null
            val target = AchievementLossy.int(c, "targetSeconds")?.takeIf { it > 0 } ?: return null
            return of(
                key = key,
                characterID = characterID,
                title = title,
                subtitle = c.lossyString("subtitle")?.let(TextScalars::trimmingWhitespacesAndNewlines) ?: "",
                targetSeconds = target,
                progressSeconds = AchievementLossy.int(c, "progressSeconds") ?: 0,
                startsAt = date(c.lossyString("startsAt")),
                endsAt = date(c.lossyString("endsAt")),
                claimUntil = date(c.lossyString("claimUntil")),
                // 'ended' 만 끝이다. 칸이 없거나 모르는 낱말이면 기간 중으로 읽는다(서버가 기간 밖이면 항목 자체를 안 준다).
                phase = Phase.fromWire(c.lossyString("state")) ?: Phase.running,
                achieved = c.lossyBool("achieved") ?: false,
                claimed = c.lossyBool("claimed") ?: false,
                sort = AchievementLossy.int(c, "sort") ?: Long.MAX_VALUE,
            )
        }

        /** "+09:00" ISO-8601(소수 없음 · 있음 둘 다 — [SwiftISO8601.parse] 가 소수 판 → 기본 판 순서로 읽는다). */
        internal fun date(raw: String?): SwiftDate? {
            val text = raw?.let(TextScalars::trimmingWhitespaces)?.takeIf { it.isNotEmpty() } ?: return null
            return SwiftISO8601.parse(text)
        }
    }
}

// MARK: - 문구(순수 — 맥 `EventMissionCopy` 와 한 글자도 다르지 않다)

object EventMissionCopy {
    /** 미션 화면 맨 위 묶음 머리. 〔판 16〕 1월 행사를 대비해 '크리스마스 이벤트' → '이벤트'(맥 · 아이폰 같은 글자 — 순록 잠긴 칸 글자는 그대로). */
    const val sectionTitle = "이벤트"
    /** 기간이 끝났는데 못 채운 줄의 오른쪽 글자(진행 숫자 자리). */
    const val endedMark = "끝났어요"

    /** 진행 숫자("7/20시간"). */
    fun count(mission: EventMission): String = "${mission.progressHours}/${mission.targetHours}시간"

    /**
     * 줄 읽기 글자(톡백 — 안드로이드 판 13). 받을 수 있는 줄은 [받기] 단추가 따로 읽히므로 "달성했어요"까지만.
     * [name] = 받는 캐릭터의 화면 이름(이 빌드의 카드 이름).
     */
    fun accessibility(mission: EventMission, name: String): String = when (mission.rowState) {
        EventMission.RowState.inProgress -> "${mission.title}, ${count(mission)}, 달성하면 $name"
        EventMission.RowState.claimable -> "${mission.title}, 달성했어요"
        EventMission.RowState.claimed -> "${mission.title}, $name 받음"
        EventMission.RowState.endedUnmet -> "${mission.title}, ${count(mission)}, $endedMark"
    }

    /** 받기 성공 한 줄(미션 화면 안내줄 — 개발 아잉이와 같은 문장). */
    fun received(name: String): String = DevAingMission.received(name)

    // ── 받기 실패 · 거절 안내(그 줄의 부제 자리 — 짧게) ──
    /** 네트워크 · 5xx · 해석 실패 · 모르는 어휘 — 누적 줄과 같은 문장(다시 누르는 것이 재시도). */
    const val claimFailed = AchievementNoticeText.claimFailedRow
    /** 능력 번호가 모자란다(`needs_update`) — 맥 `RummyNoticeText.updateRequired` 낱말 그대로. */
    const val needsUpdate = "앱을 업데이트해 주세요"
    /** 아직 이벤트 전(`not_open`). */
    const val notOpen = "아직 이벤트 전이에요"
    /** 받기 마감 뒤(`closed`). */
    const val closed = "받기 기간이 끝났어요"
    /** 목표 미달(`not_met`). */
    const val notMet = "아직 다 못 채웠어요"
    /** 서버가 모르는 키(`unknown_key`). */
    const val unknownKey = "지금은 받을 수 없어요"

    /**
     * 받기 응답의 결과 → 그 줄에 띄울 안내. null = 실패가 아니다(받음 · 이미 받음 · 숨김 — 줄은 응답 모양 그대로 맞춰진다).
     * 어휘가 없거나 모르는 낱말이면(`outcome == null`) 실패 문장이다 — 이 버튼은 아무것도 못 받았다.
     */
    fun claimFailure(outcome: EventMissionClaimResponse.Outcome?): String? = when (outcome) {
        EventMissionClaimResponse.Outcome.ok, EventMissionClaimResponse.Outcome.already, EventMissionClaimResponse.Outcome.hidden -> null
        EventMissionClaimResponse.Outcome.needsUpdate -> needsUpdate
        EventMissionClaimResponse.Outcome.notOpen -> notOpen
        EventMissionClaimResponse.Outcome.closed -> closed
        EventMissionClaimResponse.Outcome.notMet -> notMet
        EventMissionClaimResponse.Outcome.unknownKey -> unknownKey
        null -> claimFailed
    }
}

// MARK: - 와이어

/** `event_mission_claim(p_key, p_protocol)` 본문. 키 둘을 **언제나** 싣는다 — 서버가 능력 번호로 그림 없는 클라를 거른다(`needs_update` — 순록은 12). */
data class EventMissionClaimRequest(val pKey: String, val pProtocol: Int) {
    fun body(): JsonObject = JsonObject(mapOf("p_key" to JsonPrimitive(pKey), "p_protocol" to JsonPrimitive(pProtocol)))
}

/** `event_mission_claim` 응답 — 상태 모양([AchievementStatus] — `event_missions` 포함) + 이 호출의 결과(`status`) · 받은 캐릭터. */
data class EventMissionClaimResponse(
    val status: AchievementStatus,
    /** null = 모르는 어휘 · 칸 없음. */
    val outcome: Outcome?,
    /** 이 호출이 실제로 준 캐릭터(`claimed_now[].character_id`). */
    val claimedCharacterIDs: List<String> = emptyList(),
    /** `needs_update` 면 서버가 요구한 능력 번호. 그 밖엔 null. */
    val minProtocol: Long? = null,
) {
    /** 서버 결과 어휘(`status`) — `achievement_character_claim` 의 낱말 + `not_open` · `closed`. */
    enum class Outcome(val wire: String) {
        /** 이번에 받았다. */
        ok("ok"),
        /** 이미 받았다(또는 다른 길로 가졌다) — 오류가 아니다. */
        already("already"),
        /** 아직 못 채웠다. */
        notMet("not_met"),
        /** 숨김 계정 — 달성하지 않는다. */
        hidden("hidden"),
        unknownKey("unknown_key"),
        /** 이 클라의 능력 번호로는 그 캐릭터를 못 그린다(`min_protocol` 이 같이 온다). */
        needsUpdate("needs_update"),
        /** 아직 이벤트 시작 전. */
        notOpen("not_open"),
        /** 받기 마감 뒤. */
        closed("closed"),
        ;

        companion object {
            fun fromWire(raw: String?): Outcome? = entries.firstOrNull { it.wire == raw }
        }
    }

    companion object {
        /** 관대한 디코드(서비스 디코더 — 키는 convertFromSnakeCase). 최상위가 객체가 아니면 SwiftDecodingError. */
        fun decode(element: JsonElement): EventMissionClaimResponse {
            val state = AchievementStatus.decode(element)
            val c = SwiftKeyed(SwiftValue.obj(element))
            val ids = AchievementLossy.list(c, "claimedNow")?.mapNotNull { e ->
                (e as? JsonObject)?.let { SwiftKeyed(it).lossyString("characterId") }?.takeIf { it.isNotEmpty() }
            } ?: emptyList()
            return EventMissionClaimResponse(state, Outcome.fromWire(c.lossyString("status")), ids, AchievementLossy.int(c, "minProtocol"))
        }
    }
}
