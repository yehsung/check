import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.4.1 — 아잉 윷놀이 · 아잉 줄다리기 문만 내린 작은 판)
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.4.4 → 여기).
// 12-09 대표 "이거 게임 빨리 내려 일단. 다시 개선해서 내야하니까"(서버 문 닫기 · 미션 빼기는 같은 날 끝) →
// #d_X1BNi0rx0HAe "버튼만 숨긴 맥 앱을 급히 따로 내기". 0.4.4(146) 바로 위 — 0.4.5 는 148 부터.
//
// 골라 돌리는 필터:
//   --filter 'checkTests\.(v04041VersionAndChangelog|v04041YutTugLeaveTheSidebar|v0404VersionAndChangelog|v0387SantaShipsHidden)\('
@Test("CHANGELOG 0.4.4.1(한 줄 · 배너 폭 안 · 내부 어휘 없음) — 버전 고정은 0.4.5 게이트로")
func v04041VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    // 0.4.5 부터 버전 고정 · 맨 위 단언은 V0405ReleaseTests 가 든다(관행 — 0.4.4.1 섹션 글 단언만 남긴다).
    _ = squashed
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.4.1\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    #expect(items.count == 1, "항목 \(items) — 윷놀이 · 줄다리기 내림 한 줄")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v04041] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "스위치", "산타", "선물", "순록"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘 · 숨긴 행사('\(banned)')가 있다")
    }
    #expect(items.contains { $0.contains("윷놀이") && $0.contains("줄다리기") }, "윷놀이 · 줄다리기 줄이 없다")
}

/// 0.4.4.1 에서 내린 두 문을 0.4.9 에서 되살렸다(대표 #d_uplcKyndgOiX "맥부터 먼저 열고, 두 폰은 판이 나오는 대로 열기").
/// 없으면(결과): 새 모습이 든 맥 판인데 같이 하기 칸에 윷놀이 · 줄다리기 문이 없어 서버 문을 열어도 들어갈 곳이 없다.
@Test("0.4.9: 같이 하기 칸에 아잉 윷놀이 · 아잉 줄다리기 문이 알까기 뒤에 다시 서고 나머지 문 순서는 그대로")
func v04041YutTugLeaveTheSidebar() throws {
    #expect(MiniGameDuelDoor.hiddenFromSidebar.isEmpty)
    // 레이아웃 줄은 열 + 박치기 축구 = 열하나(언덕 1:1 은 서버 문이라 세지 않는다).
    // 〔12-18〕 아잉 탱크 1:1 이 맨 뒤에 붙는다 — 언덕 1:1 처럼 서버 문이 열릴 때만 서서 레이아웃 줄 수(열하나)는 그대로.
    #expect(MiniGameDuelDoor.sidebarDoors == [.gomoku, .chess, .tetris, .rummy, .reversi, .mahjong, .crossyDuel, .alkkagi, .yut, .tug, .hillDuel, .bumpSoccer, .tankDuel])
    #expect(MiniGameWindowLayout.sidebarDuelRows == 11)
    // 되살린 문에 신청 점이 서면 칸이 그 줄로 굴러간다 — 기준선: 알까기 점도 굴린다.
    #expect(MiniGameDuelInvites.scrollTarget(from: nil, to: MiniGameDuelInvites(yut: true)) == .yut)
    #expect(MiniGameDuelInvites.scrollTarget(from: nil, to: MiniGameDuelInvites(tug: true)) == .tug)
    #expect(MiniGameDuelInvites.scrollTarget(from: nil, to: MiniGameDuelInvites(alkkagi: true)) == .alkkagi)
    let panel = V0317ShopTests.stripped(try V0317ShopTests.source("MiniGamePanel.swift"))
    #expect(panel.contains("MiniGameYutEntryButton(") && panel.contains("MiniGameTugEntryButton("), "사이드바에 윷놀이 · 줄다리기 문이 없다")
    #expect(panel.contains("MiniGameAlkkagiEntryButton("), "기준선: 알까기 문은 그대로 있어야 한다")
}
