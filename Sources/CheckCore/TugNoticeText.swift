import Foundation

// 아잉 줄다리기 사용자 문구 — **한 곳**(창 · 배너 · 말풍선 · 메뉴바 점이 모두 여기서 읽는다).
// 이름은 '아잉 줄다리기'(대표 결정 — '생존'을 붙이지 않는다 · 드라마 다리 무대 연출 없음).

package nonisolated enum TugNoticeText {
    package static let title = "아잉 줄다리기"
    package static let tagline = "'영차' 박자에 맞춰 줄을 당겨요"
    package static let sidebarHelp = "박자에 맞춰 줄을 당기는 아잉 줄다리기 창을 열어요"
    package static let someone = "사용자"
    package static let oneOnOne = "1:1"

    // 로비
    package static let peopleHeading = "신청할 사람"
    package static let noPeople = "지금 신청할 수 있는 사람이 없어요"
    package static let incomingHeading = "받은 신청"
    package static let outgoingHeading = "보낸 신청"
    package static let rankingHeading = "순위"
    package static let rankingEmpty = "아직 순위가 없어요"
    package static let rankingRule = "승점 = 이긴 판 − 진 판"
    package static let practiceHeading = "컴퓨터와 연습"
    package static let practiceNote = "전적 · 루비 없이 박자를 익혀요"
    package static let howTo = "화면의 '영차' 원에 맞춰 스페이스를 누르세요. 박자에 맞으면 세게, 빗나가면 약하게 당겨요. 막 누르면 손이 미끄러져요."
    package static let stakeHeading = "판돈"
    package static let noStake = "판돈 없이"
    package static func stake(_ ruby: Int) -> String { ruby == 0 ? noStake : "\(ruby)루비" }
    package static let challenge = "신청"
    package static let accept = "수락"
    package static let decline = "거절"
    package static let cancel = "취소"
    package static let working = "근무 중"
    package static let inMatch = "대결 중"
    package static let focused = "집중 모드"
    package static let outdated = "앱 업데이트 필요"
    package static func waitingFor(_ name: String) -> String { "\(name)님의 대답을 기다려요" }
    package static func expiresIn(_ seconds: Int) -> String { "\(max(0, seconds))초 남음" }
    package static func record(wins: Int, losses: Int, draws: Int) -> String { "\(wins)승 \(losses)패 \(draws)무" }

    // 판
    package static let pull = "당기기"
    package static let pullHint = "스페이스"
    package static let resign = "기권"
    package static let backToLobby = "로비로"
    package static let againPractice = "다시 연습"
    package static let waitingReady = "상대를 기다려요"
    package static let go = "당겨요!"
    package static let judging = "판정 중…"
    package static let myLine = "내 선"
    package static let opponentLine = "상대 선"
    package static let me = "나"
    package static let connectionTrouble = "연결 확인 중"
    package static func pullCount(_ power: Int) -> String { "영차 \(power)" }
    package static func practiceOpponent(_ level: TugBotLevel) -> String { "컴퓨터(\(levelName(level)))" }
    package static func levelName(_ level: TugBotLevel) -> String {
        switch level { case .easy: "쉬움"; case .normal: "보통"; case .hard: "어려움" }
    }
    package static func gradeText(_ grade: TugRules.Grade) -> String {
        switch grade { case .great: "영차!"; case .good: "좋아요"; case .ok: "아슬아슬"; case .miss: "빗나감"; case .slip: "미끄러짐" }
    }

    // 결과
    package static let won = "이겼어요!"
    package static let lost = "졌어요"
    package static let drew = "비겼어요"
    package static func reasonText(_ reason: TugEndReason, won: Bool?) -> String {
        switch reason {
        case .pull: return won == false ? "끝까지 끌려갔어요" : "줄을 끝까지 끌어왔어요"
        case .time: return won == nil ? "시간이 끝났어요 · 정가운데" : "시간이 끝났어요 · 리본이 더 가까운 쪽이 이겨요"
        case .resign: return won == true ? "상대가 기권했어요" : "기권했어요"
        case .abandoned: return "상대가 떠났어요"
        case .noShow: return "둘 다 준비하지 않아 무효가 됐어요(루비는 돌려받아요)"
        case .void: return "판이 무효가 됐어요(루비는 돌려받아요)"
        case .rounds:
            if won == nil { return "이긴 판 수가 같아 비겼어요(루비는 돌려받아요)" }
            return won == true ? "세 판 가운데 더 많이 이겼어요" : "상대가 세 판 가운데 더 많이 이겼어요"
        case .unknown: return ""
        }
    }
    /// 박자 하나의 힘 글(아잉이 머리 위 — 디자인 확정 #d_GyLV4nDDYMBE ⑦ "+3 딱!" "+2" "+1 늦음" "놓침").
    package static func powerLabel(hit: Int?, extra: Int) -> String {
        let power = TugRules.power(hit: hit, extra: extra)
        switch TugRules.grade(hit: hit, extra: extra) {
        case .miss: return "놓침"
        case .slip: return power > 0 ? "+\(power) 미끄러짐" : "미끄러짐"
        case .great: return "+\(power) 딱!"
        case .good: return "+\(power)"
        case .ok: return "+\(power) " + ((hit ?? 0) > 0 ? "늦음" : "빠름")
        }
    }
    /// 위 막대 아래 한 줄 · 박자 점 줄 글 · '세 판 중 n판'.
    package static let ribbonHint = "리본을 내 선까지 끌어오면 이 판 이겨요"
    package static func beatsHit(_ hit: Int, of total: Int) -> String { "박자 맞춤 \(hit)/\(total)" }
    package static func roundOf(_ n: Int, rounds: Int) -> String { rounds > 1 ? "세 판 중 \(n)판" : "" }
    package static let center = "가운데"

    /// 세 판 두 판 — '2판째' · 점수 '1 : 0'(내 쪽 먼저) · 판 사이 한 줄.
    package static func roundLabel(_ n: Int) -> String { "\(n)판째" }
    package static func roundScore(my: Int, opponent: Int) -> String { "\(my) : \(opponent)" }
    package static func roundBreakLine(_ outcome: TugOutcome?) -> String {
        switch outcome {
        case .win: return "이번 판은 이겼어요"
        case .loss: return "이번 판은 졌어요"
        case .draw: return "이번 판은 비겼어요"
        case nil: return ""
        }
    }
    package static func rubyDelta(_ delta: Int) -> String { delta > 0 ? "+\(delta)루비" : (delta < 0 ? "\(delta)루비" : "") }

    // 창 밖(메뉴바 점 · 배너 · 말풍선)
    package static var dotReason: String { "\(title) 신청" }
    package static func bannerTitle(name: String?) -> String { "\(displayName(name))님이 \(title)를 신청했어요" }
    package static func bannerSubtitle(stake: Int) -> String { "\(oneOnOne) · \(stake == 0 ? noStake : "판돈 \(stake)루비")" }
    package static func displayName(_ name: String?) -> String {
        let trimmed = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? someone : trimmed
    }
    package static func matchStarted(_ name: String) -> String { "\(name)님과 줄다리기가 시작돼요" }

    // 상태값
    package static let serverMissing = "아직 서버가 줄다리기를 준비하지 않았어요"
    package static let checkConnection = "연결을 확인해 주세요"
    package static let updateRequired = "이 앱으로는 아직 줄다리기를 할 수 없어요"
    package static let otherDevice = "다른 기기에서 이 판을 하고 있어요"

    package static func status(_ status: TugRPCStatus) -> String? {
        switch status {
        case .ok, .stale, .unknown: return nil
        case .notSignedIn: return "로그인이 필요해요"
        case .suspended: return DuelGroupText.suspended
        case .unsupportedClient: return updateRequired
        case .invalid: return "신청할 수 없는 상대예요"
        case .blackout: return "지금은 신청을 보낼 수 없는 시간이에요"
        case .targetFocused: return "상대가 집중 모드예요"
        case .targetOutdated: return "상대 앱이 아직 줄다리기를 몰라요"
        case .busy: return "지금 다른 대결 중이에요"
        case .targetBusy: return "상대가 다른 대결 중이에요"
        // 〔GGL v2〕 같은 그룹 사람끼리라 못 함(그룹 이름 붙은 글은 스토어가 GameBlockHook 으로 바꾼다) · 옛 이름 target_game_blocked 도 같은 글.
        case .gameBlocked: return GameBlockText.blockedFallback
        case .targetGameBlocked: return GameBlockText.targetBlocked
        // 〔게임 스위치〕 서버가 이 게임을 껐다(만들기 · 초대 · 신청 · 수락 · 들어가기 · 시작) — 한 줄 안내 + 스위치 다시 읽기(스토어 고리).
        case .gameOff: return GameSwitchText.off
        case .alreadyPending: return "이미 보낸 신청이 있어요"
        case .insufficient: return "루비가 모자라요"
        case .notFound: return "없는 신청이에요"
        case .notPending: return "이미 끝난 신청이에요"
        case .expired: return "신청이 만료됐어요"
        case .notActive: return "이미 끝난 판이에요"
        case .otherDevice: return otherDevice
        }
    }
}
