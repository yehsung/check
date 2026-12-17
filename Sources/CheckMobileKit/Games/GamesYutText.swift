import CheckCore
import Foundation

// 아잉 윷놀이 폰 문구(맥 feat/aing-yut 와 같은 서버 · 같은 규칙 — 대표 #d_Z2rb2dQABrTX "1대1만" · 판돈 없음).
// 게임 이름 · 판정 · 차례 줄 · 상태 낱말은 코어 `YutNoticeText` 한 곳에서 받는다. 이 표는 폰 화면에만 있는 단추 · 안내 줄이다.
// 뷰 밖(`#if os(iOS)` 밖)에 두는 까닭: 맥 스위트가 값으로 잰다(폰 뷰는 맥 스위트가 못 본다).
package enum GamesYutPhoneText {
    package static let title = YutNoticeText.title
    /// 게임 탭 카드 아이콘 — 맥 윷놀이 입구와 같은 기호(일일 미션 줄 `MeText.dailyMissionIcon(game: "yut")` 도 같다).
    package static let entrySymbol = "circle.grid.cross"
    package static let cardSubtitle = "1:1로 윷을 던져 말 넷을 먼저 내보내요"
    package static let cardOpenHint = "아잉 윷놀이 로비를 열어요"
    package static let startPractice = "컴퓨터와 1:1"
    package static let publicToggle = "공개 방(누구나 들어와요)"
    package static let makeRoom = "방 만들기"
    package static let join = "들어가기"
    package static let decline = "거절"
    package static let start = "시작"
    package static let closeRoom = "방 닫기"
    package static let leaveRoom = "나가기"
    package static let invite = "부르기"

    /// 부르기 줄 오른쪽 글 — 단추 대신 서는 한 줄. 〔GGL §6-1〕 이 게임을 못 하는 사람이 맨 앞('이 게임 못 함' — 이름 · 까닭 없이),
    /// 대결 중이면 '대결 중', 그 밖에는 nil(= [부르기] 단추).
    package static func inviteLock(_ user: YutPerson) -> String? {
        if user.gameBlocked == true { return GameBlockText.lobbyUserBlocked }
        if user.inMatch == true { return TugNoticeText.inMatch }
        return nil
    }

    /// 〔GGL §6-1〕 이 게임을 못 하는 사람 줄은 줄째 흐리게(0.55 — 다른 대결 로비와 같은 값).
    package static func userOpacity(_ user: YutPerson) -> Double { user.gameBlocked == true ? 0.55 : 1 }
    package static let host = "방장"
    package static let recordTitle = "내 전적"
    package static let rankingTitle = "이긴 판 순위"
    package static let away = "자리 비움"
    package static let leaveConfirm = "판에서 나갈까요?"
    package static let leaveWarning = "나가면 자리 비움이 되고, 컴퓨터가 대신 둬요. 루비는 걸려 있지 않아요."
    package static let keepPlaying = "계속하기"
    package static func roomOf(_ name: String) -> String { "\(name)의 방" }
    package static func record(_ record: YutRecord) -> String {
        "\(record.games)판 \(record.wins)승" + (record.rank.map { " · \($0)등" } ?? "")
    }
    package static func rankRow(wins: Int, games: Int) -> String { "\(wins)승 · \(games)판" }
    package static func enterNewPiece(_ home: Int) -> String { "\(YutNoticeText.newPiece) 올리기 (\(home))" }
    package static func memberState(_ state: String) -> String { state == "invited" ? "부르는 중" : "들어옴" }
}
