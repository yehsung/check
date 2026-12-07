// 원본: Sources/CheckCore/BumpSoccerPracticeText.swift @ feat/bump-soccer-mac-1206 8da3fc60 · 폰 줄은 아이폰 GamesSoccerText.swift(ios-soccer-1206 작업 중) 꼴
//
// 연습 화면 문구 한 곳 — 맥 · 아이폰 · 안드로이드가 같은 글을 쓴다. 폰은 조작이 화면 단추라 맥의 키 안내를 쓰지 않는다(단추 글자가 곧 안내).
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerPracticeLevel

object BumpSoccerPracticeText {
    /** 연습 상대(게임 말 — 이 카드만 사람 이름 대신 쓴다). */
    const val cpuName = "살구 아잉"
    const val cpuCaption = "컴퓨터"
    const val meShort = "나"
    const val opponentShort = "컴퓨터"
    const val subtitle = "컴퓨터와 연습"
    const val headerChip = "연습 · " + BumpSoccerNoticeText.noRecord
    const val resultFootnote = "연습이라 루비 · 기록이 없어요"

    fun introCaption(level: BumpSoccerPracticeLevel): String = cpuName + " · " + BumpSoccerNoticeText.levelName(level)

    /** 판 위 글자 효과(1:1 판도 같은 글). */
    const val goal = "골!"
    const val ownGoal = "자책골!"
    const val boing = "뽀잉!"
    const val start = "시작!"
    const val golden = "연장!"

    const val keyJump = "점프"
    const val keyKick = "차기"

    const val quit = "그만하기"
    const val again = "다시 하기"
    const val toLobby = "로비로"
    const val resume = "이어하기"
    const val pausedTitle = "멈췄어요"

    const val lobbyTitle = "컴퓨터와 연습"
    const val lobbyLine = cpuName + "과 한 경기 · 루비 · 기록 없이"
    const val lobbyRules = "60초 · 먼저 5골 · 같으면 연장 30초"
    /** 로비 1:1 줄 오른쪽(왼쪽 이름표가 이미 '1:1' — 같은 글을 한 줄에 두 번 쓰지 않는다 · 12-07 검토). */
    const val duelSoon = "곧 열려요"

    /** 세기 단추 아랫줄(하늘). */
    fun skyName(level: BumpSoccerPracticeLevel): String = when (level) {
        BumpSoccerPracticeLevel.easy -> "아침 하늘"
        BumpSoccerPracticeLevel.normal -> "해질녘"
        BumpSoccerPracticeLevel.hard -> "밤 경기"
    }

    fun resultAccessibility(mine: Long, theirs: Long): String =
        BumpSoccerNoticeText.practiceResult(mine, theirs) + " · " + BumpSoccerNoticeText.noRecord
}

/** 폰(아이폰 · 안드로이드)에만 있는 줄 — 아이폰 GamesSoccerText 와 같은 글. */
object BumpSoccerPhoneText {
    const val title = BumpSoccerNoticeText.gameName
    const val cardSubtitle = "1:1 대결 · 컴퓨터와 연습도 돼요"
    const val cardOpenHint = "박치기 축구 화면을 열어요"
    const val jump = BumpSoccerPracticeText.keyJump
    const val kick = BumpSoccerPracticeText.keyKick
    const val moveLeft = "왼쪽으로"
    const val moveRight = "오른쪽으로"
    const val pause = "일시정지"
    const val back = "게임"
    const val practiceHeading = BumpSoccerPracticeText.lobbyTitle
    const val practiceStart = "연습 시작"
    const val pausedHint = "이어하기를 누르면 3-2-1 뒤에 이어 가요"
    const val howToHeading = "하는 법"
    /**
     * 규칙 한 줄([BumpSoccerPracticeText.lobbyRules])은 로비 맨 위에 이미 있어 여기 다시 쓰지 않는다(아이폰 944fa620 과 같은 결정 —
     * 같은 화면에 같은 글 두 번 금지). 아이폰의 '앱을 내린 시간 15초' 줄은 1:1 판 규칙이라 1:1 화면이 들어올 때 함께 붙인다.
     */
    val howTo: List<String> = listOf(
        "◀ ▶ 는 누르는 동안 움직이고, 점프 · 차기는 누를 때마다 한 번",
        "공을 머리로 받거나 차서 오른쪽 골대에 넣어요",
    )

    fun levelOption(level: BumpSoccerPracticeLevel): String =
        "${BumpSoccerNoticeText.levelName(level)} · ${BumpSoccerPracticeText.skyName(level)}"

    /** 연습 사람 줄 오른쪽('컴퓨터 · 보통'). */
    fun cpuLine(level: BumpSoccerPracticeLevel): String = "${BumpSoccerPracticeText.cpuCaption} · ${BumpSoccerNoticeText.levelName(level)}"

    /** 판 시계 '0:47' · 연장이면 '연장 0:12'(맥 BumpSoccerScene.clock 그대로 — 초는 엔진 `secondsLeft`). */
    fun clock(seconds: Long, golden: Boolean): String {
        val s = maxOf(seconds, 0)
        val text = "${s / 60}:${(s % 60).toString().padStart(2, '0')}"
        return if (golden) "연장 $text" else text
    }
}
