import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 그룹 고르기 칩 줄을 없앤 전 · 후 창 높이 재기(12-01) — 새 뷰를 쓰지 않아 칩 줄이 있던 커밋에서도 그대로 돈다(전 그림을 그 커밋에서 굽는다).
//  · 작은 그룹(3명 — 목록이 상한 안): 칩 줄만큼 창이 짧아지는가.
//  · 큰 그룹(소마 — 목록이 상한에 걸림): 창 높이와 보이는 그룹원 수가 어떻게 바뀌는가.
// CHECK_GROUP_RENDER_DIR 가 있으면 ui5-<small|big>-<단계>.png(단계 = CHECK_GROUP_PICKER_STAGE, 기본 after).

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture

private struct OpenHomeScenario: View {
    let store: WorkTimerStore

    var body: some View {
        let _ = (store.isMenuPresented = true)
        CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true)
    }
}

private let scenarioNames = ["민지", "준호", "하늘", "하은", "서연", "도윤", "지우", "가람", "나래", "다솜", "라온", "마루"]

@MainActor
func groupPickerScenarioStore(_ host: String, now: Date, big: Bool, function: String = #function) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: G2.boot(), function: function)
    let count = big ? scenarioNames.count : 2
    var members = [F.boardMember(F.me, "예성", role: "member", working: true, since: now.addingTimeInterval(-3_900), today: 3_900, week: 61_200)]
    for index in 0..<count {
        let id = String(format: "00000000-0000-0000-0000-0000000005%02d", index)
        let working = index % 2 == 0
        members.append(F.boardMember(id, scenarioNames[index], role: "member", working: working,
                                     since: working ? now.addingTimeInterval(-Double(1_800 + index * 600)) : nil,
                                     today: 1_800 + index * 600, week: 20_000 + index * 4_000))
    }
    let name = big ? "소마" : "아잉 스터디"
    groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, name, role: "member", count: big ? 80 : 3),
                                             F.row(F.teamB, big ? "아잉 스터디" : "소마", role: "member", count: big ? 3 : 80)]),
                    board: F.boardJSON(F.teamA, name: name, goal: 40, myRole: "member", now: now, members: members))
    store.displayNow = now
    return store
}

@Suite("그룹 고르기 — 전 · 후 창 높이(작은 그룹 · 큰 그룹)", .serialized)
@MainActor
struct GroupPickerScenarioRenderTests {
    @Test("렌더 — 작은 그룹 · 큰 그룹 홈 팝오버(700pt 안)")
    func renderScenarios() throws {
        let now = Date()
        let stage = ProcessInfo.processInfo.environment["CHECK_GROUP_PICKER_STAGE"] ?? "after"
        for big in [false, true] {
            let store = groupPickerScenarioStore("group-picker-scenario-\(big ? "big" : "small")", now: now, big: big)
            defer { groupScreenStopLoops(store) }
            let rep = try #require(CheckRenderSettle.bitmap(OpenHomeScenario(store: store).fixedSize(), scale: 2))
            #expect(CGFloat(rep.pixelsHigh) / 2 <= 700)
            print("PICKER-HEIGHT \(stage) \(big ? "big" : "small") \(rep.pixelsHigh / 2)pt")
            if let out = ProcessInfo.processInfo.environment["CHECK_GROUP_RENDER_DIR"] {
                let dir = URL(fileURLWithPath: out, isDirectory: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try #require(rep.representation(using: .png, properties: [:]))
                    .write(to: dir.appendingPathComponent("ui5-\(big ? "big" : "small")-\(stage).png"))
            }
        }
    }
}
