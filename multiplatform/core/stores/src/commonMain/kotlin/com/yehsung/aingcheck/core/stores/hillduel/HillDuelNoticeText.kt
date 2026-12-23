// 원본: Sources/CheckCore/HillDuelNoticeText.swift @ bb540cd4 · 24449481(feat/hill-drive-1206 — 유령 칩 ghostChip) · 7f6c30cf(H5 · H6 · H7 신청 글) — Android
//
// 아잉 언덕 드라이브 1:1 사용자 문구 — **한 곳**(화면 · 카드 칩 · 배지 · 알림이 모두 여기서 읽는다). 맥과 같은 글자다.
// 다른 것은 조작 줄 하나 — 맥은 키(→ · D / ← · A), 폰은 아래 페달 둘이다(안드로이드 혼자 판 `GamesMiniGameText` 와 같은 말).
// 규칙 글은 설계서 §9 · 대표 결정 #d_BUsrA9tavC4Q(추천대로): 같은 길 동시 출발 · 1,000 m 먼저 또는 3분 뒤 더 멀리 ·
// 넘어지면 3초 쉬고 조금 뒤에서 다시 · 커피가 떨어지면 내 판은 거기서 끝.
package com.yehsung.aingcheck.core.stores.hillduel

import com.yehsung.aingcheck.core.rules.format.TokenNumberFormatter
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.stores.games.DuelGroupText
import com.yehsung.aingcheck.core.wire.games.HillDuelEndReason
import com.yehsung.aingcheck.core.wire.games.HillDuelRPCStatus
import kotlin.math.ceil

object HillDuelNoticeText {
    const val title = "1:1 언덕 드라이브"
    const val gameName = "아잉 언덕 드라이브"
    const val tagline = "같은 길 동시 출발 · 1,000 m에 먼저 닿으면 이겨요"
    const val someone = "사용자"

    // 로비
    const val peopleHeading = "신청할 사람"
    const val noPeople = "지금 신청할 수 있는 사람이 없어요"
    const val incomingHeading = "받은 신청"
    const val outgoingHeading = "보낸 신청"
    const val rankingHeading = "순위"
    const val rankingEmpty = "아직 순위가 없어요"
    const val rankingRule = "승점 = 이긴 판 − 진 판"
    const val howToHeading = "이기는 법"
    const val howTo = "같은 길을 동시에 출발해요. 1,000 m에 먼저 닿거나, 3분이 지났을 때 더 멀리 간 사람이 이겨요. 상대 차는 반투명 유령으로 보여요."
    const val stakeHeading = "판돈"
    const val noStake = "판돈 없이"
    fun stake(ruby: Long): String = if (ruby == 0L) noStake else "${ruby}루비"
    const val challenge = "신청"
    const val accept = "수락"
    const val decline = "거절"
    const val cancel = "취소"
    const val working = "근무 중"
    const val inMatch = "대결 중"
    const val focused = "집중 모드"
    const val outdated = "앱 업데이트 필요"
    fun waitingFor(name: String): String = "${name}님의 대답을 기다려요"
    fun expiresIn(seconds: Int): String = "${maxOf(0, seconds)}초 남음"
    fun record(wins: Long, losses: Long, draws: Long): String = "${wins}승 ${losses}패 ${draws}무"
    const val stakeNote = "이기면 건 만큼 더 받고, 비기면 돌려받아요"

    // 폰에만 있는 줄(카드 부제 · 로비 안내 · 불러오는 동안 · 순위 승점 · 앱 나가기 경고 · 기권 확인)은 [HillDuelPhoneText](아이폰 글 그대로).
    const val cardOpenHint = "1:1 언덕 드라이브 로비를 열어요"

    // 판
    /** 판 중 머리 판돈 칩(맥 판 머리 · 아이폰 판 머리와 같은 말). 받은 · 보낸 신청 줄은 [inviteStake](루비 낱말이 붙는다). */
    fun stakeChip(stake: Long): String = if (stake == 0L) noStake else "판돈 $stake · 이기면 +$stake"
    const val me = "나"
    const val opponentHeading = "상대"
    const val resign = "기권"
    const val backToLobby = "로비로"
    const val waitingReady = "상대를 기다려요"

