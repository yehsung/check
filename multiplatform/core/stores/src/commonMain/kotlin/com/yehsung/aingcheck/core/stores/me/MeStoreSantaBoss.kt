// 원본: Sources/check/WorkTimerStoreSantaBoss.swift @ bdf194765(맥 가지 games/santa-boss-mac-1221 — 산타 보스전 배선)
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.santaBossClearRaw
import com.yehsung.aingcheck.core.net.santaBossStartRaw
import com.yehsung.aingcheck.core.net.santaBossStateRaw
import com.yehsung.aingcheck.core.rules.santa.SantaBoss
import com.yehsung.aingcheck.core.rules.santa.SantaBossState
import com.yehsung.aingcheck.core.rules.santa.SantaBossWire
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay

// MARK: - 산타 보스전 — 폰 배선(12-21 · 대표 #d_DsRR0MIxBrlY "이 그림으로 정하고 세 기기 만들기로 넘어가기")
//
// 입구는 미션 화면 맨 위 '크리스마스 이벤트' 묶음의 산타 줄 하나(ui `EventMissionSection` — 순록 근무 미션 줄과 같은 뼈대).
// 줄은 이 조립에 판 화면이 있고([MeLinks.santaBossPlayable]) 서버 `event_boss_state` 가 open ∧ off 아님 ∧ 업데이트 필요 아님이고
// 게임 스위치에 `santa_boss` 가 없을 때만 선다. [도전] → 판 화면(안드로이드 SantaBossRoute — 웹뷰에 번들 `santa-boss.html`).
// 서버 호출 · 표(token)는 여기와 판 화면이 쥔다(웹은 모른다). 상태 읽기는 도전 미션 조회 박자(`loadAchievements`)에 같이 나간다 — 새 타이머 없음.

/** 미션 화면 산타 줄에 그릴 것(입구가 열렸을 때만 있다). */
data class SantaBossRowModel(val owned: Boolean, val until: String)

/** 시작 결과(판 화면이 웹에 `started` 로 옮긴다). */
data class SantaBossStartResult(val ok: Boolean, val status: String, val token: String?, val tries: Int?, val owned: Boolean?) {
    companion object {
        fun failure(status: String) = SantaBossStartResult(ok = false, status = status, token = null, tries = null, owned = null)
    }
}

/** 잡기 결과(웹에 `cleared` 로 옮긴다). */
data class SantaBossClearResult(val status: String, val owned: Boolean)

/** 산타 줄(입구가 닫혔으면 null — 판 화면 없는 조립 · 로그인 전 · 상태 모름 · 기간 밖 · 꺼짐 · 업데이트 필요). */
val MeStore.santaBossRow: SantaBossRowModel?
    get() {
        if (!context.meLinks.santaBossPlayable || !context.sessionStore.isSignedIn) return null
        val state = santaBossState ?: return null
        if (!state.isEntryOpen { key -> context.meLinks.isGameSwitchedOff(key) }) return null
        return SantaBossRowModel(owned = state.owned, until = SantaBossWire.untilLabel(state.endsAt))
    }

/**
 * 상점의 잠긴 산타 칸 막대에 [도전]을 세우는가 — 산타 줄이 설 때. 행사가 끝난 뒤엔 앱을 켜 둔 채라 '열림'이 남아 있어도 안 선다
 * (칸이 '크리스마스 이벤트 보상이에요'라고 말하는 옆에 [도전]이 서지 않게).
 */
val MeStore.offersSantaPlayInShop: Boolean
    get() = santaBossRow != null && !SantaBoss.isOver(context.clock.now())

/** 행사 상태를 한 번 읽는다(기다리지 않음). 떠 있으면 · 판 화면이 없는 조립이면 요청 0건. */
fun MeStore.refreshSantaBossState() {
    if (!context.meLinks.santaBossPlayable || !context.sessionStore.isSignedIn || santaBossFetchInFlight) return
    santaBossFetchInFlight = true
    val generation = context.generation
    val service = context.service
    launch {
        try {
            val protocolNumber = shopProtocolVersion()
            val response = try {
                SantaBossWire.parse(context.withSessionRetry { s -> service.santaBossStateRaw(s.accessToken, SantaBossWire.requestBody(protocolNumber)) })
            } catch (e: CancellationException) {
                throw e
            } catch (e: Throwable) {
                if (generation != context.generation) return@launch
                if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) return@launch
                // 함수가 없는 서버(바탕을 넣기 전) — 줄을 접는다. 망 오류는 마지막 값을 그대로 둔다(다음 박자가 다시 읽는다).
                if (MeWireBridge.isMissingFunction(e)) applySantaBoss(null)
                return@launch
            }
            if (generation != context.generation) return@launch
            response?.let { applySantaBoss(it.state) }
        } finally {
            if (generation == context.generation) santaBossFetchInFlight = false
        }
    }
}

