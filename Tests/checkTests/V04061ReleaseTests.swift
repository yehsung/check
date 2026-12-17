import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.6.1 — 아잉 탱크 · 언덕 드라이브 · 박치기 축구 입구만 내린 작은 판)
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.4.6 → 여기).
// 12-12 대표: 탱크 · 언덕 · 축구를 고칠 때까지 못 하게 막기(서버 길 16:57 닫힘 · 17:07 게임 스위치 끔) →
// #d_IFdaAF0AVnlh "맥 작은 판을 바로 내서 세 게임을 숨기기". 0.4.6(149) 바로 위 — 다음 맥 판은 151 부터.
//
// 골라 돌리는 필터:
//   --filter 'checkTests\.(v04061VersionAndChangelog|v04061ThreeGamesLeaveEveryDoor|v0406VersionAndChangelog|v04041YutTugLeaveTheSidebar)\('
@Test("버전 0.4.6.1 / 150 · CHANGELOG 0.4.6.1 이 맨 위(한 줄 · 배너 폭 안 · 내부 어휘 없음)")
func v04061VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    #expect(squashed.contains("<key>CFBundleShortVersionString</key><string>0.4.6.1</string>"))
    #expect(squashed.contains("<key>CFBundleVersion</key><string>150</string>"))
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.6.1\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    #expect(items == ["- 언덕 드라이브 · 박치기 축구 · 탱크는 다듬어서 다시 열게요"], "항목 \(items)")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v04061] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "스위치", "산타", "선물", "순록"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘 · 숨긴 행사('\(banned)')가 있다")
    }
    // 맨 위 섹션이어야 한다(릴리스 스크립트가 맨 위 버전을 쓴다).
    let top = try #require(changelog.range(of: "\n## ")).upperBound
    #expect(changelog[top...].hasPrefix("0.4.6.1\n"), "0.4.6.1 이 맨 위 섹션이 아니다")
}

