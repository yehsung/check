import CheckCore
import Foundation

// 아잉 줄다리기 폰 문구(맥 feat/aing-tug 와 같은 서버 · 같은 규칙 — 대표 #d_xuZ8pQuBpRUh "다섯 가지 모두 추천대로").
// 게임 이름 · 판정 · 끝난 까닭 · 판돈 낱말은 코어 `TugNoticeText` 한 곳에서 받는다. 폰에서 다른 것은 손짓 안내뿐이다(스페이스 대신 [당기기] 단추).
// 낱말은 '대결' · '신청'(대전 · 초대 금지). 루비는 글자로 "N루비" 이고 그림은 `RubyIcon` 이다(💎 글자 금지). '생존' 낱말 금지.
package enum GamesTugPhoneText {
    package static let title = TugNoticeText.title
    /// 게임 탭 카드 아이콘 — 맥 줄다리기 입구와 같은 기호(일일 미션 줄 `MeText.dailyMissionIcon(game: "tug")` 도 같다).
    package static let entrySymbol = "figure.strengthtraining.functional"
    package static let cardSubtitle = "20초 동안 박자에 맞춰 당겨요"
    package static let cardOpenHint = "아잉 줄다리기 로비를 열어요"

    // MARK: 로비

    package static let recordTitle = "내 전적"
    package static let loadingUsers = "상대 목록을 불러오고 있어요"
    package static let startPractice = "연습 시작"
    package static let rankLoading = "순위를 불러오고 있어요"
    /// 맥 `TugNoticeText.howTo` 의 '스페이스' 를 손가락으로 바꾼 줄.
    package static let howTo = "화면의 '영차' 원에 맞춰 [당기기]를 누르세요. 박자에 맞으면 세게, 빗나가면 약하게 당겨요. 막 누르면 손이 미끄러져요."
    package static let stakeNote = "이기면 건 만큼 더 받고, 비기면 돌려받아요"
    package static let stakePromptCaption = "판돈을 고르세요"
    package static func stakePromptTitle(_ name: String) -> String { "\(name)님에게 신청" }
    package static func challengeWithStake(_ stake: Int) -> String { stake <= 0 ? "판돈 없이 신청하기" : "\(stake)루비 걸고 신청하기" }
    package static func incomingFrom(_ name: String) -> String { "\(name)님의 신청" }
    package static func points(_ points: Int) -> String { "\(points)점" }

    /// 사람 줄 부제(새 로비 12-11 — 코어 `YutTugLobbyText.tugUserStatus` 한 곳, 맥 · 안드로이드와 같은 글).
    /// 서열: 그룹이 막음 > 옛 앱 > 대결 중 > 집중 > 근무 중 > 근무 안 함.
    package static func userStatus(_ user: TugUserRow) -> String { YutTugLobbyText.tugUserStatus(user) }

    /// 순위 줄 오른쪽 승점('+4' · '0' · '−3').
    package static func signedPoints(_ points: Int) -> String { points > 0 ? "+\(points)" : (points < 0 ? "−\(-points)" : "0") }
    /// 순위 줄 승점 아래 전적('6승 2패 1무').
    package static func rankRecord(_ row: TugRankingRow) -> String { TugNoticeText.record(wins: row.wins, losses: row.losses, draws: row.draws) }

    /// 〔GGL §6-1〕 이 게임을 못 하는 사람 줄은 줄째 흐리게(0.55 — 다른 대결 로비와 같은 값).
    package static func userOpacity(_ user: TugUserRow) -> Double { user.gameBlocked == true ? 0.55 : 1 }

    // MARK: 판

    /// 판 단추 — 맥은 "당기기 (스페이스)", 폰은 단추 하나.
    package static let pullButton = TugNoticeText.pull
    package static let resignConfirm = "기권할까요?"
    package static let resignWarningStake = "기권하면 판돈을 잃어요"
    package static let resignWarningFree = "기권하면 이 판은 진 것으로 남아요"
    package static func resignWarning(stake: Int?) -> String { (stake ?? 0) > 0 ? resignWarningStake : resignWarningFree }
    package static let confirmResign = "기권하기"
    package static let keepPlaying = "계속하기"

    /// "0:17" — 남은 초.
    package static func clock(_ seconds: Int?) -> String {
        guard let seconds else { return "0:\(TugRules.durationMs / 1000)" }
        return "0:" + String(format: "%02d", max(0, seconds))
    }
}

extension TugStore {
    /// 신청 줄 얼굴의 사진 — 12-06 얼굴 규칙(대표 #d_ZyQZSTg31DEm): 목록 · 초대 줄은 사진 먼저.
    /// 서버 신청 줄(from · to)에는 사진 칸이 없어서, 같은 로비 응답의 사람 목록(users — person__card 'lobby' 가 공개 범위를 이미 걸렀다)에서
    /// id 로 찾는다. 가벼운 로비 조회는 앞 목록을 이어 쥔다(refreshLobby). 목록에 없으면 nil → 착용 캐릭터 얼굴. 안드로이드 TugStore.photoURL 과 같다.
    package func photoURL(_ peer: TugPeerRow?) -> URL? {
        guard let id = peer?.id.lowercased(), !id.isEmpty else { return nil }
        return lobby?.users?.first { $0.id.lowercased() == id }?.avatarUrl.flatMap(URL.init(string:))
    }
}