    /** 준비 기다림 카드의 부제. '다른 기기에서 이 판을 하고 있어요' 카드에는 붙이지 않는다(H2 — 이미 달리는 판에도 거짓말이 된다 · 아이폰 7cc8be12). */
    const val getReady = "곧 출발해요"
    const val go = "출발!"
    const val judging = "판정 중…"
    const val connectionTrouble = "연결 확인 중"
    const val crashPause = "3초 쉬고 조금 뒤에서 다시 출발해요"
    fun respawnIn(seconds: Int): String = "${maxOf(1, seconds)}초 뒤 다시 출발"
    const val outOfCoffee = "커피가 떨어졌어요 · 내 판은 여기까지"

    /**
     * 다시 켠 판의 끝 · 결과 문구(G2 — 대표 결정, 세 기기 같은 글). 출발 30초가 지난 판에서 앱을 다시 켜면 새 엔진은 이어 붙일 수 없어
     * 커피가 이미 떨어져 있고 판은 다시 켠 자리(서버 거리 그대로)에서 끝난다 — '커피가 떨어졌어요' 대신 이 말을 쓴다.
     * 3분이 이미 지난 뒤(판정 기다림) 다시 켠 판은 이 말이 아니라 [timeUpLine](H4 — 판은 3분 끝으로 끝났다).
     */
    const val restartStopped = "앱을 다시 켜서 이 판은 여기서 멈췄어요"
    const val finishedLine = "결승! 상대를 기다려요"
    const val timeUpLine = "3분 끝! 판정을 기다려요"
    fun meters(m: Int): String = "${TokenNumberFormatter.grouped(m.toLong())} m"
    fun remaining(seconds: Int): String {
        val s = maxOf(0, seconds)
        return "남은 시간 ${s / 60}:${(s % 60).toString().padStart(2, '0')}"
    }
    fun gap(meters: Int): String = if (meters == 0) "나란히" else if (meters > 0) "$meters m 앞" else "${-meters} m 뒤"
    const val statRunning = "달리는 중"
    const val statCrashed = "넘어짐 · 쉬는 중"
    const val statOut = "커피 끝"
    const val statGoal = "결승"

    /** 상대 줄 — gap 은 '나 − 상대'(상대 쪽에서 읽으면 부호가 뒤집힌다). 달리는 중일 때만 간격을 붙인다. */
    fun opponentStatus(status: HillGame.DuelStatus?, gap: Int?): String {
        val head = when (status) {
            HillGame.DuelStatus.respawning -> statCrashed
            HillGame.DuelStatus.outOfCoffee -> statOut
            HillGame.DuelStatus.finished -> statGoal
            HillGame.DuelStatus.running, null -> statRunning
        }
        if (gap == null || !(status == HillGame.DuelStatus.running || status == null)) return head
        return "$head · ${gap(-gap)}"
    }

    /**
     * 유령 이름표 옆 칩 — 상대 판이 끝났을 때만(결승 · 커피 끝). 끝난 뒤 방송이 멎어도 유령은 마지막 자리에 서고 이 칩이 까닭을 말한다
     * ('연결 확인 중'이 아니다 — 12-07 검토 F1 · 맥 24449481 `HillDuelNoticeText.ghostChip`). 달림 · 넘어짐 · 모름은 null.
     */
    fun ghostChip(status: HillGame.DuelStatus?): String? = when (status) {
        HillGame.DuelStatus.finished -> statGoal
        HillGame.DuelStatus.outOfCoffee -> statOut
        HillGame.DuelStatus.running, HillGame.DuelStatus.respawning, null -> null
    }

    /** 끝난 판의 상대 줄 — 굳은 거리. */
    fun opponentFinal(m: Int): String = "끝 · ${meters(m)}"
    const val crashesHeading = "넘어진 횟수"
    const val winRuleGoal = "1,000 m 먼저"
    const val winRuleTimeHead = "3분이 지나면"
    const val winRuleTimeTail = "더 멀리 간 사람"
    const val winRuleTime = "3분이 지나면 더 멀리 간 사람"

    /** 폰 조작 줄(아래 페달 둘 — 혼자 판과 같은 말). */
    const val controlsLine = "아래 페달을 누르고 있기 · 오른쪽 가속 · 왼쪽 브레이크"
    const val controlsNote = "넘어지면 3초 쉬고 조금 뒤에서 다시 출발"
    // 3-2-1 동안 판 아래 알약('출발 전에 눌러 두면 …')은 뺐다(12-07 결정 G4 — 아이폰 시안에 없다 · 화면 기준은 아이폰).

