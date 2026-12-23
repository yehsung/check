// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesSoccerText.swift · GamesSoccerScreen.swift(userStatus) · GamesSoccerStage.swift(disconnected · slow)
//       @ ios-soccer-1206 — Android
//
// 탱크 1:1 **폰 화면** 글(로비 줄 · 받은 신청 줄 · 판 아래 줄 · 결과 단추 · 기권 시트). 세 기기 글은 아이폰 기준 — 같은 뜻이면 같은 글.
// 코어 공용 글은 [TankDuelText] 한 곳이고, 여기는 아이폰 GamesSoccerText 가 따로 쥔 폰 몫만 옮긴다.
package com.yehsung.aingcheck.core.stores.tankduel

import com.yehsung.aingcheck.core.wire.games.TankDuelUserRow

object TankDuelPhoneText {
    /** 이 기기 글자(내 칸 이름 옆 — 아이폰은 '아이폰'). */
    const val myPlatform = "android"

    /** 판 중 사람 칸 둘째 줄 — 문제가 있을 때만(좋을 때는 기기 글자만). */
    const val disconnected = "연결 끊김"
    const val slow = "연결 느림"

    /** 이름 · 기기('콩이 · 맥'). 기기를 모르면 이름만. */
    fun nameWithDevice(name: String, platform: String?): String {
        val device = TankDuelText.platformBadge(platform) ?: return name
        return "$name · $device"
    }

    /** 1:1 판 아래 줄(판돈이 켜진 판만 — '판돈 5 · 이기면 +5'). 판돈 0 이면 null(줄을 숨긴다). */
    fun stakeFooter(stake: Long): String? = if (stake > 0) "판돈 $stake · 이기면 +$stake" else null

    /** 결과 뒤 [다시 신청] — 판돈이 있으면 '같은 판돈으로 다시 신청'(RULES §2.7). */
    fun rematch(stake: Long): String = if (stake > 0) "같은 판돈으로 다시 신청" else TankDuelText.rematch

    /** 기권 확인 시트(불투명 — RULES §2.6). */
    const val resignTitle = TankDuelText.resignConfirm
    const val resignNote = "기권하면 판돈을 잃고 전적에 패로 남아요"

    /** 받은 · 보낸 신청 둘째 줄('판돈 없이 · 42초' · '판돈 5루비 · 42초'). */
    fun inviteLine(stake: Long, secondsLeft: Int): String {
        val head = if (stake == 0L) TankDuelText.noStake else "판돈 ${stake}루비"
        return "$head · ${maxOf(0, secondsLeft)}초"
    }

    /** 순위 한 줄의 뒤('3승 1패 0무 · 9점'). */
    fun rankingLine(wins: Long, losses: Long, draws: Long, points: Long): String =
        "${TankDuelText.record(wins, losses, draws)} · ${points}점"

    const val noRanking = "아직 순위가 없어요"

    /** 로비 하는 법(아이폰 GamesTankDuelText.howTo 와 같은 글 — 규칙 한 줄 '먼저 5점 · 90초 …' 은 로비 맨 위에 이미 있어 다시 쓰지 않는다). */
    const val howToHeading = "하는 법"
    val howTo: List<String> = listOf(
        "왼쪽 막대로 움직이고, 오른쪽 막대로 겨눈 뒤 손을 떼면 쏴요",
        "탄은 벽에 세 번까지 튕기고, 1초에 한 발 나가요",
        "가운데 단추로 지뢰를 놓아요",
        "판 중에 앱을 내린 시간이 한 판에 합쳐 15초를 넘으면 져요",
    )

    /** 로비 내 전적 줄('2승 1패 0무 · 3등' — 순위를 모르면 등수 없이). */
    fun recordLine(wins: Long, losses: Long, draws: Long, rank: Long?): String =
        TankDuelText.record(wins, losses, draws) + (rank?.let { " · ${it}등" } ?: "")

    /** 판돈 덮개 칸 이름(읽기 · 시험). */
    fun stakeOption(stake: Long): String = if (stake <= 0) TankDuelText.noStake else "판돈 $stake"

    /** 사람 줄 둘째 줄(아이폰과 같은 순서 — 업데이트 전 · 할 수 없음 · 대결 중 · 집중 중 · 근무 중) + 기기 글자. */
    fun userStatus(user: TankDuelUserRow): String {
        val state = when {
            // 〔CONTRACT-GGL §6-1〕 그 사람 그룹이 탱크를 막았다 — 맨 앞 '이 게임 못 함'(아이폰 GamesTankDuelText.userStatus 와 같은 순서).
            user.gameBlocked == true -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.lobbyUserBlocked
            user.capable != true -> TankDuelText.outdated
            user.inMatch == true -> TankDuelText.inMatch
            user.focusMode == true -> TankDuelText.focused
            user.isWorking == true -> TankDuelText.working
            else -> null
        }
        return listOfNotNull(TankDuelText.platformBadge(user.platform), state).joinToString(" · ")
    }
}
