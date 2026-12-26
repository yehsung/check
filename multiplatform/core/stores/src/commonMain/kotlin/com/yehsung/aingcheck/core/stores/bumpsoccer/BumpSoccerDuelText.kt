// 원본: Sources/CheckCore/BumpSoccerDuelText.swift @ 4cec2889(ios-soccer-1206 — 아이폰 글 기준) + 맥 5dbb33d8(tagline = rulesLine · '응답이 없어요') — Android
//
// 아잉 박치기 축구 1:1 사용자 문구 — **한 곳**(화면 · 알림 · 게임 탭 카드가 모두 여기서 읽는다). 세 기기 글은 아이폰 기준(같은 뜻이면 같은 글).
// 상태 문구는 계약 §3 표 · 끝 사유는 [BumpSoccerNoticeText.endReason](RULES §2.13). 진단 어휘(세션 · 서버 · RPC)는 쓰지 않는다.
// 맥 글(키 안내 '← → 이동 · ↑ 점프 · 스페이스 차기')은 안드로이드에 없다 — 손 단추 글은 화면 갈래 몫.
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerRules
import com.yehsung.aingcheck.core.stores.games.DuelCoverText
import com.yehsung.aingcheck.core.stores.lockstep.LockstepPinger
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelStatus

object BumpSoccerDuelText {
    /** 게임 탭 · 미니게임 목록의 짧은 이름. */
    const val shortName = "박치기 축구"
    const val title = "1:1 박치기 축구"
    const val someone = "사용자"
    const val oneOnOne = "1:1"

    /** 1:1 본판 규칙 한 줄(판 행이 없을 때 — 로비). 판이 서 있으면 판 행 규칙으로 [BumpSoccerNoticeText.rulesLine] 을 부른다(12-08). */
    val tagline: String get() = BumpSoccerNoticeText.rulesLine(BumpSoccerRules.duel)

    // 로비
    const val duelHeading = "1:1 대결"
    const val peopleHeading = "신청할 사람"
    const val noPeople = "지금 신청할 수 있는 사람이 없어요"
    const val incomingHeading = "받은 신청"
    const val outgoingHeading = "보낸 신청"
    const val rankingHeading = "순위"
    const val recordHeading = "내 전적"
    const val stakeHeading = "판돈"
    const val noStake = "판돈 없이"
    fun stake(ruby: Long): String = if (ruby == 0L) noStake else "${ruby}루비"
    const val challenge = "신청"
    const val accept = "수락"
    const val decline = "거절"
    const val cancel = "취소"
    const val working = "근무 중"
    const val inMatch = "대결 중"
    const val focused = "집중 중"
    const val outdated = "업데이트 전"

    fun waitingFor(name: String): String = "${name}님의 대답을 기다려요"
    fun record(wins: Long, losses: Long, draws: Long): String = "${wins}승 ${losses}패 ${draws}무"

    // 준비 · 느린 연결 · 카운트다운
    const val connecting = "상대와 연결을 재는 중…"
    const val waitingReady = "상대 준비를 기다려요"
    const val slowTitle = DuelCoverText.slowTitle
    const val slowBody = DuelCoverText.slowBody
    const val slowContinue = DuelCoverText.slowContinue
    const val slowQuit = DuelCoverText.slowQuit
    const val slowOpponentPicking = "상대가 고르는 중"
    const val slowOpponentContinued = DuelCoverText.slowOpponentContinued
    const val slowOpponentQuit = "그만두기를 눌렀어요"
    const val slowMineContinued = "계속을 눌렀어요 · 상대를 기다려요"
    fun slowDeadline(seconds: Int): String = DuelCoverText.slowDeadline(seconds)
    fun slowRTT(ms: Long): String = "왕복 ${ms}ms"

    /** 핑 메아리가 한 번도 없었을 때(준비 왕복 = [LockstepPinger.FALLBACK_RTT_MS] — 잰 값이 아니다) 느린 연결 카드의 왕복 자리 글(12-08). */
    const val slowNoEcho = "응답이 없어요"

    /** 느린 연결 카드 머리 오른쪽 글 — 잰 왕복이 있을 때만 'ms'. 서버 `slow_link.rtt_ms` 가 8000 이면 '응답이 없어요'. 값이 없으면 null(안 그린다). */
    fun slowRTTLine(ms: Long?): String? {
        ms ?: return null
        return if (ms == LockstepPinger.FALLBACK_RTT_MS) slowNoEcho else slowRTT(ms)
    }
    const val getReady = "곧 시작해요"

