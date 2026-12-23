// 원본 없음 — 탱크 1:1 화면 렌더 · 화면 시험의 장면 세우기(아이폰 렌더 도구가 스토어 상태를 바로 넣는 것과 같은 자리).
//
// 스토어 상태(로비 · 판 · 순위 · 문 · 느린 연결 답)는 서버 응답만 쓴다(`internal set`). 화면 모듈 · 앱 시험은 서버 없이 한 장면을 그려야 해서
// 여기 한 곳으로만 넣는다. **앱 코드는 부르지 않는다** — 화면이 보는 값과 같은 칸을 채울 뿐 루프 · 보고 · 채널은 건드리지 않는다.
package com.yehsung.aingcheck.core.stores.tankduel

import com.yehsung.aingcheck.core.wire.games.TankDuelLobbyResponse
import com.yehsung.aingcheck.core.wire.games.TankDuelRankingResponse

/**
 * 렌더 · 화면 시험 전용 표시(12-08 — 공개 함수였던 [stagePreview] 를 시험 전용으로). Kotlin `internal` 은 모듈 밖(화면 · 폰 조립 · 앱 시험)에서 못 부르므로
 * **오류 수준 동의(opt-in)** 로 막는다 — 시험 파일만 `@file:OptIn(TankDuelPreviewOnly::class)` 로 연다. 앱 코드가 부르면 컴파일이 멈추고,
 * `TankDuelPreviewOnlyContractTest` 가 main 소스에 이 이름이 없는지 한 번 더 본다.
 */
@RequiresOptIn(level = RequiresOptIn.Level.ERROR, message = "탱크 1:1 장면 세우기는 렌더 · 화면 시험 전용이다 — 앱 코드는 서버 응답으로만 상태를 바꾼다")
@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.FUNCTION)
annotation class TankDuelPreviewOnly

/** 렌더 · 화면 시험 전용 — 화면이 읽는 칸에 한 장면을 넣는다(빠진 인자는 지금 값 그대로). */
@TankDuelPreviewOnly
fun TankDuelStore.stagePreview(
    match: TankDuelMatch? = this.match,
    lobby: TankDuelLobbyResponse? = this.lobby,
    ranking: TankDuelRankingResponse? = this.ranking,
    doorOpen: Boolean = this.doorOpen,
    slowAnswer: Boolean? = this.slowAnswer,
    /** 판 도중 다시 켜진 앱이 `lost_state` 기권을 내고 답을 기다리는 장면(12-08 세 기기 글 ① 렌더 — [TankDuelStore.awaitingResult]). */
    resignedLostState: Boolean = false,
    /** 〔판 14 · GGL v2〕 수락했는데 서버가 같은 그룹 사람끼리라 거절한 받은 신청 id(그 카드는 까닭 + [거절]만 — [TankDuelStore.acceptRefusedIDs]). */
    acceptRefused: Set<String> = this.acceptRefusedIDs,
    /** 결과 두 단추가 켜진 장면(앱은 결과가 뜬 뒤 잠깐 있다 켠다 — 렌더는 켜진 모습을 본다). */
    resultUnlocked: Boolean = this.resultUnlocked,
) {
    match?.let { if (resignedLostState) lostStateResigned.add(it.id) else lostStateResigned.remove(it.id) }
    this.lobby = lobby
    this.match = match
    this.ranking = ranking
    this.doorOpen = doorOpen
    this.slowAnswer = slowAnswer
    this.acceptRefusedIDs = acceptRefused.mapTo(LinkedHashSet()) { it.lowercase() }
    this.resultUnlocked = resultUnlocked
}
