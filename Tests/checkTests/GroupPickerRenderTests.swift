import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 12-01 대표 "그리고 이렇게 2중으로 나누지 말고 밑에 소마 라고 나외있는 부분이 그냥 그룹 선택창이 되게끔. 저거 클릭하면 그룹들 종류 뜨는 게
// 약간 팝업처럼 쫘르륵 뜨게끔. 해서 위에 쓸데없이 줄 하나 더 쓰는것좀 개선하자" — 홈 팝오버 전 · 후 렌더.
// CHECK_GROUP_RENDER_DIR 가 있으면 ui5-home-<단계>.png(단계 = CHECK_GROUP_PICKER_STAGE, 기본 after) — 창은 안 띄운다.

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture

/// 렌더 헬퍼가 판마다 팝오버의 '닫힘'을 적어 시계가 멈추는 것을 판마다 되돌린다(`GroupChatStickerRoomsTests` 와 같은 사정).
private struct OpenHomeForRender: View {
    let store: WorkTimerStore
    var pickerOpen = false

    var body: some View {
        let _ = (store.isMenuPresented = true)
        CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true, previewGroupPickerOpen: pickerOpen)
    }
}

@Suite("그룹 고르기 — 카드 이름 목록", .serialized)
@MainActor
struct GroupPickerTests {
    @Test("목록: 내 그룹 전부(서버 순서 · 이름만) · 지금 그룹 ✓ · 다른 그룹의 기다리는 요청 배지 · 고르면 그 그룹 · '+ 그룹'은 허브")
    func entriesAndPick() async {
        let store = groupScreenStore("group-picker-entries", bootstrap: G2.boot())
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner", count: 5),
                                                 F.row(F.teamB, "소마 연수생", role: "owner", count: 80, pending: 2),
                                                 F.row(F.teamC, "주말 모각코", role: "member", count: 6)]))
        _ = await store.selectGroup(F.teamA)
        #expect(store.showsGroupSwitcher)
        let entries = store.groupPickerEntries
        #expect(entries.map(\.teamID) == [F.teamA, F.teamB, F.teamC])
        #expect(entries.map(\.name) == ["아잉 스터디", "소마 연수생", "주말 모각코"])
        #expect(entries.map(\.isSelected) == [true, false, false])
        #expect(entries.map(\.pendingRequests) == [0, 2, 0])
        #expect(GroupPickerText.addGroup == "+ 그룹")

        await store.pickGroupFromPicker(F.teamC)
        #expect(store.currentTeamID == F.teamC)
        #expect(store.groupPickerEntries.map(\.isSelected) == [false, false, true])

        store.openGroupHubFromPicker()
        #expect(store.isGroupPanelVisible && store.groupState.panelPage == .hub(.find))
    }

    @Test("그룹이 하나여도 같은 목록(그 그룹 ✓ + '+ 그룹') · 0개면 목록 없음(개인 카드) · 켜는 날 전(legacy)도 없음")
    func singleNoneLegacy() async {
        let one = groupScreenStore("group-picker-one", bootstrap: G2.boot())
        defer { groupScreenStopLoops(one) }
        groupScreenSeed(one, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        _ = await one.selectGroup(F.teamA)
        #expect(one.showsGroupSwitcher)
        #expect(one.groupPickerEntries.map(\.isSelected) == [true])

        let none = groupScreenStore("group-picker-none", bootstrap: G2.boot())
        defer { groupScreenStopLoops(none) }
        groupScreenSeed(none, mine: F.mineJSON([]))
        #expect(!none.showsGroupSwitcher)
        #expect(none.groupPickerEntries.isEmpty)

        let legacy = groupScreenStore("group-picker-legacy", bootstrap: G2.boot(mode: "legacy", groupsUI: false, teamChat: false))
        defer { groupScreenStopLoops(legacy) }
        #expect(legacy.groupPickerEntries.isEmpty)
    }

    @Test("칩 줄이 홈에서 사라졌다 — 홈은 칩 줄을 세우지도 높이를 세지도 않고, [대화방] · [설정]은 카드 첫 줄에 있다")
    func chipRowGone() throws {
        let sources = try V0325TooltipTests.strippedSources()
        let menu = try #require(sources["CheckMenuView.swift"])
        let screens = try #require(sources["CheckGroupScreens.swift"])
        #expect(!menu.contains("GroupSwitcherBar"))
        #expect(!menu.contains("switcherChromeHeight"))
        #expect(!screens.contains("struct GroupSwitcherBar"))
        // 맥 셋째 판 §4-3-3 1: ▾ 옆 빨간 수(다른 그룹 가입 요청)를 맨 끝 인자로 더했다.
        #expect(menu.contains("GroupNamePickerButton(name: store.teamName, isOpen: $groupPickerOpen, photoURL: GroupPhoto.url(path: store.selectedGroup?.photoPath),"))
        #expect(menu.contains("badge: store.groupPickerBadge)"))
        #expect(menu.contains("GroupCardHeaderButtons(store: store)"))
    }
}

