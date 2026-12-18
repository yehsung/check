import Foundation

// 〔윷놀이 · 줄다리기 새 로비 12-11 — 대표 결재 #d_SsvLtxgNl7Wz "이 시안대로 세 기기에 만들기"〕
// 두 게임 로비를 다른 1:1 게임과 같은 틀(새 디자인 4단계 §2-2 · #d_dhMv5NZ5KKSR)로: 머리(규칙 책) → 게임 그림 띠 → 받은 신청 · 초대
// → (기다리는 방) → 연습 → 상대 고르기 → 그 게임 순위. 시안 `.claude/yut-tug-apply-1211/lobby-1211/out/lobby.html`(자료 f_UPfNk0goKps9).
// 아이폰 · 맥이 이 한 표를 쓴다(CheckCore). 안드로이드는 같은 글을 `YutTugLobbyText.kt` 에 둔다 — 글이 바뀌면 둘 다.
package enum YutTugLobbyText {
    // MARK: 공통

    package static let practiceHeading = "연습"
    package static let join = "참가"
    package static let decline = "거절"
    package static let working = "근무 중"
    package static let notWorking = "근무 안 함"
    package static let inMatch = "대결 중"
    /// 상대 앱이 이 게임을 아직 모른다(옛 판).
    package static let cannotPlayYet = "이 게임을 아직 못 해요"
    package static func peopleCount(_ n: Int) -> String { "\(n)명" }
    package static let rankLoading = "순위를 불러오고 있어요"
    package static let rankEmpty = "아직 순위가 없어요"
    /// 받은 지 · 기다린 지 — 1분 안은 '방금'.
    package static func ago(ms: Double) -> String {
        let minutes = Int(max(0, ms) / 60_000)
        if minutes < 1 { return "방금" }
        if minutes < 60 { return "\(minutes)분 전" }
        return "\(minutes / 60)시간 전"
    }

    // MARK: 줄다리기

    package static let tugPeopleHeading = "상대 고르기"
    package static let tugRankingHeading = "줄다리기 순위"
    package static let tugRankingRule = "승점 = 승 − 패"
    package static let tugPracticeTitle = "컴퓨터와 연습"
    package static let tugPracticeLine = "세 판 중 두 판 · 루비·기록 없이"
    package static let tugPracticeStart = "연습 시작"
    package static let tugRulesTitle = "줄다리기 규칙"
    package static let tugWaitingAnswer = "답을 기다려요"
    package static func tugWinLine(stake: Int) -> String { "이기면 +\(stake)" }
    /// 연습 난이도 칸 아래 설명 — 컴퓨터가 박자를 얼마나 놓치나(TugBotLevel.hitChance 0.72 · 0.86 · 0.95).
    package static func tugLevelHint(_ level: TugBotLevel) -> String {
        switch level {
        case .easy: "자주 놓쳐요"
        case .normal: "가끔 놓쳐요"
        case .hard: "거의 안 놓쳐요"
        }
    }

    /// 상대 고르기 줄 둘째 줄. 서열은 옛 로비와 같다(그룹이 막음 > 옛 앱 > 대결 중 > 집중 > 근무).
    package static func tugUserStatus(_ user: TugUserRow) -> String {
        if user.gameBlocked == true { return GameBlockText.lobbyUserBlocked }
        if !(user.capable ?? false) { return cannotPlayYet }
        if user.inMatch == true { return inMatch }
        if user.focusMode == true { return TugNoticeText.focused }
        if user.isWorking == true { return working }
        return notWorking
    }

    /// 규칙 시트(머리 책). 당기는 손짓만 기기마다 다르다 — 폰 [당기기] 단추 · 맥 스페이스.
    package static func tugRules(pull: String) -> [String] {
        [
            "세 판 중 두 판을 먼저 이기면 이겨요. 비긴 판도 한 판으로 쳐요.",
            "한 판은 20초예요. 가운데 리본을 내 선까지 끌어오면 그 판을 바로 이겨요.",
            "화면의 '영차' 원에 맞춰 \(pull) 누르세요. 박자에 맞으면 세게, 빗나가면 약하게 당겨요.",
            "막 누르면 손이 미끄러져요.",
            "세 판이 끝나도 이긴 판 수가 같으면 비겨요.",
            "이기면 건 만큼 더 받고, 비기면 돌려받아요.",
        ]
    }
    package static let tugPullPhone = "[당기기]를"
    package static let tugPullMac = "스페이스를"

    // MARK: 윷놀이

    package static let yutHeroNote = "루비 없이 하는 게임"
    package static let yutInvitesHeading = "받은 초대"
    package static let yutRoomsHeading = "기다리는 방"
    package static let yutMakeRoom = "+ 방 만들기"
    package static let yutNoRooms = "지금 열린 방이 없어요"
    package static let yutPracticeTitle = "컴퓨터와 1:1"
    package static let yutPracticeLine = "루비·전적 없이 연습"
    package static let yutRankingHeading = "윷놀이 순위"
    package static let yutRankingRule = "이긴 판"
    package static let yutRulesTitle = "윷놀이 규칙"
    package static func yutRecord(_ record: YutRecord) -> String { "\(record.wins)승 \(max(0, record.games - record.wins))패" }
    package static func yutRankValue(wins: Int) -> String { "\(wins)승" }
    package static func yutRankDetail(games: Int) -> String { "\(games)판" }
    package static func roomOf(_ name: String) -> String { "\(name)의 방" }
    /// 기다리는 방 줄 둘째 줄 — '1:1 · 2분째 기다림' / '1:1 · 방금'.
    package static func yutRoomLine(waitedMs: Double) -> String {
        let minutes = Int(max(0, waitedMs) / 60_000)
        return "\(YutNoticeText.oneOnOne) · " + (minutes < 1 ? "방금" : (minutes < 60 ? "\(minutes)분째 기다림" : "\(minutes / 60)시간째 기다림"))
    }
    /// 받은 초대 줄 둘째 줄 — '1:1 · 나를 불렀어요 · 방금'.
    package static func yutInviteLine(agoMs: Double) -> String { "\(YutNoticeText.oneOnOne) · 나를 불렀어요 · \(ago(ms: agoMs))" }

    /// 부를 사람 · 상대 줄 둘째 줄.
    package static func yutUserStatus(_ user: YutPerson) -> String {
        if user.gameBlocked == true { return GameBlockText.lobbyUserBlocked }
        if user.capable == false { return cannotPlayYet }
        if user.inMatch == true { return inMatch }
        if user.focusMode == true { return TugNoticeText.focused }
        if user.isWorking == true { return working }
        return notWorking
    }

    package static func yutRules() -> [String] {
        [
            "1:1로 말 넷을 먼저 다 내보내면 이겨요.",
            "윷을 던져 나온 만큼 말을 옮겨요. 도 1 · 개 2 · 걸 3 · 윷 4 · 모 5칸, 빽도는 1칸 뒤로.",
            "윷이나 모가 나오거나 상대 말을 잡으면 한 번 더 던져요.",
            "내 말끼리 같은 칸에 서면 업혀서 함께 가요. 모서리 칸에 서면 지름길로 가요.",
            "말을 처음 누르면 갈 길이 보이고, 한 번 더 누르면 옮겨요.",
            "루비는 걸지 않아요. 컴퓨터와 하는 연습은 전적에 남지 않아요.",
        ]
    }

    // MARK: 윷놀이 방

    package static let roomMembersHeading = "방 사람"
    package static let roomInviteHeading = "부를 사람"
    package static func roomCount(_ joined: Int, _ max: Int) -> String { "\(joined)/\(max)" }
    /// 머리 부제 — 내 방이면 '내 방 · 1/2', 남의 방이면 '달토끼의 방 · 1/2'.
    package static func roomSubtitle(isMine: Bool, hostName: String, joined: Int, max: Int) -> String {
        "\(isMine ? "내 방" : roomOf(hostName)) · \(roomCount(joined, max))"
    }
    package static let host = "방장"
    package static let joined = "들어옴"
    package static let invitedState = "부르는 중"
    package static func memberLine(isHost: Bool, state: String) -> String {
        let s = state == "invited" ? invitedState : joined
        return isHost ? "\(host) · \(s)" : s
    }
    package static let emptySeat = "빈 자리"
    package static let emptySeatLine = "부르거나 누가 들어오길 기다려요"
    package static func hostHint(isPublic: Bool, full: Bool) -> String {
        if full { return "둘이 모였어요 · [시작]을 누르면 바로 시작해요" }
        return "둘이 모이면 [시작]이 켜져요 · " + (isPublic ? "누구나 들어올 수 있는 방이에요" : "부른 사람만 들어올 수 있는 방이에요")
    }
    package static let closeRoom = "방 닫기"
    package static let leaveRoom = "나가기"
    package static let start = "시작"
    package static let invite = "부르기"
    package static let invitedButton = "부름"

    // MARK: 방 만들기 시트

    package static let makeRoomTitle = "방 만들기"
    package static let makeRoomPublic = "누구나 들어오는 방"
    package static let makeRoomPublicLine = "기다리는 방 목록에 보여요"
    package static let makeRoomPrivate = "부른 사람만"
    package static let makeRoomPrivateLine = "목록에 안 보이고, 내가 부른 사람만 들어와요"
    package static let makeRoomConfirm = "방 만들기"
}
