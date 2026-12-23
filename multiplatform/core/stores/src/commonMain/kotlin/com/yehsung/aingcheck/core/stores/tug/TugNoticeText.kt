// 원본: Sources/CheckCore/TugNoticeText.swift @ 4df0b18a(feat/aing-tug) — Android
//
// 아잉 줄다리기 사용자 문구 — **한 곳**(로비 · 판 · 결과 · 알림이 모두 여기서 읽는다). 맥 · 아이폰과 같은 글자.
// 이름은 '아잉 줄다리기'(대표 결정 — '생존'을 붙이지 않는다 · 드라마 다리 무대 연출 없음).
// 폰에서 다른 것은 손짓 안내뿐이다([howToPhone] — 스페이스 대신 [당기기] 단추).
package com.yehsung.aingcheck.core.stores.tug

import com.yehsung.aingcheck.core.rules.tug.TugBotLevel
import com.yehsung.aingcheck.core.rules.tug.TugRules
import com.yehsung.aingcheck.core.stores.games.DuelGroupText
import com.yehsung.aingcheck.core.wire.games.TugEndReason
import com.yehsung.aingcheck.core.wire.games.TugRPCStatus
import com.yehsung.aingcheck.core.wire.games.TugUserRow

object TugNoticeText {
    const val title = "아잉 줄다리기"
    const val tagline = "'영차' 박자에 맞춰 줄을 당겨요"
    const val someone = "사용자"
    const val oneOnOne = "1:1"
    /** 게임 허브 카드 부제 · 열기 안내(아이폰 `GamesTugPhoneText` 와 같은 글자). */
    const val cardSubtitle = "20초 동안 박자에 맞춰 당겨요"
    const val cardOpenHint = "아잉 줄다리기 로비를 열어요"

    // 로비
    const val peopleHeading = "신청할 사람"
    const val noPeople = "지금 신청할 수 있는 사람이 없어요"
    const val loadingUsers = "상대 목록을 불러오고 있어요"
    const val incomingHeading = "받은 신청"
    const val outgoingHeading = "보낸 신청"
    const val rankingHeading = "순위"
    const val rankingEmpty = "아직 순위가 없어요"
    const val rankingLoading = "순위를 불러오고 있어요"
    const val rankingRule = "승점 = 이긴 판 − 진 판"
    const val practiceHeading = "컴퓨터와 연습"
    const val practiceNote = "전적 · 루비 없이 박자를 익혀요"
    const val startPractice = "연습 시작"
    const val recordTitle = "내 전적"
    /** 맥 `howTo` 의 '스페이스' 를 손가락으로 바꾼 줄(아이폰과 같은 글자). */
    const val howToPhone = "화면의 '영차' 원에 맞춰 [당기기]를 누르세요. 박자에 맞으면 세게, 빗나가면 약하게 당겨요. 막 누르면 손이 미끄러져요."
    const val stakeHeading = "판돈"
    const val noStake = "판돈 없이"
    const val stakeNote = "이기면 건 만큼 더 받고, 비기면 돌려받아요"
    const val stakePromptCaption = "판돈을 고르세요"
    fun stake(ruby: Long): String = if (ruby == 0L) noStake else "${ruby}루비"
    fun stakePromptTitle(name: String): String = "${name}님에게 신청"
    fun challengeWithStake(stake: Long): String = if (stake <= 0) "판돈 없이 신청하기" else "${stake}루비 걸고 신청하기"
    fun incomingFrom(name: String): String = "${name}님의 신청"
    fun points(points: Long): String = "${points}점"
    const val challenge = "신청"
    const val accept = "수락"
    const val decline = "거절"
    const val cancel = "취소"
    const val working = "근무 중"
    const val inMatch = "대결 중"
    const val focused = "집중 모드"
    const val outdated = "앱 업데이트 필요"
    const val available = "대결할 수 있어요"
    fun waitingFor(name: String): String = "${name}님의 대답을 기다려요"
    fun expiresIn(seconds: Int): String = "${maxOf(0, seconds)}초 남음"
    fun record(wins: Long, losses: Long, draws: Long): String = "${wins}승 ${losses}패 ${draws}무"