@Suite("그룹 고르기 — 홈 전후 렌더", .serialized)
@MainActor
struct GroupPickerHomeRenderTests {
    @Test("렌더 — 작은 그룹 · 큰 그룹(소마) 홈 + 이름 ▾ 펼친 그림 · 전 그림(칩 줄 있던 커밋에서 구운 ui5-<small|big>-before.png)이 있으면 전 · 후 한 장")
    func renderHome() throws {
        let now = Date()
        let small = groupPickerScenarioStore("group-picker-home-small", now: now, big: false)
        defer { groupScreenStopLoops(small) }
        let big = groupPickerScenarioStore("group-picker-home-big", now: now, big: true)
        defer { groupScreenStopLoops(big) }
        let smallAfter = try #require(CheckRenderSettle.bitmap(OpenHomeForRender(store: small).fixedSize(), scale: 2))
        let bigAfter = try #require(CheckRenderSettle.bitmap(OpenHomeForRender(store: big).fixedSize(), scale: 2))
        let open = try #require(CheckRenderSettle.bitmap(OpenHomeForRender(store: small, pickerOpen: true).fixedSize(), scale: 2))
        #expect(CGFloat(bigAfter.pixelsHigh) / 2 <= 700)
        // 펼쳐도 창 높이는 그대로다(목록은 카드 위에 겹친다).
        #expect(open.pixelsHigh == smallAfter.pixelsHigh)
        guard let out = ProcessInfo.processInfo.environment["CHECK_GROUP_RENDER_DIR"] else { return }
        let dir = URL(fileURLWithPath: out, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try #require(open.representation(using: .png, properties: [:])).write(to: dir.appendingPathComponent("ui5-small-after-open.png"))
        func load(_ name: String) -> NSBitmapImageRep? {
            NSImage(contentsOf: dir.appendingPathComponent(name)).flatMap { NSBitmapImageRep(data: $0.tiffRepresentation ?? Data()) }
        }
        guard let smallBefore = load("ui5-small-before.png"), let bigBefore = load("ui5-big-before.png") else { return }
        func column(_ title: String, _ rep: NSBitmapImageRep) -> some View {
            let image = NSImage(cgImage: rep.cgImage!, size: NSSize(width: rep.pixelsWide / 2, height: rep.pixelsHigh / 2))
            return VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                Image(nsImage: image)
            }
        }
        func pt(_ rep: NSBitmapImageRep) -> Int { rep.pixelsHigh / 2 }
        let sheet = VStack(alignment: .leading, spacing: 28) {
            HStack(alignment: .top, spacing: 24) {
                column("작은 그룹 · 전 — 위에 칩 줄 \(pt(smallBefore))pt", smallBefore)
                column("작은 그룹 · 후 — \(pt(smallAfter))pt", smallAfter)
                column("후 — 그룹 이름 ▾ 누름", open)
            }
            HStack(alignment: .top, spacing: 24) {
                column("큰 그룹(소마) · 전 — \(pt(bigBefore))pt", bigBefore)
                column("큰 그룹(소마) · 후 — \(pt(bigAfter))pt", bigAfter)
            }
        }
        .padding(20)
        .background(Color(nsColor: NSColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1)))
        let composed = try #require(CheckRenderSettle.bitmap(sheet.fixedSize(), scale: 2))
        try #require(composed.representation(using: .png, properties: [:]))
            .write(to: dir.appendingPathComponent("ui5-group-picker-before-after.png"))
        print("PICKER-HEIGHT small \(pt(smallBefore))→\(pt(smallAfter)) big \(pt(bigBefore))→\(pt(bigAfter))")
    }
}
