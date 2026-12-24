// 원본: Sources/check/WorkTimerStoreEventMissions.swift @ b72e9bc0(맥 0.4.0 — 크리스마스 근무 미션 → 순록 아잉이)
package com.yehsung.aingcheck.core.stores.me

import kotlinx.coroutines.Job
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.eventMissionClaimRaw
import com.yehsung.aingcheck.core.rules.achievements.EventMission
import com.yehsung.aingcheck.core.rules.achievements.EventMissionClaimResponse
import com.yehsung.aingcheck.core.rules.achievements.EventMissionCopy

// MARK: - 기간 이벤트 미션 · 받기 — 안드로이드 배선 (크리스마스 근무 미션 → 순록 아잉이, 판 13)
//
// 대표(2026-11-23 #d_NIXcpCrxw7xF) "근무 미션 · 12-14~25 · 맥 먼저" → 기능 조사 결재 #d_KHHsREmO0EVL "추천한 11가지부터 하기"(A01 — 폰에서도
// 진행을 보고 보상을 받게). 맥 `WorkTimerStoreEventMissions` 와 같은 구조다.
//
// 조회는 **새 RPC · 새 타이머 없이** 도전 미션 박자(`loadAchievements`)의 `achievements_status` 응답에 같이 온다(최상위 `event_missions`
// — 코어 `EventMissions.kt`). 이 파일이 더하는 것은 셋이다:
//  ① 줄 — [eventMissionRows](서버 sort 순). 서버에 도전 미션이 없으면(404 · PGRST202) 없다. 시작 전 · 받기 마감 뒤엔 서버가 빈 배열을 준다.
//  ② 받기 — `event_mission_claim(p_key, p_protocol)`. 개발 아잉이 받기([claimCharacterMission])와 **같은 규약**(같은 키는 한 번에 하나 ·
//     응답이 상태를 옮김 · 받으면 상점 상태 다시 읽기)이되, 떠 있음 · 실패는 따로 센다([MeStore.eventMissionClaimsInFlight] ·
//     [MeStore.eventMissionClaimFailures]). 실패 · 거절은 어휘마다 짧은 안내를 **그 줄**에 띄운다(`EventMissionCopy.claimFailure`).
//     응답 뒤 그 줄이 사라졌으면(받기 마감 뒤 closed) 줄이 말할 수 없으니 안내줄([MeStore.eventMissionNotice])로 말한다.
//  ③ 배지 — 받을 이벤트 줄 수를 [missionClaimableCount] 에 더한다(그릴 수 있는 줄만).
// 판정은 서버가 한다 — 이 파일은 시간을 재서 [받기]를 세우지 않는다.

/**
 * 미션 화면 맨 위 '크리스마스 이벤트' 묶음의 줄. 서버에 도전 미션이 없거나 · 아직 모르거나 · 기간 밖이면 빈 목록.
 * **이 빌드가 그릴 수 있는 캐릭터(번들에 초상이 실재하는 것 — [MeStore.resolvedDrawable])의 줄만** 남긴다: `achievements_status()` 는 능력 번호를
 * 받지 않아 서버가 거를 수 없다 — 다음 이벤트가 새 캐릭터(min_protocol 13 …)를 같은 키로 내면 이 빌드는 날것의 id · 빈 초상 줄을 세우고
 * [받기]는 needs_update 만 받는다(맥과 같은 함정). 초상 목록을 아직 못 읽었으면 줄을 세우지 않는다(읽히면 관찰 상태라 다시 그려진다).
 */
val MeStore.eventMissionRows: List<EventMission>
    get() {
        if (!context.sessionStore.isSignedIn || !achievementsAvailable) return emptyList()
        val rows = achievements?.eventRows ?: return emptyList()
        if (rows.isEmpty()) return emptyList()
        val drawable = resolvedDrawable ?: return emptyList()
        return rows.filter { it.characterID in drawable }
    }

/** 받을 수 있는 이벤트 줄 수(묶음 머리 "받을 보상 N개" · [missionClaimableCount] 배지). */
val MeStore.eventMissionClaimableCount: Int get() = eventMissionRows.count { it.isClaimable }

/** 이 이벤트 줄의 [받기]가 떠 있는가. */
fun MeStore.isClaimingEventMission(key: String): Boolean = key in eventMissionClaimsInFlight

/** 이 이벤트 줄에 띄울 실패 · 거절 안내(null = 없음). */
fun MeStore.eventMissionClaimFailure(key: String): String? = eventMissionClaimFailures[key]

