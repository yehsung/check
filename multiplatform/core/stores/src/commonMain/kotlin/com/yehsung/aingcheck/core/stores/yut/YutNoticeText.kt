// 원본: Sources/CheckCore/YutNoticeText.swift @ 9c3e0f9f(feat/aing-yut — 아잉 윷놀이 1:1) — Android
//
// 아잉 윷놀이 문구 한 곳(코어). 화면 · 상태 줄은 여기 글자만 쓴다(진단 어휘 · 서버 상태값 이름을 보이지 않는다).
// 낱말: '초대' 는 윷놀이 방 초대(마작 꼴 — 방에 부르기)라 그대로 쓴다. 루비는 걸지 않는다.
package com.yehsung.aingcheck.core.stores.yut

import com.yehsung.aingcheck.core.rules.yut.YutPhase
import com.yehsung.aingcheck.core.stores.games.DuelGroupText
import com.yehsung.aingcheck.core.wire.games.YutPerson
import com.yehsung.aingcheck.core.wire.games.YutRPCStatus

object YutNoticeText {
    const val title = "아잉 윷놀이"
    const val someone = "사용자"
    const val me = "나"
    fun bot(n: Int): String = "컴퓨터 $n"

    /** 사람 이름(빈 별명이면 '사용자'). */
    fun name(person: YutPerson?): String = person?.displayName?.takeIf { it.isNotEmpty() } ?: someone

    // 로비 · 방
    const val practiceTitle = "컴퓨터와 연습"
    const val practiceDetail = "혼자서 컴퓨터와 두어요. 기록에는 남지 않아요."
    const val roomTitle = "방 만들기"
    const val roomDetail = "둘이 모이면 방장이 시작해요. 1:1로 겨뤄요."
    const val publicRoomsTitle = "들어갈 수 있는 방"
    const val invitesTitle = "받은 초대"
    const val noPublicRooms = "지금 열린 방이 없어요"
    const val inviteTitle = "같이 할 사람 부르기"
    const val waitingForHost = "방장이 시작하기를 기다리고 있어요"
    const val noStake = "루비는 걸지 않아요"
    fun roomCount(joined: Int, max: Int): String = "$joined/${max}명"
    const val oneOnOne = "1:1"

    // 폰 화면 단추 · 줄(맥 창의 단추 글자와 같다)
    const val startPractice = "연습 시작"
    const val makePrivateRoom = "방 만들기"
    const val makePublicRoom = "공개 방 만들기"
    const val join = "참가"
    const val decline = "거절"
    const val invite = "부르기"
    const val invited = "불렀어요"
    const val start = "시작"
    const val leaveRoom = "방 나가기"
    const val closeRoom = "방 닫기"
    const val rankingTitle = "순위"
    const val rankLoading = "순위를 불러오고 있어요"
    const val recordTitle = "내 전적"
    fun record(wins: Long, games: Long): String = "${games}판 ${wins}승"
    fun hostRoom(name: String): String = "${name}님의 방"
    const val cardSubtitle = "윷을 던져 말 넷을 먼저 내보내요"
    const val cardOpenHint = "아잉 윷놀이 로비를 열어요"

    // 판
    const val throwButton = "윷 던지기"
    const val comeBack = "돌아왔어요"
    const val leaveGame = "나가기"
    const val playAgain = "한 판 더"
    const val backToLobby = "처음으로"
    const val myTurnThrow = "내 차례 — 윷을 던져요"
    const val myTurnMove = "움직일 말을 골라요"
    fun othersTurn(name: String): String = "$name 차례"
    const val awayNote = "자리를 비워서 대신 두고 있어요"
    const val throwAgain = "한 번 더 던져요!"
    const val captureAgain = "잡았어요! 한 번 더 던져요"
    const val newPiece = "새 말"
    const val wasted = "쓸 말이 없어 넘어가요"
    fun won(name: String): String = "$name 이겼어요!"
    const val youWon = "이겼어요!"
    const val youLost = "아쉽게 졌어요"
    const val voided = "판이 무효로 끝났어요"
    fun teamName(side: Int): String = if (side == 0) "파랑 편" else "주황 편"
    fun piecesOut(n: Int, total: Int): String = "$n/$total 남"
    fun secondsLeft(s: Int): String = "${s}초"
    const val leaveConfirm = "나갈까요?"
    const val leaveWarning = "판 중에 나가면 자리를 비운 것으로 보고 컴퓨터가 대신 둬요"