    /** 사람 줄 부제 — 서열은 맥 로비 꼬리표와 같다(업데이트 > 대결 중 > 집중 > 근무 · 가능). */
    fun userStatus(user: TugUserRow): String = when {
        user.gameBlocked == true -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.lobbyUserBlocked
        !(user.capable ?: false) -> outdated
        user.inMatch == true -> inMatch
        user.focusMode == true -> focused
        user.isWorking == true -> working
        else -> available
    }

    // 판
    const val pull = "당기기"
    const val resign = "기권"
    const val backToLobby = "로비로"
    const val againPractice = "다시 연습"
    const val waitingReady = "상대를 기다려요"
    const val go = "당겨요!"
    const val judging = "판정 중…"
    const val myLine = "내 선"
    const val opponentLine = "상대 선"
    const val me = "나"
    const val connectionTrouble = "연결 확인 중"
    const val resignWarningStake = "기권하면 판돈을 잃어요"
    const val resignWarningFree = "기권하면 이 판은 진 것으로 남아요"
    fun resignWarning(stake: Long?): String = if ((stake ?: 0) > 0) resignWarningStake else resignWarningFree
    /** 기권 확인 시트 제목(아이폰 GamesTugPhoneText.resignConfirm). */
    const val resignConfirm = "기권할까요?"
    const val confirmResign = "기권하기"
    const val keepPlaying = "계속하기"
    fun pullCount(power: Int): String = "영차 $power"
    fun practiceOpponent(level: TugBotLevel): String = "컴퓨터(${levelName(level)})"
    fun levelName(level: TugBotLevel): String = when (level) {
        TugBotLevel.easy -> "쉬움"
        TugBotLevel.normal -> "보통"
        TugBotLevel.hard -> "어려움"
    }
    fun gradeText(grade: TugRules.Grade): String = when (grade) {
        TugRules.Grade.great -> "영차!"
        TugRules.Grade.good -> "좋아요"
        TugRules.Grade.ok -> "아슬아슬"
        TugRules.Grade.miss -> "빗나감"
        TugRules.Grade.slip -> "미끄러짐"
    }
    /** "0:17" — 남은 초(모르면 판 길이). */
    fun clock(seconds: Int?): String {
        val s = seconds ?: (TugRules.durationMs / 1000)
        return "0:" + maxOf(0, s).toString().padStart(2, '0')
    }

    // 결과
    const val won = "이겼어요!"
    const val lost = "졌어요"
    const val drew = "비겼어요"
    fun reasonText(reason: TugEndReason, won: Boolean?): String = when (reason) {
        TugEndReason.pull -> if (won == false) "끝까지 끌려갔어요" else "줄을 끝까지 끌어왔어요"
        TugEndReason.time -> if (won == null) "시간이 끝났어요 · 정가운데" else "시간이 끝났어요 · 리본이 더 가까운 쪽이 이겨요"
        TugEndReason.resign -> if (won == true) "상대가 기권했어요" else "기권했어요"
        TugEndReason.abandoned -> "상대가 떠났어요"
        TugEndReason.noShow -> "둘 다 준비하지 않아 무효가 됐어요(루비는 돌려받아요)"
        TugEndReason.void -> "판이 무효가 됐어요(루비는 돌려받아요)"
        TugEndReason.rounds -> when (won) {
            null -> "이긴 판 수가 같아 비겼어요(루비는 돌려받아요)"
            true -> "세 판 가운데 더 많이 이겼어요"
            false -> "상대가 세 판 가운데 더 많이 이겼어요"
        }
        TugEndReason.unknown -> ""
    }

