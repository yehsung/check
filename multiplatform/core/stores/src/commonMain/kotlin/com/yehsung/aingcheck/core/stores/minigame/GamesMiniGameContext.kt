// 원본: Sources/CheckMobileKit/App/MobileContext.swift(허브가 읽는 칸 — session · storage · clock · links.me) @ 1b8260d
package com.yehsung.aingcheck.core.stores.minigame

import com.yehsung.aingcheck.core.foundation.platform.Collation
import com.yehsung.aingcheck.core.session.context.SessionContext
import kotlinx.coroutines.CoroutineScope

/**
 * 미니게임 허브가 기대는 문맥 — Swift `MobileContext` 중 허브가 실제로 읽는 칸만(W2-a [SessionContext] 를 넓힌다).
 *
 * - [scope]: 허브의 일이 도는 곳(Swift `@MainActor` 의 `Task {}`). 앱은 메인 디스패처, 시험은 시험 디스패처.
 * - [collation]: 오늘 순위 이름 정렬(Swift `localizedStandardCompare`).
 * - [refreshAchievementsAfterGameResult]: 판이 서버에 남은 직후 일일 미션 재조회(Swift `context.links.me?.…` — 나 스토어(W2-c)와의
 *   약한 고리). 조립 지점(W2-f 폰 문맥)이 나 스토어로 잇는다. 고리가 없으면 아무 일도 안 한다.
 */
interface GamesMiniGameContext : SessionContext {
    val scope: CoroutineScope
    val collation: Collation

    fun refreshAchievementsAfterGameResult(game: String)

    /**
     * 〔판 14 · GGL v2〕 그룹 목록(team_mine — 그룹마다 `game_blocks`)을 새로 읽는다(스위치가 켜졌을 때만). 기본은 아무것도 안 함.
     * 서버 `game_blocked` 거절 글에 어느 그룹인지 붙이려고 쓴다(입구를 미리 잠그지 않는다).
     * [force] = 서버가 `game_blocked` 로 거절했다 → 곧바로. force 가 아니면 조립은 아무것도 안 한다(게임 탭을 열 때 다시 읽지 않는다 — v2).
     */
    fun refreshGameBlocks(force: Boolean = false) {}

    /** 〔판 16 · 16번〕 내가 차단한 사람인가(자랑하기 상대에서 뺀다). 조립이 메시지 스토어의 차단 목록으로 잇는다. 기본은 아니다(서버가 막으면 그때 접는다). */
    fun isBlockedPeer(userID: String): Boolean = false
}
