import CheckCore
import Foundation

// MARK: - 아잉 박치기 축구 — 폰 글(맥 · 코어와 같은 글은 코어에서 받는다 — 여기는 폰에만 있는 줄)
//
// 판 위 글('골!' · '시작!' · 끝 사유 · 결과 줄)은 코어 `BumpSoccerNoticeText` · `BumpSoccerPracticeText` · `BumpSoccerDuelText` 한 곳이다.
// 폰은 조작이 화면 단추라 맥의 키 안내('← → 이동 · ↑ 점프 · 스페이스 차기')를 쓰지 않는다 — 단추 글자가 곧 안내다.

package enum GamesSoccerText {
    package static let title = BumpSoccerNoticeText.gameName
    /// 같이 하기 문 기호(RULES §4.1 — 다른 문 기호와 겹치지 않는다).
    package static let entrySymbol = "soccerball"
    package static let cardSubtitle = "1:1 대결 · 컴퓨터와 연습도 돼요"
    package static let cardOpenHint = "박치기 축구 화면을 열어요"

    // MARK: 단추

    package static let jump = BumpSoccerPracticeText.keyJump
    package static let kick = BumpSoccerPracticeText.keyKick
    package static let moveLeft = "왼쪽으로"
    package static let moveRight = "오른쪽으로"
    package static let pause = "일시정지"

    // MARK: 사람 줄 · 아래 줄

    /// 상대 기기 글자(RULES §2.9 — 로비 사람 줄 · 받은 신청 · 판 중 상대 카드). 모르는 값은 nil(글자를 안 쓴다).
    package static func device(_ platform: String?) -> String? {
        switch platform?.lowercased() {
        case "mac": return "맥"
        case "ios": return "아이폰"
        case "android": return "안드로이드"
        case "windows": return "윈도우"
        default: return nil
        }
    }

    /// 이 기기(아이폰) 글자 — 내 칸 이름 옆.
    package static let myDevice = "아이폰"

    /// 이름 · 기기('콩이 · 맥'). 기기를 모르면 이름만.
    package static func nameWithDevice(_ name: String, platform: String?) -> String {
        guard let device = device(platform) else { return name }
        return "\(name) · \(device)"
    }

    /// 연습 사람 줄 오른쪽('컴퓨터 · 보통').
    package static func cpuLine(_ level: BumpSoccerPracticeLevel) -> String {
        "\(BumpSoccerPracticeText.cpuCaption) · \(BumpSoccerNoticeText.levelName(level))"
    }

    /// 1:1 판 아래 줄(판돈이 켜진 판만 — '판돈 5 · 이기면 +5'). 판돈 0 이면 nil(줄을 숨긴다 · 맥 '판돈 [0] 이면 줄 숨김'과 같은 결정).
    package static func stakeFooter(_ stake: Int) -> String? {
        stake > 0 ? "판돈 \(stake) · 이기면 +\(stake)" : nil
    }

    /// 결과 뒤 [다시 신청] — 판돈이 있으면 '같은 판돈으로 다시 신청'(RULES §2.7 · 오목에 있는 글).
    package static func rematch(stake: Int) -> String {
        stake > 0 ? "같은 판돈으로 다시 신청" : BumpSoccerDuelText.rematch
    }

    // MARK: 연습

    package static let practiceHeading = BumpSoccerPracticeText.lobbyTitle
    package static let practiceStart = "연습 시작"
    package static let levelLabel = "세기"
    /// 세기 단추 아래 하늘 이름('아침 · 해질녘 · 밤').
    package static func levelOption(_ level: BumpSoccerPracticeLevel) -> String {
        "\(BumpSoccerNoticeText.levelName(level)) · \(BumpSoccerPracticeText.skyName(level))"
    }
    package static let pausedHint = "이어하기를 누르면 3-2-1 뒤에 이어 가요"

    // MARK: 로비 하는 법(RULES §5.3 — 앱 내림 줄 포함)

    package static let howToHeading = "하는 법"
    /// 규칙 한 줄('60초 · 먼저 5골 · 같으면 연장 30초' — `BumpSoccerDuelText.tagline`)은 로비 맨 위에 이미 있어 여기 다시 쓰지 않는다
    /// (같은 화면에 같은 글 두 번 금지 — 12-07 K5 와 같은 규칙).
    package static let howTo: [String] = [
        "◀ ▶ 는 누르는 동안 움직이고, 점프 · 차기는 누를 때마다 한 번",
        "공을 머리로 받거나 차서 오른쪽 골대에 넣어요",
        "판 중에 앱을 내린 시간이 한 판에 합쳐 15초를 넘으면 져요",
        "연결이 느리면 시작 전에 알려 드려요",
    ]

    /// 기권 확인 시트(불투명 — RULES §2.6 · `.confirmationDialog` 금지).
    package static let resignTitle = BumpSoccerDuelText.resignConfirm
    package static let resignNote = "기권하면 판돈을 잃고 전적에 패로 남아요"

    /// 받은 신청 둘째 줄('판돈 없이 · 42초' · '판돈 5루비 · 42초').
    package static func inviteLine(stake: Int, secondsLeft: Int) -> String {
        let head = stake == 0 ? BumpSoccerDuelText.noStake : "판돈 \(stake)루비"
        return "\(head) · \(max(0, secondsLeft))초"
    }

    /// 순위 한 줄의 뒤('3승 1패 0무 · 9점').
    package static func rankingLine(wins: Int, losses: Int, draws: Int, points: Int) -> String {
        "\(BumpSoccerDuelText.record(wins: wins, losses: losses, draws: draws)) · \(points)점"
    }

    package static let noRanking = "아직 순위가 없어요"
}