/** 상태 반영(바뀔 때만 대입 — 관찰 무효화를 만들지 않게). */
internal fun MeStore.applySantaBoss(state: SantaBossState?) {
    if (santaBossState != state) santaBossState = state
}

/** 시작(`event_boss_start`). 실패 낱말은 웹이 아는 넷 + net 으로 접는다(`SantaBossWire.startFailureStatus`). 도전마다 부른다(마지막 표만 유효). */
suspend fun MeStore.santaBossStart(): SantaBossStartResult {
    if (!context.sessionStore.isSignedIn) return SantaBossStartResult.failure("net")
    val generation = context.generation
    val service = context.service
    val response = try {
        val protocolNumber = shopProtocolVersion()
        SantaBossWire.parse(context.withSessionRetry { s -> service.santaBossStartRaw(s.accessToken, SantaBossWire.requestBody(protocolNumber)) })
    } catch (e: CancellationException) {
        throw e
    } catch (e: Throwable) {
        null
    } ?: return SantaBossStartResult.failure("net")
    if (generation != context.generation) return SantaBossStartResult.failure("net")
    applySantaBoss(response.state)
    val token = response.token
    if (response.status == "ok" && token != null) {
        return SantaBossStartResult(ok = true, status = "ok", token = token, tries = response.state.tries, owned = response.state.owned)
    }
    val status = SantaBossWire.startFailureStatus(response.status)
    // 서버가 꺼 두었다 — 스위치를 다시 읽어 줄을 내린다(다른 게임과 같은 방아쇠).
    if (status == "game_off") context.meLinks.gameSwitchedOff()
    return SantaBossStartResult.failure(status)
}

/**
 * 잡기(`event_boss_clear`). 망 오류면 **같은 표로** 두 번까지 다시 보낸다(1초 · 3초 — `SantaBoss.clearRetryDelaysMs`).
 * 첫 답이 유실된 뒤의 재시도는 `bad_token` 이지만 상태의 owned 가 참이다 — 웹이 owned 로 '잡았어요'를 가린다(BRIDGE §4-2).
 * 산타를 처음 가졌으면 상점 상태를 다시 읽어 상점 · 고르기 칸을 '보유'로 세운다(보유는 서버가 말한다).
 */
suspend fun MeStore.santaBossClear(token: String, stats: Map<String, Int>): SantaBossClearResult {
    val service = context.service
    val generation = context.generation
    var attempt = 0
    while (true) {
        // 〔판 20〕 기다리는 사이 로그인이 바뀌었으면 그만둔다 — 앞 사람의 표를 다음 사람의 이름으로 보내지 않는다.
        if (generation != context.generation) return SantaBossClearResult("net", false)
        try {
            val protocolNumber = shopProtocolVersion()
            val response = SantaBossWire.parse(
                context.withSessionRetry { s -> service.santaBossClearRaw(s.accessToken, SantaBossWire.clearBody(token, protocolNumber, stats)) },
            ) ?: throw IllegalStateException("santa boss clear: bad response")
            // 늦게 온 앞 사람의 '잡았어요'를 다음 사람의 화면에 얹지 않는다.
            if (generation != context.generation) return SantaBossClearResult("net", false)
            val ownedBefore = santaBossState?.owned ?: false
            applySantaBoss(response.state)
            if (response.state.owned && !ownedBefore) launch { loadShop() }
            return SantaBossClearResult(SantaBossWire.clearStatus(response.status), response.state.owned)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Throwable) {
            if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) return SantaBossClearResult("net", false)
            if (attempt >= SantaBoss.clearRetryDelaysMs.size) return SantaBossClearResult("net", false)
            delay(SantaBoss.clearRetryDelaysMs[attempt])
            attempt += 1
        }
    }
}

/**
 * 〔12-22 입력 연결 검토 C1〕 잡기를 **스토어 수명**으로 보낸다 — 판 화면이 닫혀도(✕ · [나가기] · 뒤로) 재시도(1초 · 3초)까지 끝까지 간다.
 * 화면 범위(rememberCoroutineScope)로 보내면 닫는 순간 취소돼, 연결이 느릴 때(요청 한 번이 30초까지) 웹이 '연결이 끊겼어요 · [나가기]'를 보인 뒤
 * 나가면 잡은 산타가 서버에 안 남을 수 있었다. 맥 · 아이폰은 화면과 따로인 Task 로 같다. [onResult] 는 스토어 디스패처(앱 = 메인)에서 불린다.
 */
fun MeStore.santaBossClearDetached(token: String, stats: Map<String, Int>, onResult: (SantaBossClearResult) -> Unit): Job =
    launch { onResult(santaBossClear(token, stats)) }