/**
 * 이벤트 미션 받기 — `event_mission_claim(p_key, p_protocol)`. **같은 키가 떠 있으면 요청 0건**. 번호는 이 앱의 능력 번호
 * ([shopProtocolVersion] — 순록 초상까지 있으면 12).
 */
fun MeStore.claimEventMission(key: String): Job? {
    if (!context.sessionStore.isSignedIn || !achievementsAvailable) return null
    if (key in eventMissionClaimsInFlight) return null
    eventMissionClaimsInFlight = eventMissionClaimsInFlight + key
    val generation = context.generation
    val rubyWriteAtDeparture = context.ruby.rubyWriteSerial
    val service = context.service
    return launch {
        try {
            val protocolNumber = shopProtocolVersion()
            val response = try {
                EventMissionClaimResponse.decode(
                    context.withSessionRetry { s -> service.eventMissionClaimRaw(s.accessToken, key, protocolNumber) },
                )
            } catch (e: Throwable) {
                if (generation != context.generation) return@launch
                if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) return@launch
                if (MeWireBridge.isMissingFunction(e)) {
                    // 받기 함수가 없다 = 이 서버엔 이벤트가 없다(적용 전 창) — 이벤트 줄만 접는다(누적 · 일일은 그대로).
                    foldEventMissions()
                    markEventMissionClaim(key, failure = null)
                    return@launch
                }
                // 실패는 그 줄이 말한다 — 버튼은 그대로 남아 다시 누르는 것이 재시도다.
                markEventMissionClaim(key, failure = EventMissionCopy.claimFailed)
                return@launch
            }
            if (generation != context.generation) return@launch
            applyEventMissionClaim(response, key, rubyWriteAtDeparture)
        } finally {
            if (generation == context.generation) eventMissionClaimsInFlight = eventMissionClaimsInFlight - key
        }
    }
}

/**
 * 받기 응답 반영(순수 상태 전이 — 네트워크 없음 · 상점 다시 읽기만 띄운다). 시험이 이 한 함수로 어휘별 처리를 고정한다.
 * [rubyWriteSerialAtDeparture] = 요청이 떠날 때의 루비 미러 쓰기 횟수(null 이면 비교하지 않는다 — 직접 부르는 시험).
 */
internal fun MeStore.applyEventMissionClaim(response: EventMissionClaimResponse, key: String, rubyWriteSerialAtDeparture: Int? = null) {
    // 받기 **전**에 떠난 조회가 받기 **뒤**에 도착하면 버린다(누적 받기와 같은 장부).
    noteLocalWrite(MeStore.ACHIEVEMENT_CLAIM_WRITE_KEY)
    applyAchievementStatus(response.status, rubyWriteSerialAtDeparture)
    val failure = EventMissionCopy.claimFailure(response.outcome)
    markEventMissionClaim(key, failure)
    if (failure != null && eventMissionRows.none { it.key == key }) {
        // 응답 뒤 그 줄이 사라졌다(받기 마감 뒤 closed 등) — 줄이 말할 자리가 없으니 안내줄로 한 번 말한다.
        eventMissionNotice = failure
    }
    when (response.outcome) {
        EventMissionClaimResponse.Outcome.ok -> {
            val characterID = response.claimedCharacterIDs.firstOrNull()
                ?: response.status.eventMissions.firstOrNull { it.key == key }?.characterID
                ?: return
            eventMissionNotice = EventMissionCopy.received(MeCharacterCards.displayName(characterID))
            // 보유는 서버가 말한다 — 상점 상태를 다시 읽어 고르기 · 상점 칸을 '보유'로 세운다.
            if (!noteRewardShop(got = true)) launch { loadShop() }
        }
        // 다른 기기에서 이미 받았다 — 이 폰의 상점 · 고르기가 아직 잠긴 칸일 수 있다.
        EventMissionClaimResponse.Outcome.already -> if (!noteRewardShop(got = false)) launch { loadShop() }
        else -> Unit
    }
}

/** 이벤트 받기 실패 안내를 세우거나([failure] 있음) 내린다(null). 바뀔 때만 대입한다(관찰 무효화를 만들지 않게). */
private fun MeStore.markEventMissionClaim(key: String, failure: String?) {
    val next = if (failure == null) eventMissionClaimFailures - key else eventMissionClaimFailures + (key to failure)
    if (next != eventMissionClaimFailures) eventMissionClaimFailures = next
}

/** 이 서버엔 이벤트 받기가 없다 — 그린 이벤트 줄 · 버튼은 거짓이니 접는다(다음 조회가 서버 사실로 다시 세운다). */
private fun MeStore.foldEventMissions() {
    val status = achievements ?: return
    if (status.eventMissions.isEmpty()) return
    achievements = status.copy(eventMissions = emptyList())
}