    // 결과
    const val won = "이겼어요!"
    const val lost = "졌어요"
    const val drew = "비겼어요"

    /** 결과 까닭 한 줄. [stoppedByRestart] = 내 판이 다시 켠 자리에서 끝났다(G2) — 커피 까닭이면 '커피가 떨어졌어요' 대신 [restartStopped]. */
    fun reasonText(reason: HillDuelEndReason, won: Boolean?, stoppedByRestart: Boolean = false): String = when (reason) {
        HillDuelEndReason.goal -> if (won == false) "상대가 먼저 결승에 닿았어요" else if (won == null) "둘이 같이 결승에 닿았어요" else "먼저 결승에 닿았어요"
        HillDuelEndReason.time -> if (won == null) "3분이 끝났어요 · 같은 거리" else "3분이 끝났어요 · 더 멀리 간 쪽이 이겨요"
        HillDuelEndReason.fuel -> if (stoppedByRestart) restartStopped
            else if (won == null) "둘 다 커피가 떨어졌어요 · 같은 거리" else "둘 다 커피가 떨어져 더 멀리 간 쪽이 이겨요"
        HillDuelEndReason.resign -> if (won == true) "상대가 기권했어요" else "기권했어요"
        HillDuelEndReason.disconnect -> if (won == true) "상대 연결이 끊겼어요" else "연결이 오래 끊겨 판이 끝났어요"
        HillDuelEndReason.abandoned -> "상대가 떠났어요"
        HillDuelEndReason.noShow -> "제때 준비하지 않아 판이 서지 않았어요(루비는 돌려받아요)"
        HillDuelEndReason.void -> "판이 무효가 됐어요(루비는 돌려받아요)"
        HillDuelEndReason.unknown -> ""
    }
    fun rubyDelta(delta: Long): String = if (delta > 0) "+${delta}루비" else if (delta < 0) "${delta}루비" else ""

    // 신청 줄 — 받은 신청 카드(로비 · 결과 화면 다시 하기 자리)와 보낸 신청 줄이 **같은 판돈 글**을 읽는다(세 기기 같은 글 · 아이폰 글이 기준).
    // 제목은 받은 카드 [incomingFrom]('구름빵님의 신청' — H1) · 보낸 줄 [waitingFor]('초코칩님의 대답을 기다려요').

    /** 카드 제목 — '구름빵님의 신청'. */
    fun incomingFrom(name: String?): String = "${displayName(name)}님의 신청"

    /**
     * 신청 줄 판돈 — '판돈 5루비 · 이기면 +5'(수수료 0 — 이긴 쪽이 건 만큼 더 받는다), 판돈 없는 신청(0)은 '판돈 없이'('이기면 +0' 을 만들지 않는다).
     * 12-07 결정 H5(받은 신청 — 다른 대결 게임과 같은 꼴 '판돈 없이 · 42초 남음') · H7(보낸 신청 — 아이폰 `GamesHillDuelText.stakeLine` 꼴).
     */
    fun inviteStake(stake: Long): String = if (stake > 0L) "판돈 ${stake}루비 · 이기면 +$stake" else noStake

    /**
     * 신청 줄 둘째 줄 — [inviteStake] + ' · 42초 남음'(만료 시각 · 서버 지금은 서버 ms — 남은 초는 올림 · 0 아래는 0). 만료 시각을 모르면 판돈 글만.
     * 받은 신청 카드 · 보낸 신청 줄이 둘 다 이 한 줄이다: '판돈 5루비 · 이기면 +5 · 42초 남음' · '판돈 없이 · 42초 남음'(H5 — 앞 물결의 '42초 남음'만을
     * 바꿈) · 보낸 줄 '판돈 3루비 · 이기면 +3 · 51초 남음'(H7 — 옛 안드로이드 '3루비 · 51초 남음').
     */
    fun inviteDetail(stake: Long, expiresAtMs: Double?, serverNowMs: Double): String {
        val stakeLine = inviteStake(stake)
        val left = expiresAtMs ?: return stakeLine
        return "$stakeLine · ${expiresIn(ceil((left - serverNowMs) / 1000).toInt())}"
    }

