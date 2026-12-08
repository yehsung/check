// 원본 없음 — 박치기 축구 1:1 화면 렌더 · 화면 시험의 장면 세우기(아이폰 렌더 도구가 스토어 상태를 바로 넣는 것과 같은 자리).
//
// 스토어 상태(로비 · 판 · 순위 · 문 · 느린 연결 답)는 서버 응답만 쓴다(`internal set`). 화면 모듈 · 앱 시험은 서버 없이 한 장면을 그려야 해서
// 여기 한 곳으로만 넣는다. **앱 코드는 부르지 않는다** — 화면이 보는 값과 같은 칸을 채울 뿐 루프 · 보고 · 채널은 건드리지 않는다.
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelLobbyResponse
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelRankingResponse

/** 렌더 · 화면 시험 전용 — 화면이 읽는 칸에 한 장면을 넣는다(빠진 인자는 지금 값 그대로). */
fun BumpSoccerDuelStore.stagePreview(
    match: BumpSoccerDuelMatch? = this.match,
    lobby: BumpSoccerDuelLobbyResponse? = this.lobby,
    ranking: BumpSoccerDuelRankingResponse? = this.ranking,
    doorOpen: Boolean = this.doorOpen,
    slowAnswer: Boolean? = this.slowAnswer,
) {
    this.lobby = lobby
    this.match = match
    this.ranking = ranking
    this.doorOpen = doorOpen
    this.slowAnswer = slowAnswer
}