    /**
     * 세션 전 기다림 카드 한 줄. 내 최종 보고가 서버에 있는데 세션이 없으면(그 뒤 앱을 다시 켬) 판은 끝났고 결과만 기다린다.
     * [awaitingResult] = 코어 `BumpSoccerDuelStore.awaitingResult`(판 도중 다시 켜져 `lost_state` 기권 답을 기다리는 몇 초 포함) — 그동안도
     * '곧 시작해요'가 아니라 [resultChecking](12-08 세 기기 글 ① · 계약 §6-9 '결과를 기다리는 중'만 보인다).
     */
    fun waitingLine(match: BumpSoccerDuelMatch?, awaitingResult: Boolean = false): String {
        match ?: return connecting
        if (match.otherDevice) return otherDevice
        if (match.meFinalSent || awaitingResult) return resultChecking
        if (match.startAtServerMs != null) return getReady
        return if (match.meReady) waitingReady else connecting
    }

    /** 최종 보고 뒤 결과를 기다리는 카드의 아랫줄(위 '결과 확인 중…' 밑). */
    const val resultSoon = "판이 끝났어요 · 결과가 곧 나와요"

    /** 기다림 카드 아랫줄 — 판이 시작된다는 말은 결과를 기다리는 판에는 틀린 말이다. */
    fun waitingSubline(match: BumpSoccerDuelMatch?, awaitingResult: Boolean = false): String? {
        match ?: return null
        return if (match.meFinalSent || awaitingResult) resultSoon else matchStarted(match.opponentName)
    }

    // 판
    const val me = "나"
    const val opponentHeading = DuelCoverText.opponentHeading
    const val resign = "기권"
    const val resignConfirm = "기권하면 이 판은 져요 · 기권할까요?"
    const val backToLobby = "로비로"
    const val rematch = "다시 신청"
    const val curtainOpponent = DuelCoverText.curtainOpponent
    const val curtainMine = DuelCoverText.curtainMine

    /** 가림막 머리 줄 — 숫자 N 은 바로 아래 큰 글자로 따로 보인다. */
    fun curtainTitle(mine: Boolean): String = DuelCoverText.curtainTitle(mine)
    const val curtainBudget = DuelCoverText.curtainBudget
    const val curtainHint = DuelCoverText.curtainHint
    const val judging = DuelCoverText.judging
    const val resultChecking = DuelCoverText.resultChecking
    const val resumed = "다시 시작"

    /** 상대 카드 작은 글자 — 상대 기기(RULES §2.10). 모르는 기기 · 아직 모르면 null. */
    fun platformBadge(platform: String?): String? = when (platform?.lowercase()) {
        "mac" -> "맥"
        "ios" -> "아이폰"
        "android" -> "안드로이드"
        "windows" -> "윈도우"
        else -> null
    }

    /** 점수를 모를 때 점수판 · 시계 · 옆 카드 골 자리 글(12-07 K5: '0:0 · 1:00' 대신). */
    const val unknownScore = "—"

    /** 시작 연출 아래 띠 글. */
    fun introCaption(opponentName: String): String = "${displayName(opponentName)}님과 1:1"

    // 결과
    const val voidHeadline = "무효"
    fun rubyDelta(delta: Long): String = if (delta > 0) "+${delta}루비" else if (delta < 0) "${delta}루비" else ""
    const val recordFootnote = "1:1 · 전적에 남아요"

    /** 판돈 0 판의 결과 루비 줄(RULES §3.1). */
    const val noStakeResult = "판돈 없는 판이에요"

    /** 결과 카드 아랫줄 — 까닭 줄(RULES §6 끝 문구)과 겹치지 않게. */
    fun resultFootnote(isVoid: Boolean, stake: Long, delta: Long): String {
        if (isVoid) return if (stake == 0L) noStakeResult else BumpSoccerNoticeText.voidFreeTail
        if (delta != 0L) return rubyDelta(delta) + " · " + recordFootnote
        return if (stake == 0L) "판돈 없는 판 · 전적에 남아요" else recordFootnote
    }

    /** 결과 카드 점수 밑 상대 이름표(연습은 '컴퓨터'). */
    const val opponentShort = "상대"