    /** 세 판 두 판 — '2판째' · 점수 '1 : 0'(내 쪽 먼저) · 판 사이 한 줄(맥 TugNoticeText 와 같은 글). */
    /** 박자 하나의 힘 글(아잉이 머리 위 — 디자인 확정 #d_GyLV4nDDYMBE ⑦ "+3 딱!" "+2" "+1 늦음" "놓침"). 아이폰 · 맥과 같은 글. */
    fun powerLabel(hit: Int?, extra: Int): String {
        val power = TugRules.power(hit, extra)
        return when (TugRules.grade(hit, extra)) {
            TugRules.Grade.miss -> "놓침"
            TugRules.Grade.slip -> if (power > 0) "+$power 미끄러짐" else "미끄러짐"
            TugRules.Grade.great -> "+$power 딱!"
            TugRules.Grade.good -> "+$power"
            TugRules.Grade.ok -> "+$power " + (if ((hit ?: 0) > 0) "늦음" else "빠름")
        }
    }
    /** 위 막대 아래 한 줄 · 박자 점 줄 글 · '세 판 중 n판' · 바닥 가운데 선. */
    const val ribbonHint = "리본을 내 선까지 끌어오면 이 판 이겨요"
    fun beatsHit(hit: Int, total: Int): String = "박자 맞춤 $hit/$total"
    fun roundOf(n: Int, rounds: Int): String = if (rounds > 1) "세 판 중 ${n}판" else ""
    const val center = "가운데"

    fun roundLabel(n: Int): String = "${n}판째"
    fun roundScore(my: Int, opponent: Int): String = "$my : $opponent"
    fun roundBreakLine(outcome: TugOutcome?): String = when (outcome) {
        TugOutcome.win -> "이번 판은 이겼어요"
        TugOutcome.loss -> "이번 판은 졌어요"
        TugOutcome.draw -> "이번 판은 비겼어요"
        null -> ""
    }
    fun rubyDelta(delta: Long): String = if (delta > 0) "+${delta}루비" else if (delta < 0) "${delta}루비" else ""

    // 알림 · 배지
    fun bannerTitle(name: String?): String = "${displayName(name)}님이 ${title}를 신청했어요"
    fun bannerSubtitle(stake: Long): String = "$oneOnOne · ${if (stake == 0L) noStake else "판돈 ${stake}루비"}"
    fun displayName(name: String?): String {
        val trimmed = (name ?: "").trim()
        return trimmed.ifEmpty { someone }
    }
    fun matchStarted(name: String): String = "${name}님과 줄다리기가 시작돼요"

    // 상태값
    const val serverMissing = "아직 서버가 줄다리기를 준비하지 않았어요"
    const val checkConnection = "연결을 확인해 주세요"
    const val updateRequired = "이 앱으로는 아직 줄다리기를 할 수 없어요"
    const val otherDevice = "다른 기기에서 이 판을 하고 있어요"

    fun status(status: TugRPCStatus): String? = when (status) {
        TugRPCStatus.ok, TugRPCStatus.stale, TugRPCStatus.unknown -> null
        TugRPCStatus.notSignedIn -> "로그인이 필요해요"
        TugRPCStatus.suspended -> DuelGroupText.suspended
        TugRPCStatus.unsupportedClient -> updateRequired
        TugRPCStatus.invalid -> "신청할 수 없는 상대예요"
        TugRPCStatus.blackout -> "지금은 신청을 보낼 수 없는 시간이에요"
        TugRPCStatus.targetFocused -> "상대가 집중 모드예요"
        TugRPCStatus.targetOutdated -> "상대 앱이 아직 줄다리기를 몰라요"
        TugRPCStatus.busy -> "지금 다른 대결 중이에요"
        TugRPCStatus.targetBusy -> "상대가 다른 대결 중이에요"
        TugRPCStatus.alreadyPending -> "이미 보낸 신청이 있어요"
        TugRPCStatus.insufficient -> "루비가 모자라요"
        TugRPCStatus.notFound -> "없는 신청이에요"
        TugRPCStatus.notPending -> "이미 끝난 신청이에요"
        TugRPCStatus.expired -> "신청이 만료됐어요"
        TugRPCStatus.notActive -> "이미 끝난 판이에요"
        TugRPCStatus.otherDevice -> otherDevice
        // 〔판 14 · CONTRACT-GGL §4-1〕 내가 막힘 = 이름 모를 때의 한 줄(스토어 notice 가 내 blocked_games 의 이름으로 바꾸고 막힘을 다시 읽는다) ·
        //   상대가 막힘 = 그룹 이름 · 까닭을 넣지 않는다.
        TugRPCStatus.gameBlocked -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.blockedFallback
        TugRPCStatus.gameOff -> com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText.off
        TugRPCStatus.targetGameBlocked -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.targetBlocked
    }
}
