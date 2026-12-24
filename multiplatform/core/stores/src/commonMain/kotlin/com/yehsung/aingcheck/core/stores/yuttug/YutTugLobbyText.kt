// 원본: 아이폰 · 맥 CheckCore YutTugLobbyText.swift @ games/yut-tug-ui-ios f83e4e9a8 — Android
//
// 〔윷놀이 · 줄다리기 새 로비 12-11 — 대표 결재 #d_SsvLtxgNl7Wz "이 시안대로 세 기기에 만들기"〕
// 두 게임 로비를 다른 1:1 게임과 같은 틀(새 디자인 4단계 §2-2 · #d_dhMv5NZ5KKSR)로: 머리(규칙 책) → 게임 그림 띠 → 받은 신청 · 초대
// → (기다리는 방) → 연습 → 상대 고르기 → 그 게임 순위. 시안 `.claude/yut-tug-apply-1211/lobby-1211/out/lobby.html`(자료 f_UPfNk0goKps9).
// 글은 아이폰 · 맥과 한 글자도 다르지 않다 — 바뀌면 셋 다(YutTugLobbyTextTest 가 몇 줄을 값으로 잰다).
package com.yehsung.aingcheck.core.stores.yuttug

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.rules.tug.TugBotLevel
import com.yehsung.aingcheck.core.stores.tug.TugNoticeText
import com.yehsung.aingcheck.core.stores.yut.YutNoticeText
import com.yehsung.aingcheck.core.wire.games.TugUserRow
import com.yehsung.aingcheck.core.wire.games.YutPerson
import com.yehsung.aingcheck.core.wire.games.YutRecord

object YutTugLobbyText {
    // 공통

    const val practiceHeading = "연습"
    const val join = "참가"
    const val decline = "거절"
    const val working = "근무 중"
    const val notWorking = "근무 안 함"
    const val inMatch = "대결 중"
    /** 상대 앱이 이 게임을 아직 모른다(옛 판). */
    const val cannotPlayYet = "앱 업데이트 필요"
    const val rankLoading = "순위를 불러오고 있어요"
    const val rankEmpty = "아직 순위가 없어요"
    fun peopleCount(n: Int): String = "${n}명"

    /** 받은 지 · 기다린 지 — 1분 안은 '방금'. */
    fun ago(ms: Double): String {
        val minutes = (maxOf(0.0, ms) / 60_000).toLong()
        return when {
            minutes < 1 -> "방금"
            minutes < 60 -> "${minutes}분 전"
            else -> "${minutes / 60}시간 전"
        }
    }

    // 줄다리기

    const val tugPeopleHeading = "상대 고르기"
    const val tugRankingHeading = "줄다리기 순위"
    const val tugRankingRule = "승점 = 승 − 패"
    const val tugPracticeTitle = "AI와 연습"
    const val tugPracticeLine = "세 판 중 두 판 · 루비·기록 없이"
    const val tugPracticeStart = "연습 시작"
    const val tugRulesTitle = "줄다리기 규칙"
    const val tugWaitingAnswer = "답을 기다려요"
    fun tugWinLine(stake: Int): String = "이기면 +$stake"

    /** 연습 난이도 칸 아래 설명 — 컴퓨터가 박자를 얼마나 놓치나(TugBotLevel.hitChance 0.72 · 0.86 · 0.95). */
    fun tugLevelHint(level: TugBotLevel): String = when (level) {
        TugBotLevel.easy -> "자주 놓쳐요"
        TugBotLevel.normal -> "가끔 놓쳐요"
        TugBotLevel.hard -> "거의 안 놓쳐요"
    }

    /** 상대 고르기 줄 둘째 줄. 서열은 옛 로비와 같다(그룹이 막음 > 옛 앱 > 대결 중 > 집중 > 근무). */
    fun tugUserStatus(user: TugUserRow): String = when {
        user.gameBlocked == true -> GameBlockText.lobbyUserBlocked
        !(user.capable ?: false) -> cannotPlayYet
        user.inMatch == true -> inMatch
        user.focusMode == true -> TugNoticeText.focused
        user.isWorking == true -> working
        else -> notWorking
    }

    /** 규칙 시트(머리 책). 당기는 손짓만 기기마다 다르다 — 폰 [당기기] 단추 · 맥 스페이스. */
    fun tugRules(pull: String): List<String> = listOf(
        "세 판 중 두 판을 먼저 이기면 이겨요. 비긴 판도 한 판으로 쳐요.",
        "한 판은 20초예요. 가운데 리본을 내 선까지 끌어오면 그 판을 바로 이겨요.",
        "화면의 '영차' 원에 맞춰 $pull 누르세요. 박자에 맞으면 세게, 빗나가면 약하게 당겨요.",
        "막 누르면 손이 미끄러져요.",
        "세 판이 끝나도 이긴 판 수가 같으면 비겨요.",
        "이기면 건 만큼 더 받고, 비기면 돌려받아요.",
    )
    const val tugPullPhone = "[당기기]를"
    const val tugPullMac = "스페이스를"

