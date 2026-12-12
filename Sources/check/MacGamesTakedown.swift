import CheckCore
import Foundation

// MARK: - 맥 0.4.6.1 — 아잉 탱크 · 언덕 드라이브 · 박치기 축구를 내린다(입구만)
//
// 12-12 대표: 탱크 · 언덕 · 축구를 고칠 때까지 사람들이 못 하게 막으라고 하셨다 → 서버 길은 16:57 에 닫혔고(1:1 신청 · 대기방 ·
// 혼자 판 점수 · 일일 미션) 17:07 에 게임 스위치로 껐다. 그래도 0.4.6 안에서 언덕 드라이브 혼자 · 아잉 탱크 · 박치기 축구
// '컴퓨터와 연습'은 서버 없이 돌아 할 수 있었다 → 결재 #d_IFdaAF0AVnlh "맥 작은 판을 바로 내서 세 게임을 숨기기".
//
// 숨기는 곳(입구 전부): 미니게임 창 혼자 하기 칸(언덕 드라이브 · 아잉 탱크) · 같이 하기 칸(언덕 드라이브 1:1 · 박치기 축구 — 연습도
// 그 창 안이라 함께 막힌다) · 팝오버 신청 배너 · 캐릭터 말풍선 · 메뉴바 신청 점 · 지난번 고른 게임이 둘 중 하나였던 사람의 첫 화면.
// 게임 코드 · 창 배선 · 저장값은 그대로 둔다. **다시 열 때는 아래 두 집합을 비우면 된다**(0.4.4.1 윷 · 줄다리기와 같은 방식 —
// 같이 하기 문은 `MiniGameDuelDoor.hiddenFromSidebar` 가 이 집합을 함께 든다).
enum MacGamesTakedown {
    /// 혼자 하기 칸에서 내린 게임.
    static let hiddenSoloKinds: Set<MiniGameKind> = [.hill, .tank]
    /// 같이 하기 칸에서 내린 문(박치기 축구의 '컴퓨터와 연습'도 이 문 안에 있다).
    static let hiddenDuelDoors: Set<MiniGameDuelDoor> = [.hillDuel, .bumpSoccer]

    static var hidesHillDuel: Bool { hiddenDuelDoors.contains(.hillDuel) }
    static var hidesBumpSoccer: Bool { hiddenDuelDoors.contains(.bumpSoccer) }

    /// 미니게임 창이 보여 줄 게임 — 내린 게임이면 첫 게임(타이밍 바)으로 연다. 저장된 값은 건드리지 않는다.
    static func shownKind(_ kind: MiniGameKind) -> MiniGameKind {
        hiddenSoloKinds.contains(kind) ? .timingBar : kind
    }
}

extension MiniGameKind {
    /// 맥 혼자 하기 칸에 세우는 게임(`macCases` 순서에서 내린 게임만 뺀다).
    static var macShownCases: [MiniGameKind] { macCases.filter { !MacGamesTakedown.hiddenSoloKinds.contains($0) } }
}