/// 없으면(결과): 서버 길은 닫혔는데 0.4.6 안에서 언덕 드라이브 혼자 · 아잉 탱크 · 박치기 축구 '컴퓨터와 연습'을 그대로 할 수 있다.
@Test("0.4.6.1: 세 게임의 입구가 모두 빠지고 다른 게임 순서는 그대로")
@MainActor
func v04061ThreeGamesLeaveEveryDoor() throws {
    // 혼자 하기 칸 — 언덕 드라이브 · 아잉 탱크만 빠진다(나머지 순서 그대로). 격자 높이는 비워 두는 네 줄 그대로.
    #expect(MacGamesTakedown.hiddenSoloKinds == [.hill, .tank])
    #expect(MiniGameKind.macShownCases == [.timingBar, .flappy, .tetris, .crossy])
    #expect(MiniGameKind.macShownCases.count == MiniGameKind.macCases.count - 2, "기준선: 내린 두 게임만 빠져야 한다")
    #expect(MiniGameWindowLayout.sidebarSoloGridRows == MiniGameWindowLayout.sidebarSoloReservedRows)
    // 같이 하기 칸 — 윷 · 줄다리기(0.4.4.1)에 언덕 1:1 · 박치기 축구를 더해 내린다. 나머지 여덟 문 순서 그대로.
    #expect(MiniGameDuelDoor.hiddenFromSidebar == [.yut, .tug, .hillDuel, .bumpSoccer])
    #expect(MiniGameDuelDoor.sidebarDoors == [.gomoku, .chess, .tetris, .rummy, .reversi, .mahjong, .crossyDuel, .alkkagi])
    #expect(MiniGameWindowLayout.sidebarDuelRows == 8)
    #expect(MiniGameDuelInvites.scrollTarget(from: nil, to: MiniGameDuelInvites(hillDuel: true, bumpSoccer: true), hidden: []) == nil)
    #expect(MiniGameDuelInvites.scrollTarget(from: nil, to: MiniGameDuelInvites(alkkagi: true), hidden: []) == .alkkagi)
    // 지난번 고른 게임이 내린 게임이면 첫 게임으로 연다 — 다른 게임은 그대로.
    #expect(MacGamesTakedown.shownKind(.hill) == .timingBar)
    #expect(MacGamesTakedown.shownKind(.tank) == .timingBar)
    #expect(MacGamesTakedown.shownKind(.crossy) == .crossy)
    // 그룹 '막은 게임' 고르기에서도 빠진다(아이폰 · 안드로이드 GamesTakedown 과 같은 규약).
    #expect(MiniGameDuelDoor.hiddenGameBlockKeys.isSuperset(of: [GameBlockKey.hill, GameBlockKey.bumpSoccer]))

    let panel = V0317ShopTests.stripped(try V0317ShopTests.source("MiniGamePanel.swift"))
    #expect(panel.contains("let kinds = MiniGameKind.macShownCases"), "혼자 하기 칸이 내린 게임까지 세운다")
    #expect(panel.contains("if showsHillDuel && !MacGamesTakedown.hidesHillDuel { MiniGameHillDuelEntryButton("), "언덕 1:1 문이 그대로 선다")
    #expect(panel.contains("if !MacGamesTakedown.hidesBumpSoccer { MiniGameBumpSoccerEntryButton("), "박치기 축구 문(연습 포함)이 그대로 선다")
    #expect(panel.contains("MiniGameAlkkagiEntryButton("), "기준선: 알까기 문은 그대로 있어야 한다")
    let menu = V0317ShopTests.stripped(try V0317ShopTests.source("CheckMenuView.swift"))
    #expect(menu.contains("guard !MacGamesTakedown.hidesHillDuel else { return nil }"), "팝오버 언덕 1:1 신청 배너가 뜬다")
    #expect(menu.contains("guard !MacGamesTakedown.hidesBumpSoccer else { return nil }"), "팝오버 박치기 축구 신청 배너가 뜬다")
    let overlay = V0317ShopTests.stripped(try CheckCoreSourceLayout.joinedSplitSource("CheckOverlayWindow.swift"))
    #expect(overlay.components(separatedBy: "guard !MacGamesTakedown.hidesHillDuel else { return }").count - 1 == 2, "캐릭터 말풍선(언덕 1:1)이 뜬다")
    #expect(overlay.components(separatedBy: "guard !MacGamesTakedown.hidesBumpSoccer else { return }").count - 1 == 2, "캐릭터 말풍선(박치기 축구)이 뜬다")
    let app = V0317ShopTests.stripped(try V0317ShopTests.source("CheckApp.swift"))
    #expect(app.contains("hasHillDuelInvite: appDelegate.store.hillDuel.hasIncomingInvite && !MacGamesTakedown.hidesHillDuel"))
    #expect(app.contains("hasBumpSoccerInvite: appDelegate.store.bumpSoccerDuel.hasIncomingInvite && !MacGamesTakedown.hidesBumpSoccer"))
}

/// 고르기 · 문 열기 함수도 내린 게임에서는 아무것도 하지 않는다(사이드바 말고 다른 길이 생겨도 막힌다).
@Test("0.4.6.1: 내린 게임은 고를 수도, 문을 열 수도 없다 — 다른 게임은 그대로 고른다")
@MainActor
func v04061StoreRefusesHiddenGames() {
    let suite = CheckTestScratch.uniqueSuitePath()
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    // 지난번에 언덕 드라이브를 골라 둔 사람.
    defaults.set(MiniGameKind.hill.rawValue, forKey: WorkTimerStore.miniGameKindKey)
    let store = WorkTimerStore(environment: [:], defaults: defaults)
    #expect(store.miniGameKind == .timingBar, "지난번 고른 내린 게임으로 창이 열린다")
    #expect(defaults.string(forKey: WorkTimerStore.miniGameKindKey) == MiniGameKind.hill.rawValue, "저장값을 지웠다(다시 열면 돌아와야 한다)")
    store.selectMiniGame(.tank)
    #expect(store.miniGameKind == .timingBar, "내린 게임을 골랐다")
    store.selectMiniGame(.crossy)
    #expect(store.miniGameKind == .crossy, "기준선: 다른 게임은 고른다")
    var presented = 0
    let previous = BumpSoccerWindowDoor.present
    BumpSoccerWindowDoor.present = { presented += 1 }
    defer { BumpSoccerWindowDoor.present = previous }
    store.openBumpSoccerFromMiniGame()
    #expect(presented == 0, "박치기 축구 창(연습)을 열었다")
}