    // 윷놀이

    const val yutHeroNote = "루비 없이 하는 게임"
    /** 내가 나온 판으로 돌아가는 단추(대표 #d_8zuyCLkkUfsh · 세 기기 같은 글). */
    const val yutReturn = "이어하기"
    const val yutInvitesHeading = "받은 초대"
    const val yutRoomsHeading = "기다리는 방"
    const val yutMakeRoom = "+ 방 만들기"
    const val yutNoRooms = "지금 열린 방이 없어요"
    const val yutPracticeTitle = "AI와 연습"
    const val yutPracticeLine = "루비·전적 없이 연습"
    const val yutRankingHeading = "윷놀이 순위"
    const val yutRankingRule = "이긴 판"
    const val yutRulesTitle = "윷놀이 규칙"
    fun yutRecord(record: YutRecord): String = "${record.wins}승 ${maxOf(0L, record.games - record.wins)}패"
    fun yutRankValue(wins: Long): String = "${wins}승"
    fun yutRankDetail(games: Long): String = "${games}판"
    fun roomOf(name: String): String = "${name}의 방"

    /** 기다리는 방 줄 둘째 줄 — '1:1 · 2분째 기다림' / '1:1 · 방금'. */
    fun yutRoomLine(waitedMs: Double): String {
        val minutes = (maxOf(0.0, waitedMs) / 60_000).toLong()
        val tail = when {
            minutes < 1 -> "방금"
            minutes < 60 -> "${minutes}분째 기다림"
            else -> "${minutes / 60}시간째 기다림"
        }
        return "${YutNoticeText.oneOnOne} · $tail"
    }

    /** 받은 초대 줄 둘째 줄 — '1:1 · 나를 불렀어요 · 방금'. */
    fun yutInviteLine(agoMs: Double): String = "${YutNoticeText.oneOnOne} · 나를 불렀어요 · ${ago(agoMs)}"

    /** 부를 사람 줄 둘째 줄. */
    fun yutUserStatus(user: YutPerson): String = when {
        user.gameBlocked == true -> GameBlockText.lobbyUserBlocked
        user.capable == false -> cannotPlayYet
        user.inMatch == true -> inMatch
        user.focusMode == true -> TugNoticeText.focused
        user.isWorking == true -> working
        else -> notWorking
    }

    fun yutRules(): List<String> = listOf(
        "1:1로 말 넷을 먼저 다 내보내면 이겨요.",
        "윷을 던져 나온 만큼 말을 옮겨요. 도 1 · 개 2 · 걸 3 · 윷 4 · 모 5칸, 빽도는 1칸 뒤로.",
        "윷이나 모가 나오거나 상대 말을 잡으면 한 번 더 던져요.",
        "내 말끼리 같은 칸에 서면 업혀서 함께 가요. 모서리 칸에 서면 지름길로 가요.",
        "말을 누르면 갈 곳이 모두 보이고, 갈 곳을 누르면 옮겨요.",
        "루비는 걸지 않아요. AI와 연습한 판은 전적에 남지 않아요.",
    )

    // 윷놀이 방

    const val roomMembersHeading = "방 사람"
    const val roomInviteHeading = "부를 사람"
    fun roomCount(joined: Int, max: Int): String = "$joined/$max"

    /** 머리 부제 — 내 방이면 '내 방 · 1/2', 남의 방이면 '달토끼의 방 · 1/2'. */
    fun roomSubtitle(isMine: Boolean, hostName: String, joined: Int, max: Int): String =
        "${if (isMine) "내 방" else roomOf(hostName)} · ${roomCount(joined, max)}"
    const val host = "방장"
    const val joined = "들어옴"
    const val invitedState = "부르는 중"
    fun memberLine(isHost: Boolean, state: String): String {
        val s = if (state == "invited") invitedState else joined
        return if (isHost) "$host · $s" else s
    }
    const val emptySeat = "빈 자리"
    const val emptySeatLine = "부르거나 누가 들어오길 기다려요"
    fun hostHint(isPublic: Boolean, full: Boolean): String =
        if (full) "둘이 모였어요 · [시작]을 누르면 바로 시작해요"
        else "둘이 모이면 [시작]이 켜져요 · " + (if (isPublic) "누구나 들어올 수 있는 방이에요" else "부른 사람만 들어올 수 있는 방이에요")
    const val closeRoom = "방 닫기"
    const val leaveRoom = "나가기"
    const val start = "시작"
    const val invite = "부르기"
    const val invitedButton = "부름"

    // 방 만들기 시트

    const val makeRoomTitle = "방 만들기"
    const val makeRoomPublic = "누구나 들어오는 방"
    const val makeRoomPublicLine = "기다리는 방 목록에 보여요"
    const val makeRoomPrivate = "부른 사람만"
    const val makeRoomPrivateLine = "목록에 안 보이고, 내가 부른 사람만 들어와요"
    const val makeRoomConfirm = "방 만들기"
}
