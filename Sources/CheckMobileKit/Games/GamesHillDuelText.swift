import CheckCore
import Foundation

// 아잉 언덕 드라이브 1:1 — 폰 글자(대표 #d_BUsrA9tavC4Q · 계약 CONTRACT-hill-duel.md §6 · §11).
// 게임 이름 · 판 문구 · 결과 문구는 코어 `HillDuelNoticeText` 한 곳(맥 1:1 창과 같은 출처)이고, 여기는 **폰에만 있는 줄**이다:
// 게임 탭 카드 · 로비 안내 · 판돈 시트 · 페달 조작 말(맥은 키) · 앱을 나가면 지는 경고 · 기권 확인.
// `#if os(iOS)` 가 없다 — macOS `swift test` 가 글자를 그대로 잰다.
package enum GamesHillDuelText {
    package static let title = HillDuelNoticeText.title
    /// 게임 탭 카드 · 화면 머리 그림. 혼자 판(`MiniGameKind.hill.icon` — car.side.fill)과 다른 기호여야 두 입구가 갈린다
    /// (맥 `HillDuelEntryIcon.symbol` 과 같은 이름 — SF Symbols 2 · iOS 14 부터라 이 앱 바닥에서 실재한다).
    package static let entrySymbol = "flag.checkered.2.crossed"
    package static let cardSubtitle = "같은 길 동시 출발 · 1,000 m 먼저 닿으면 이겨요"
    package static let cardOpenHint = "1:1 언덕 드라이브 로비를 열어요"
    package static let lobbyCaption = "근무 중이 아니어도 신청하고 받을 수 있어요"
    package static let usersTitle = HillDuelNoticeText.peopleHeading
    package static let loadingUsers = "상대 목록을 불러오고 있어요"
    package static let recordTitle = "내 전적"
    package static let rankTitle = HillDuelNoticeText.rankingHeading
    package static let rankHelp = "승점 = 승 − 패"
    package static let rankLoading = "순위를 불러오고 있어요"

    /// 이기는 법 · 조작(폰은 페달 둘 — 맥 `controlsLine` 의 키 글자를 쓰지 않는다).
    package static let howLines: [String] = [
        "같은 길을 동시에 출발해요. 1,000 m에 먼저 닿으면 이겨요",
        "3분이 지나면 더 멀리 간 사람이 이겨요",
        "상대 차는 반투명 유령으로 보여요",
        "오른쪽 페달 가속 · 왼쪽 페달 브레이크",
        "넘어지면 3초 쉬고 조금 뒤에서 다시 출발해요",
    ]

    // MARK: 판돈 시트

    package static func stakePromptTitle(name: String) -> String { "\(name)님에게 신청" }
    package static let stakePromptCaption = "판돈을 고르세요"
    package static func challengeWithStake(_ stake: Int) -> String { stake <= 0 ? "판돈 없이 신청하기" : "\(stake) 걸고 신청하기" }
    /// 이기면 받는 몫(계약 §5: 진 쪽 판돈이 이긴 쪽으로 — 수수료 없음, 맥 `stakeChip` 과 같은 수).
    package static func winLine(_ stake: Int) -> String { stake <= 0 ? HillDuelNoticeText.noStake : "이기면 +\(stake)" }

    // MARK: 신청 줄

    // 받은 신청 카드의 제목 · 둘째 줄은 코어 `HillDuelNoticeText.incomingTitle` · `incomingDetail`(맥 로비 카드와 같은 글 — 12-07 결정 H1).
    // 아래 두 줄은 보낸 신청 줄('…님의 대답을 기다려요' 아래)만 쓴다.
    package static func stakeLine(_ stake: Int) -> String {
        stake <= 0 ? HillDuelNoticeText.noStake : "판돈 \(stake)루비 · 이기면 +\(stake)"
    }
    /// " · 42초 남음" — 만료 시각(서버 ms)과 서버 지금(ms)으로. 모르면 빈 글자.
    package static func expiresSuffix(expiresAtMs: Double?, serverNowMs: Double) -> String {
        guard let expiresAtMs else { return "" }
        return " · " + HillDuelNoticeText.expiresIn(Int(((expiresAtMs - serverNowMs) / 1000).rounded(.up)))
    }

    /// 사람 줄 아래 한 줄(맥 로비 `tag(for:)` 와 같은 차례 — 옛 앱 · 대결 중 · 집중 · 근무 · 신청 가능).
    package static func userStatus(_ user: HillDuelUserRow) -> String {
        if !(user.capable ?? false) { return HillDuelNoticeText.outdated }
        if user.inMatch == true { return HillDuelNoticeText.inMatch }
        if user.focusMode == true { return HillDuelNoticeText.focused }
        if user.isWorking == true { return HillDuelNoticeText.working }
        return "신청할 수 있어요"
    }

    package static func record(wins: Int?, losses: Int?, draws: Int?, rank: Int?) -> String {
        guard let wins else { return "아직 기록이 없어요" }
        return HillDuelNoticeText.record(wins: wins, losses: losses ?? 0, draws: draws ?? 0) + (rank.map { " · \($0)등" } ?? "")
    }

    package static func points(_ value: Int) -> String { "승점 \(value >= 0 ? "+" : "")\(value)" }

    // MARK: 판

    /// 판 중 화면 아래 한 줄 — 폰은 앱을 나가면 판 루프가 멎어 보고가 끊기고 15초 침묵으로 **진다**(계약 §6 · 테트리스 폰과 같은 경고).
    package static let leaveWarning = "판 중에 앱을 나가면 판이 멈춰서 15초 뒤에 져요. 대결이 끝날 때까지 앱을 켜 두세요."
    package static let remainingCaption = "남은 시간"
    /// 판 중 머리(진행 카드 윗줄)의 판돈 칩 — 맥 판 머리 칩과 같은 말('판돈 5 · 이기면 +5' · 코어 `HillDuelNoticeText.stakeChip`).
    /// 판돈 0(판돈 없는 판)이면 칩이 없다(nil).
    package static func stakeChip(_ stake: Int) -> String? { stake > 0 ? HillDuelNoticeText.stakeChip(stake) : nil }
    /// 남은 시간 "2:41"(초가 모르면 3:00 — 맥 `HillDuelProgressCard.clock` 과 같은 규칙). 초는 코어 판 시계(`HillDuelSnapshot.remainingSeconds`
    /// — 서버 출발 시각 + 3분 · 12-07 결정 H3)라 내 판이 먼저 끝나도 · 다시 켠 판도 흐르고, 끝난 판은 끝난 시각의 값으로 선다.
    package static func clock(_ seconds: Int?, finished: Bool) -> String {
        let left = max(0, seconds ?? (finished ? 0 : 180))
        return "\(left / 60):" + String(format: "%02d", left % 60)
    }
    /// 판 아래 줄 상대 상태 칩 — 달리는 중이 아니면 '상대 …'(맥 상대 카드 상태 줄과 같은 낱말 `HillDuelNoticeText.stat*`). 달리는 중 · 모름은 nil.
    package static func opponentStatusLine(_ status: HillGame.DuelStatus?) -> String? {
        switch status {
        case .respawning?: return "상대 " + HillDuelNoticeText.statCrashed
        case .outOfCoffee?: return "상대 " + HillDuelNoticeText.statOut
        case .finished?: return "상대 " + HillDuelNoticeText.statGoal
        case .running?, nil: return nil
        }
    }
    package static func crashes(me: Int, opponent: Int, opponentName: String) -> String {
        "넘어진 횟수 나 \(me) · \(opponentName) \(opponent)"
    }

    package static let resign = HillDuelNoticeText.resign
    package static func resignWarning(stake: Int?) -> String {
        guard let stake, stake > 0 else { return "기권하면 이 판은 져요" }
        return "기권하면 이 판은 지고 판돈 \(stake)루비를 잃어요"
    }
    package static let confirmResign = "기권하기"
    package static let keepPlaying = "계속하기"
}
