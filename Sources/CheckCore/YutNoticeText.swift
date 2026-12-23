import Foundation

// 아잉 윷놀이 문구 한 곳(코어). 화면 · 말풍선 · 상태 줄은 여기 글자만 쓴다(진단 어휘 · 서버 상태값 이름을 보이지 않는다).

package nonisolated enum YutNoticeText {
    package static let title = "아잉 윷놀이"
    package static let someone = "사용자"
    package static let me = "나"
    package static func bot(_ n: Int) -> String { "컴퓨터 \(n)" }

    // 로비 · 방
    package static let practiceTitle = "컴퓨터와 연습"
    package static let practiceDetail = "혼자서 컴퓨터와 두어요. 기록에는 남지 않아요."
    package static let roomTitle = "방 만들기"
    package static let roomDetail = "둘이 모이면 방장이 시작해요. 1:1로 겨뤄요."
    package static let publicRoomsTitle = "들어갈 수 있는 방"
    package static let invitesTitle = "받은 초대"
    package static let noPublicRooms = "지금 열린 방이 없어요"
    package static let inviteTitle = "같이 할 사람 부르기"
    package static let waitingForHost = "방장이 시작하기를 기다리고 있어요"
    package static let noStake = "루비는 걸지 않아요"
    package static func roomCount(_ joined: Int, _ max: Int) -> String { "\(joined)/\(max)명" }
    package static let oneOnOne = "1:1"

    // 판
    package static let throwButton = "윷 던지기"
    package static let comeBack = "돌아왔어요"
    package static let leaveGame = "나가기"
    package static let playAgain = "한 판 더"
    package static let backToLobby = "처음으로"
    package static let myTurnThrow = "내 차례 — 윷을 던져요"
    package static let myTurnMove = "움직일 말을 골라요"
    package static func othersTurn(_ name: String) -> String { "\(name) 차례" }
    package static let awayNote = "자리를 비워서 대신 두고 있어요"
    package static let throwAgain = "한 번 더 던져요!"
    package static let captureAgain = "잡았어요! 한 번 더 던져요"
    package static let newPiece = "새 말"
    package static let wasted = "쓸 말이 없어 넘어가요"
    package static func won(_ name: String) -> String { "\(name) 이겼어요!" }
    package static let youWon = "이겼어요!"
    package static let youLost = "아쉽게 졌어요"
    package static let voided = "판이 무효로 끝났어요"
    package static func teamName(_ side: Int) -> String { side == 0 ? "파랑 편" : "주황 편" }
    package static func piecesOut(_ n: Int, of total: Int) -> String { "\(n)/\(total) 남" }
    package static func secondsLeft(_ s: Int) -> String { "\(s)초" }

    // MARK: 새 판(1.0.26 · 디자인 확정 #d_GyLV4nDDYMBE ③ ~ ⑥)

    /// 결과는 배(X 없는 평평한 면)가 위인 가락 수로 센다 — 결과 밑 작은 줄.
    package static func throwDetail(_ t: YutThrow) -> String {
        switch t {
        case .backDo: return "빽 가락만 배 · 한 칸 뒤로 가요"
        case .do_: return "배 한 개 · 한 칸 가요"
        case .gae: return "배 두 개 · 두 칸 가요"
        case .geol: return "배 세 개 · 세 칸 가요"
        case .yut: return "배 네 개 · 네 칸 가요"
        case .mo: return "모두 등 · 다섯 칸 가요"
        }
    }
    package static func stepsWord(_ t: YutThrow) -> String {
        switch t {
        case .backDo: return "한 칸 뒤로"
        case .do_: return "한 칸"
        case .gae: return "두 칸"
        case .geol: return "세 칸"
        case .yut: return "네 칸"
        case .mo: return "다섯 칸"
        }
    }
    package static let throwing = "던지는 중…"
    package static let lastThrowLabel = "던진 결과"
    package static let pickPiece = "옮길 말을 눌러요"
    package static let pickTarget = "갈 곳을 눌러요"
    /// 갈 곳 잔상을 읽어 주는 말(화면에는 안 보인다).
    package static func targetLabel(_ move: YutMove) -> String {
        "\(move.result.name)\(move.result == .yut ? "으" : "")\(move.exits ? "로 나가기" : "로 \(stepsWord(move.result)) 가기")"
            + (move.captures.isEmpty ? "" : " · 잡기") + (move.stacksWith.isEmpty ? "" : " · 업기")
    }
    package static let stacked = "내 말끼리 업혔어요 · 이제 둘이 함께 가요"
    package static let stackedBubble = "업었다!"
    package static let captureBanner = "잡았다!"
    package static let captureBannerSub = "한 번 더 던져요"
    package static let myTurnTag = "내 차례"
    package static let turnTag = "차례"
    package static let stackTag = "업힘"
    /// 결과 덮개 까닭 줄.
    package static func finishReason(won: Bool) -> String { won ? "말 넷을 먼저 다 냈어요" : "상대가 먼저 말 넷을 다 냈어요" }
    package static func seatCounts(home: Int, board: Int, out: Int) -> String { "기다림 \(home) · 판 위 \(board) · 남 \(out)" }

    // 상태값 → 한 줄(진단 어휘 없이)
    package static let checkConnection = "연결을 확인해 주세요"
    package static let updateRequired = "새 버전으로 업데이트하면 할 수 있어요"
    package static let serverMissing = "아직 준비 중이에요"

    package static func status(_ s: YutRPCStatus) -> String? {
        switch s {
        case .ok, .stale, .unknown: nil
        case .unauthorized: "다시 로그인해 주세요"
        case .suspended: DuelGroupText.suspended
        case .unsupportedClient, .outdated: updateRequired
        case .invalid: "지금은 부를 수 없는 사람이에요"
        case .notFound, .roomClosed: "방이 닫혔어요"
        case .notHost: "방장만 할 수 있어요"
        case .roomFull: "방이 꽉 찼어요"
        case .alreadyInRoom: "이미 다른 방에 있어요"
        case .alreadyInvited: "이미 불렀어요"
        case .tooManyInvites: "더 부를 수 없어요"
        case .busy: "다른 대결을 하고 있어요"
        case .targetBusy: "그 사람은 다른 대결 중이에요"
        // 〔GGL v2〕 같은 그룹 사람끼리라 못 함(그룹 이름 붙은 글은 스토어가 GameBlockHook 으로 바꾼다) · 옛 이름 target_game_blocked 도 같은 글.
        case .gameBlocked: GameBlockText.blockedFallback
        case .targetGameBlocked: GameBlockText.targetBlocked
        // 〔게임 스위치〕 서버가 이 게임을 껐다(만들기 · 초대 · 신청 · 수락 · 들어가기 · 시작) — 한 줄 안내 + 스위치 다시 읽기(스토어 고리).
        case .gameOff: GameSwitchText.off
        case .targetOutdated: "그 사람 앱이 아직 윷놀이를 몰라요"
        case .targetFocused: "그 사람은 집중 중이에요"
        case .blackout: "지금은 조용한 시간이에요"
        case .notInvited: "초대받은 방만 들어갈 수 있어요"
        case .notEnoughPlayers: "둘이 모여야 시작해요"
        case .seatsDropped: "자리를 비운 사람이 빠졌어요 — 다시 시작해 주세요"
        case .notActive: "판이 끝났어요"
        case .notYourTurn: "아직 내 차례가 아니에요"
        case .illegal: "그 말은 움직일 수 없어요"
        case .tooFast: nil
        }
    }

    /// 상태 줄 한 줄(판 화면 위).
    package static func turnLine(table: YutTable) -> String {
        let g = table.game
        if let w = g.winnerSide {
            if let mine = table.mySide { return mine == w ? youWon : youLost }
            return won(table.sideName(w))
        }
        if table.isVoid { return voided }
        if table.isMyTurn {
            return g.phase == .throwing ? myTurnThrow : myTurnMove
        }
        return othersTurn(table.seatName(g.turnSeat))
    }
}
