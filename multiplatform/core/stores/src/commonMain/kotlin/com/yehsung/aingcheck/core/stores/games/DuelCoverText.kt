// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesSoccerStage.swift(GamesSoccerCoverView) 의 글 — Android
//
// 1:1 판 위 덮개(느린 연결 · 가림막 · 잠깐 · 결과 확인)의 글 — **한 곳**. 덮개 화면(ui DuelCoverView)과 게임별 글이 같이 읽는다.
package com.yehsung.aingcheck.core.stores.games

object DuelCoverText {
    const val slowTitle = "연결이 느려요"
    const val slowBody = "판이 둔하거나 무효가 될 수 있어요 · 그래도 할까요?"
    const val slowContinue = "계속"
    const val slowQuit = "그만두기"
    const val slowOpponentContinued = "계속을 눌렀어요"
    const val opponentHeading = "상대"
    const val curtainOpponent = "상대 연결을 기다리는 중"
    const val curtainMine = "연결이 끊겼어요 · 다시 잇는 중"
    const val curtainBudget = "한 판에 합쳐 15초까지 기다려요"
    const val curtainHint = "잠깐 기다려요"
    const val judging = "판정 중…"
    const val resultChecking = "결과 확인 중…"

    fun slowDeadline(seconds: Int): String = "${maxOf(0, seconds)}초 안에 골라 주세요"

    /** 가림막 머리 줄 — 숫자는 바로 아래 큰 글자로 따로 보인다. */
    fun curtainTitle(mine: Boolean): String = if (mine) curtainMine else curtainOpponent
}
