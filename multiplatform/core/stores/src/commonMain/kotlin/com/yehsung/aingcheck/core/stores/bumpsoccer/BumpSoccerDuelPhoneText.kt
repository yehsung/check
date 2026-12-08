// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesSoccerText.swift · GamesSoccerScreen.swift(userStatus) · GamesSoccerStage.swift(disconnected · slow)
//       @ ios-soccer-1206 — Android
//
// 박치기 축구 1:1 **폰 화면** 글(로비 줄 · 받은 신청 줄 · 판 아래 줄 · 결과 단추 · 기권 시트). 세 기기 글은 아이폰 기준 — 같은 뜻이면 같은 글.
// 코어 공용 글은 [BumpSoccerDuelText] 한 곳이고, 여기는 아이폰 GamesSoccerText 가 따로 쥔 폰 몫만 옮긴다.
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelUserRow

object BumpSoccerDuelPhoneText {
    /** 이 기기 글자(내 칸 이름 옆 — 아이폰은 '아이폰'). */
    const val myPlatform = "android"

    /** 판 중 사람 칸 둘째 줄 — 문제가 있을 때만(좋을 때는 기기 글자만). */
    const val disconnected = "연결 끊김"
    const val slow = "연결 느림"

    /** 이름 · 기기('콩이 · 맥'). 기기를 모르면 이름만. */
    fun nameWithDevice(name: String, platform: String?): String {
        val device = BumpSoccerDuelText.platformBadge(platform) ?: return name
        return "$name · $device"
    }

    /** 1:1 판 아래 줄(판돈이 켜진 판만 — '판돈 5 · 이기면 +5'). 판돈 0 이면 null(줄을 숨긴다). */
    fun stakeFooter(stake: Long): String? = if (stake > 0) "판돈 $stake · 이기면 +$stake" else null

    /** 결과 뒤 [다시 신청] — 판돈이 있으면 '같은 판돈으로 다시 신청'(RULES §2.7). */
    fun rematch(stake: Long): String = if (stake > 0) "같은 판돈으로 다시 신청" else BumpSoccerDuelText.rematch

    /** 기권 확인 시트(불투명 — RULES §2.6). */
    const val resignTitle = BumpSoccerDuelText.resignConfirm
    const val resignNote = "기권하면 판돈을 잃고 전적에 패로 남아요"

    /** 받은 · 보낸 신청 둘째 줄('판돈 없이 · 42초' · '판돈 5루비 · 42초'). */
    fun inviteLine(stake: Long, secondsLeft: Int): String {
        val head = if (stake == 0L) BumpSoccerDuelText.noStake else "판돈 ${stake}루비"
        return "$head · ${maxOf(0, secondsLeft)}초"
    }

    /** 순위 한 줄의 뒤('3승 1패 0무 · 9점'). */
    fun rankingLine(wins: Long, losses: Long, draws: Long, points: Long): String =
        "${BumpSoccerDuelText.record(wins, losses, draws)} · ${points}점"

    const val noRanking = "아직 순위가 없어요"

    /** 로비 내 전적 줄('2승 1패 0무 · 3등' — 순위를 모르면 등수 없이). */
    fun recordLine(wins: Long, losses: Long, draws: Long, rank: Long?): String =
        BumpSoccerDuelText.record(wins, losses, draws) + (rank?.let { " · ${it}등" } ?: "")

    /** 판돈 덮개 칸 이름(읽기 · 시험). */
    fun stakeOption(stake: Long): String = if (stake <= 0) BumpSoccerDuelText.noStake else "판돈 $stake"

    /** 사람 줄 둘째 줄(아이폰과 같은 순서 — 업데이트 전 · 할 수 없음 · 대결 중 · 집중 중 · 근무 중) + 기기 글자. */
    fun userStatus(user: BumpSoccerDuelUserRow): String {
        val state = when {
            user.capable != true -> BumpSoccerDuelText.outdated
            // 〔판 14 · CONTRACT-GGL §6-1〕 그 사람 그룹이 축구를 막았다 — 다른 게임 로비와 같은 글 '이 게임 못 함'.
            user.gameBlocked == true -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.lobbyUserBlocked
            user.inMatch == true -> BumpSoccerDuelText.inMatch
            user.focusMode == true -> BumpSoccerDuelText.focused
            user.isWorking == true -> BumpSoccerDuelText.working
            else -> null
        }
        return listOfNotNull(BumpSoccerDuelText.platformBadge(user.platform), state).joinToString(" · ")
    }
}