    // 상태값 → 한 줄(진단 어휘 없이)
    const val checkConnection = "연결을 확인해 주세요"
    const val updateRequired = "새 버전으로 업데이트하면 할 수 있어요"
    const val serverMissing = "아직 준비 중이에요"

    fun status(s: YutRPCStatus): String? = when (s) {
        YutRPCStatus.ok, YutRPCStatus.stale, YutRPCStatus.unknown, YutRPCStatus.tooFast -> null
        YutRPCStatus.unauthorized -> "다시 로그인해 주세요"
        YutRPCStatus.suspended -> DuelGroupText.suspended
        YutRPCStatus.unsupportedClient, YutRPCStatus.outdated -> updateRequired
        YutRPCStatus.invalid -> "지금은 부를 수 없는 사람이에요"
        YutRPCStatus.notFound, YutRPCStatus.roomClosed -> "방이 닫혔어요"
        YutRPCStatus.notHost -> "방장만 할 수 있어요"
        YutRPCStatus.roomFull -> "방이 꽉 찼어요"
        YutRPCStatus.alreadyInRoom -> "이미 다른 방에 있어요"
        YutRPCStatus.alreadyInvited -> "이미 불렀어요"
        YutRPCStatus.tooManyInvites -> "더 부를 수 없어요"
        YutRPCStatus.busy -> "다른 대결을 하고 있어요"
        YutRPCStatus.targetBusy -> "그 사람은 다른 대결 중이에요"
        YutRPCStatus.targetOutdated -> "그 사람 앱이 아직 윷놀이를 몰라요"
        YutRPCStatus.targetFocused -> "그 사람은 집중 중이에요"
        YutRPCStatus.blackout -> "지금은 조용한 시간이에요"
        YutRPCStatus.notInvited -> "초대받은 방만 들어갈 수 있어요"
        YutRPCStatus.notEnoughPlayers -> "둘이 모여야 시작해요"
        YutRPCStatus.seatsDropped -> "자리를 비운 사람이 빠졌어요 — 다시 시작해 주세요"
        YutRPCStatus.notActive -> "판이 끝났어요"
        YutRPCStatus.notYourTurn -> "아직 내 차례가 아니에요"
        YutRPCStatus.illegal -> "그 말은 움직일 수 없어요"
        // 〔판 14 · CONTRACT-GGL §4-1〕 내가 막힘 = 이름 모를 때의 한 줄(스토어 notice 가 내 blocked_games 의 이름으로 바꾸고 막힘을 다시 읽는다) ·
        //   상대가 막힘 = 그룹 이름 · 까닭을 넣지 않는다.
        YutRPCStatus.gameBlocked -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.blockedFallback
        YutRPCStatus.targetGameBlocked -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.targetBlocked
    }

    /** 상태 줄 한 줄(판 화면 위). */
    fun turnLine(table: YutTable): String {
        val g = table.game
        val w = g.winnerSide
        if (w != null) {
            val mine = table.mySide
            if (mine != null) return if (mine == w) youWon else youLost
            return won(table.sideName(w))
        }
        if (table.isVoid) return voided
        if (table.isMyTurn) return if (g.phase == YutPhase.throwing) myTurnThrow else myTurnMove
        return othersTurn(table.seatName(g.turnSeat))
    }

    /** 사람 줄 부제 — 서열은 맥 로비 꼬리표와 같다(업데이트 > 대결 중 > 집중 > 근무 · 가능). */
    fun userStatus(user: YutPerson): String = when {
        user.gameBlocked == true -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.lobbyUserBlocked
        user.capable == false -> "업데이트가 필요해요"
        user.inMatch == true -> "대결 중"
        user.focusMode == true -> "집중 중"
        user.isWorking == true -> "근무 중"
        else -> "부를 수 있어요"
    }
}