    // 판 밖(12-07 결정 H6 — 화면 밖 받은 신청 글은 아이폰 글이 기준). 안드로이드의 화면 밖 받은 신청 표면은 게임 탭 카드 칩 '받은 신청 1'
    // ([incomingHeading] + 수 — 아이폰 게임 탭 카드 칩과 같은 글 · 카드 제목 [title] 이 게임 이름)과 탭 배지 숫자뿐이다. 신청 알림 · 팝업 배너는 없다
    // (서버 초안이 언덕 1:1 신청 푸시를 안 보낸다 · 앱 조립이 [HillDuelStore.onInviteArrived] 를 잇지 않는다).
    // 아래 두 줄은 Swift 코어 `inviteTitle` · `inviteSubtitle`(맥 팝오버 배너 · 말풍선 — 아이폰 받은 신청 카드 글에 게임 이름을 넣은 창 밖 글)과
    // 같은 글자다. 안드로이드엔 아직 쓰는 곳이 없다 — 화면 밖 신청 표면(알림 등)이 생기면 이 글을 쓴다. 메뉴바 점 사유(`dotReason`)는 맥에만 있다.

    /** 창 밖 받은 신청 제목 — '구름빵님의 1:1 언덕 드라이브 신청'(Swift 코어 `inviteTitle`). */
    fun inviteTitle(name: String?): String = "${displayName(name)}님의 $title 신청"

    /** 창 밖 받은 신청 둘째 줄 — '판돈 5루비 · 이기면 +5' · 판돈 없으면 '판돈 없이'(Swift 코어 `inviteSubtitle` = 신청 줄 판돈 [inviteStake]). */
    fun inviteSubtitle(stake: Long): String = inviteStake(stake)
    fun displayName(name: String?): String {
        val trimmed = (name ?: "").trim()
        return trimmed.ifEmpty { someone }
    }
    fun matchStarted(name: String): String = "${name}님과 언덕 드라이브가 시작돼요"

    // 상태값
    const val checkConnection = "연결을 확인해 주세요"
    const val updateRequired = "이 앱으로는 아직 1:1 언덕 드라이브를 할 수 없어요"
    const val versionMismatch = "길 판이 달라요 · 앱을 업데이트해 주세요"
    const val otherDevice = "다른 기기에서 이 판을 하고 있어요"

    fun status(status: HillDuelRPCStatus): String? = when (status) {
        HillDuelRPCStatus.ok, HillDuelRPCStatus.stale, HillDuelRPCStatus.unknown -> null
        HillDuelRPCStatus.notSignedIn -> "로그인이 필요해요"
        HillDuelRPCStatus.suspended -> DuelGroupText.suspended
        HillDuelRPCStatus.unsupportedClient -> updateRequired
        HillDuelRPCStatus.versionMismatch -> versionMismatch
        HillDuelRPCStatus.invalid -> "신청할 수 없는 상대예요"
        HillDuelRPCStatus.blackout -> "지금은 신청을 보낼 수 없는 시간이에요"
        HillDuelRPCStatus.targetFocused -> "상대가 집중 모드예요"
        HillDuelRPCStatus.targetOutdated -> "상대 앱이 아직 1:1 언덕 드라이브를 몰라요"
        HillDuelRPCStatus.busy -> "지금 다른 대결 중이에요"
        HillDuelRPCStatus.targetBusy -> "상대가 다른 대결 중이에요"
        HillDuelRPCStatus.alreadyPending -> "이미 보낸 신청이 있어요"
        HillDuelRPCStatus.insufficient -> "루비가 모자라요"
        HillDuelRPCStatus.notFound -> "없는 신청이에요"
        HillDuelRPCStatus.notPending -> "이미 끝난 신청이에요"
        HillDuelRPCStatus.expired -> "신청이 만료됐어요"
        HillDuelRPCStatus.notActive -> "이미 끝난 판이에요"
        HillDuelRPCStatus.otherDevice -> otherDevice
        // 〔판 14 · CONTRACT-GGL §4-1〕 내가 막힘 = 이름 모를 때의 한 줄(스토어 notice 가 내 blocked_games 의 이름으로 바꾸고 막힘을 다시 읽는다) ·
        //   상대가 막힘 = 그룹 이름 · 까닭을 넣지 않는다.
        HillDuelRPCStatus.gameBlocked -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.blockedFallback
        HillDuelRPCStatus.gameOff -> com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText.off
        HillDuelRPCStatus.targetGameBlocked -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.targetBlocked
    }
}