    // 창 밖(알림 · 배너 · 게임 탭 점)
    val dotReason: String get() = "${BumpSoccerNoticeText.gameName} 1:1 신청"
    fun bannerTitle(name: String?): String = "${displayName(name)}님이 박치기 축구 1:1을 신청했어요"
    fun bannerSubtitle(stake: Long): String = "$oneOnOne · ${if (stake == 0L) noStake else "판돈 ${stake}루비"}"
    fun matchStarted(name: String): String = "${name}님과 박치기 축구가 시작돼요"
    fun displayName(name: String?): String {
        val trimmed = (name ?: "").trim()
        return trimmed.ifEmpty { someone }
    }

    // 상태값(계약 §3 표 그대로)
    const val checkConnection = "연결을 확인해 주세요"
    const val updateRequired = "앱을 업데이트해 주세요"
    const val otherDevice = "다른 기기에서 대결 중이에요"
    const val serverBusy = "지금 대결하는 사람이 많아요 · 잠시 뒤 다시 해 주세요"

    /**
     * 상태 → 화면 한 줄. null = 띄울 글 없음. 〔판 14 · CONTRACT-GGL §4-1〕 `game_blocked` = 이름 모를 때의 한 줄(스토어 notice 가 내 blocked_games 의
     * 이름으로 바꾸고 막힘을 다시 읽는다) · `target_game_blocked` = 그룹 이름 · 까닭을 넣지 않는다. 글은 판 14 GameBlockText 한 곳.
     */
    fun status(status: BumpSoccerDuelStatus): String? = when (status) {
        BumpSoccerDuelStatus.ok, BumpSoccerDuelStatus.stale, BumpSoccerDuelStatus.notActive, BumpSoccerDuelStatus.notFound,
        BumpSoccerDuelStatus.finalSent, BumpSoccerDuelStatus.unknown -> null
        BumpSoccerDuelStatus.notSignedIn -> "다시 로그인해 주세요"
        BumpSoccerDuelStatus.suspended -> "이용이 제한된 계정이에요"
        BumpSoccerDuelStatus.unsupportedClient -> updateRequired
        BumpSoccerDuelStatus.updateRequired -> "앱을 업데이트해야 할 수 있어요"
        BumpSoccerDuelStatus.targetOutdated -> "상대 앱이 아직 업데이트 전이에요"
        BumpSoccerDuelStatus.invalid -> "지금은 신청할 수 없어요"
        BumpSoccerDuelStatus.blackout -> "조용한 시간에는 신청할 수 없어요"
        BumpSoccerDuelStatus.targetFocused -> "상대가 집중 중이에요"
        BumpSoccerDuelStatus.disputeHold -> "최근 무효가 된 판이 많아 7일 동안 판돈 대결을 할 수 없어요 · 판돈 없는 판은 돼요"
        BumpSoccerDuelStatus.pairHold -> "이 상대와는 7일 동안 판돈 대결을 할 수 없어요"
        BumpSoccerDuelStatus.gameBlocked -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.blockedFallback
        BumpSoccerDuelStatus.gameOff -> com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText.off
        BumpSoccerDuelStatus.targetGameBlocked -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.targetBlocked
        BumpSoccerDuelStatus.serverBusy -> serverBusy
        BumpSoccerDuelStatus.busy, BumpSoccerDuelStatus.targetBusy -> "지금 다른 판 중이에요"
        BumpSoccerDuelStatus.alreadyPending -> "보낸 신청이 있어요"
        BumpSoccerDuelStatus.insufficient -> "루비가 모자라요"
        BumpSoccerDuelStatus.notPending -> "이미 끝난 신청이에요"
        BumpSoccerDuelStatus.expired -> "신청 시간이 지났어요"
        BumpSoccerDuelStatus.otherDevice -> otherDevice
    }

    /** 대기방 참가 실패(`room_gone` + `reason`, 계약 §9). `host_…` 이면 방이 닫혔다(null — 공용 '방이 닫혔어요'), 그 밖은 §3 문구. */
    fun roomGoneReason(reason: String?): String? {
        if (reason.isNullOrEmpty() || reason.startsWith("host_")) return null
        return status(BumpSoccerDuelStatus.of(reason))
    }

    /** 방 참가 실패가 '방이 닫힘'인가(`host_…` 또는 사유 없음). */
    fun roomGoneClosesRoom(reason: String?): Boolean = reason.isNullOrEmpty() || reason.startsWith("host_")
}
