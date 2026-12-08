// MARK: - 아잉 박치기 축구 — 연습 화면 문구 한 곳(맥 먼저 · 아이폰 · 안드로이드가 같은 글을 쓴다)
//
// 연습(RULES §3 · §5.2 '연습' 줄): 컴퓨터 = 게임 말 '살구 아잉' · 머리글 칩 '연습 · 기록 없음' · 결과 [다시 하기] [로비로].
// 판 위 글자 효과(골! · 자책골! · 뽀잉! · 시작! · 연장!)는 1:1 판도 같은 글이다(SPEC v0.1 §8).

package enum BumpSoccerPracticeText {
    /// 연습 상대(게임 말 — 이 카드만 사람 이름 대신 쓴다).
    package static let cpuName = "살구 아잉"
    /// 오른쪽 카드 머리 · 결과 카드 오른쪽 숫자 아래.
    package static let cpuCaption = "컴퓨터"
    package static let meShort = "나"
    package static let opponentShort = "컴퓨터"
    /// 창 머리글 둘째 줄(연습 판).
    package static let subtitle = "컴퓨터와 연습"
    /// 창 머리글 오른쪽 칩(연습 판).
    package static let headerChip = "연습 · " + BumpSoccerNoticeText.noRecord
    /// 결과 카드 아랫줄.
    package static let resultFootnote = "연습이라 루비 · 기록이 없어요"

    /// 시작 연출 아래 띠 — '살구 아잉 · 보통'.
    package static func introCaption(_ level: BumpSoccerPracticeLevel) -> String {
        cpuName + " · " + BumpSoccerNoticeText.levelName(level)
    }

    /// 판 위 글자 효과.
    package static let goal = "골!"
    package static let ownGoal = "자책골!"
    package static let boing = "뽀잉!"
    package static let start = "시작!"
    package static let golden = "연장!"

    /// 판 아래 조작 줄(키 칩 + 뜻).
    package static let keyMove = "이동"
    package static let keyJump = "점프"
    package static let keyKick = "차기"
    package static let keyPause = "정지"
    package static let spaceKey = "스페이스"

    /// 단추.
    package static let quit = "그만하기"
    package static let again = "다시 하기"
    package static let toLobby = "로비로"
    package static let resume = "이어하기"

    /// 정지 가림막.
    package static let pausedTitle = "멈췄어요"
    package static let pausedHint = "esc 를 다시 눌러도 이어 가요"

    /// 판 중 오른쪽 열 아래 안내.
    package static let levelHint = "세기는 로비 연습 단추에서 골라요"

    /// 로비 연습 카드.
    package static let lobbyTitle = "컴퓨터와 연습"
    package static let lobbyLine = cpuName + "과 한 경기 · 루비 · 기록 없이"
    /// 연습 규칙 한 줄 — 연습 엔진 규칙 값에서(12-08 · `BumpSoccerNoticeText.rulesLine`).
    package static let lobbyRules = BumpSoccerNoticeText.rulesLine(.practice)
    package static let lobbyPick = "세기를 누르면 바로 시작해요"
    /// 1:1 자리(서버 문이 열린 뒤 1:1 갈래가 채운다).
    package static let duelSoon = "1:1 대결은 곧 열려요"

    /// 세기 단추 아랫줄(하늘).
    package static func skyName(_ level: BumpSoccerPracticeLevel) -> String {
        switch level {
        case .easy: return "아침 하늘"
        case .normal: return "해질녘"
        case .hard: return "밤 경기"
        }
    }

    /// 사이드바 문 말풍선.
    package static let sidebarHelp = "공을 머리로 받아 넣는 1:1 축구 · 컴퓨터와 연습도 돼요"

    /// 보이스오버 — 판 캔버스.
    package static let canvasAccessibility = "판 · 왼쪽 오른쪽 화살표로 이동, 위 화살표로 점프, 스페이스로 차기, esc 로 정지"

    /// 연습 결과 보이스오버 · 진단 한 줄.
    package static func resultAccessibility(mine: Int64, theirs: Int64) -> String {
        BumpSoccerNoticeText.practiceResult(mine: mine, theirs: theirs) + " · " + BumpSoccerNoticeText.noRecord
    }
}
