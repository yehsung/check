import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 M4(맥 화면 1) — 그룹 화면 렌더. 새 화면마다 굳은 PNG 한 장(CHECK_GROUP_RENDER_DIR 가 있으면 ui1-*.png 로 쓴다 —
// 대표에게 보일 그림, 창은 안 띄운다) + 팝오버 높이 700pt 상한 + 켜는 날 전(legacy) 그림이 그룹 상태와 무관하게 같은지.
// 판정 · 흐름 시험과 픽스처는 GroupScreensTests.swift.

/// 두 파일(판정 · 렌더)이 같이 쓰는 이름을 짧게.
private typealias F = GroupScreensFixture
@MainActor private func screenStore(_ host: String, bootstrap: AppBootstrap? = GroupScreensFixture.bootstrap(), function: String = #function,
                         handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    groupScreenStore(host, bootstrap: bootstrap, function: function, handler: handler)
}
@MainActor private func seed(_ store: WorkTimerStore, mine: String, board: String? = nil) { groupScreenSeed(store, mine: mine, board: board) }
@MainActor private func stopLoops(_ store: WorkTimerStore) { groupScreenStopLoops(store) }

// MARK: - 렌더 도구

private enum GroupRenderError: Error { case failed }

/// 굳은 그림(CheckRenderSettle) 한 장. CHECK_GROUP_RENDER_DIR 가 있으면 `ui1-<name>.png` 로 쓴다(대표에게 보일 그림).
@MainActor
@discardableResult
private func renderGroupShot(_ name: String, _ view: some View) throws -> NSBitmapImageRep {
    guard let bitmap = CheckRenderSettle.bitmap(view.fixedSize(), scale: 2) else { throw GroupRenderError.failed }
    if let dir = ProcessInfo.processInfo.environment["CHECK_GROUP_RENDER_DIR"] {
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw GroupRenderError.failed }
        try png.write(to: url.appendingPathComponent("ui1-\(name).png"))
    }
    return bitmap
}

/// 팝오버 밖에서 패널 한 장을 통째로 그린다(스크롤 없이 — 화면 전체를 보이려고). 팝오버와 같은 바탕 · 폭.
@MainActor
private func standalonePanel(_ store: WorkTimerStore) -> some View {
    GroupPanel(store: store, showsFullContentForPreview: true, onBack: {})
        .environment(\.groupPlainFieldPreview, true)
        .frame(width: CheckMenuView.contentColumnWidth)
        .padding(12)
        .background(CheckTheme.background)
        .foregroundStyle(CheckTheme.primaryText)
        .appUserAvatarCharacters(from: store)
}

private func pointHeight(_ bitmap: NSBitmapImageRep) -> CGFloat { CGFloat(bitmap.pixelsHigh) / 2 }
private func pointWidth(_ bitmap: NSBitmapImageRep) -> CGFloat { CGFloat(bitmap.pixelsWide) / 2 }

@Suite(.serialized)
@MainActor
struct GroupScreensRenderTests {
    // MARK: - 문(켜는 날 전엔 아무것도 안 선다)

    @Test("legacy 홈 그림 — 그룹 상태가 남아 있어도(되돌리기 직후) 문이 닫히면 지금 그림과 같다")
    func legacyHomePixelsIgnoreGroupState() throws {
        func legacyHome(_ injectGroupState: Bool, host: String) -> WorkTimerStore {
            let store = screenStore(host, bootstrap: nil)
            store.currentTeamID = F.teamA
            store.teamName = "아잉팀"
            store.teamMembers = [
                TeamMemberStatus(id: F.me, name: "예성", status: .offWork, updatedAt: nil, currentSessionStartedAt: nil,
                                 weeklyDurationSeconds: 7_200),
                TeamMemberStatus(id: F.minji, name: "민지", status: .offWork, updatedAt: nil, currentSessionStartedAt: nil,
                                 weeklyDurationSeconds: 3_600),
            ]
            if injectGroupState {
                store.groupState.list = F.decode(GroupList.self, F.mineJSON([F.row(F.teamA, "아잉팀", role: "member")]))
                store.groupState.board = F.decode(GroupBoard.self, F.studyBoard(now: Date(), myRole: "member"))
                store.openGroupPanel(.settings)
            }
            return store
        }
        let plain = legacyHome(false, host: "group-screens-legacy-plain")
        let stale = legacyHome(true, host: "group-screens-legacy-stale")
        defer { stopLoops(plain); stopLoops(stale) }
        let a = try renderGroupShot("legacy-home", CheckMenuView(store: plain))
        let b = try #require(CheckRenderSettle.bitmap(CheckMenuView(store: stale).fixedSize(), scale: 2))
        let cgA = try #require(a.cgImage)
        let cgB = try #require(b.cgImage)
        let diff = try #require(CheckRenderDiff(cgA, cgB))
        #expect(diff.looksSame, "legacy 홈이 그룹 상태 때문에 달라졌다: \(diff)")
    }

    // MARK: - 개인 홈(GR-02)

    @Test("렌더 — 개인 홈(헤더 카드 · 근무 단추 + 그룹 찾기/코드/만들기 + 기다리는 요청), 목표 줄 없음")
    func renderPersonalHome() throws {
        let store = screenStore("group-screens-render-personal")
        defer { stopLoops(store) }
        seed(store, mine: F.mineJSON([], requestsOut: F.waitingOut))
        let shot = try renderGroupShot("personal-home", CheckMenuView(store: store))
        #expect(pointWidth(shot) == CheckMenuView.mainWindowWidth, "개인 홈에 오른쪽 레일이 없다(메인 화면이 아니다)")
        #expect(pointHeight(shot) <= 700)
    }

    @Test("렌더 — 그룹 홈(그룹장): 고르기 칩 · 요청 배지 · 근무 비공개 · 연결 끊김 줄 · 목표 연필")
    func renderGroupHomeOwner() throws {
        let now = Date()
        let store = screenStore("group-screens-render-home-owner")
        defer { stopLoops(store) }
        store.displayNow = now
        store.startedAt = now.addingTimeInterval(-3_900)   // 보드의 내 줄(근무 중)과 헤더가 같은 말을 하게
        store.snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: 3_900)
        seed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner", code: "AING2026", pending: 2),
                                     F.row(F.teamB, "소마 연수생", role: "member", visibility: "private", join: "approval",
                                           admin: true, count: 79, goal: 60)]),
             board: F.studyBoard(now: now, myRole: "owner"))
        #expect(store.showsGroupSwitcher)
        let shot = try renderGroupShot("home-owner", CheckMenuView(store: store, previewClipsOverflowList: true))
        #expect(pointHeight(shot) <= 700)
    }

    @Test("렌더 — 그룹 홈(그룹원): 연필 없음(PR-04) · 높이는 그룹장 홈과 같다")
    func renderGroupHomeMember() throws {
        let now = Date()
        func home(_ role: String, _ host: String) -> WorkTimerStore {
            let store = screenStore(host)
            store.displayNow = now
            seed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: role), F.row(F.teamB, "소마 연수생", role: "member")]),
                 board: F.studyBoard(now: now, myRole: role))
            return store
        }
        let member = home("member", "group-screens-render-home-member")
        let deputy = home("deputy", "group-screens-render-home-deputy")
        defer { stopLoops(member); stopLoops(deputy) }
        let a = try renderGroupShot("home-member", CheckMenuView(store: member, previewClipsOverflowList: true))
        let b = try #require(CheckRenderSettle.bitmap(CheckMenuView(store: deputy, previewClipsOverflowList: true).fixedSize(), scale: 2))
        #expect(pointHeight(a) == pointHeight(b), "연필이 빠지며 헤더 높이가 바뀌었다")
        #expect(pointHeight(a) <= 700)
    }

    @Test("렌더 — 그룹 화면(찾기 · 코드 · 만들기 · 만들었어요 · 들어왔어요) 팝오버 안 + 통째")
    func renderHubPages() throws {
        let store = screenStore("group-screens-render-hub")
        defer { stopLoops(store) }
        seed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner", code: "AING2026", pending: 2),
                                      F.row("e0000000-0000-0000-0000-00000000000e", "주말 개발 모임", role: "member", count: 23, goal: 15)],
                                     requestsOut: F.waitingOut))
        store.groupState.publicGroups = F.decode(PublicGroupPage.self, F.publicJSON).items ?? []
        store.groupState.publicLoaded = true
        store.isGroupPanelVisible = true

        store.groupState.panelPage = .hub(.find)
        store.groupState.findDraft = "스터디"
        let inPopover = try renderGroupShot("hub-find-popover", CheckMenuView(store: store, previewClipsOverflowList: true,
                                                                              previewPlainTextEditors: true))
        #expect(pointHeight(inPopover) <= 700)
        try renderGroupShot("hub-find", standalonePanel(store))

        store.groupState.panelPage = .hub(.code)
        store.groupState.codeDraft = "https://aing-check.vercel.app/g/DAWN0001"
        store.groupState.invitePreview = GroupInvitePreview(code: "DAWN0001", status: .ok, name: "새벽 러너스", memberCount: 12,
                                                            weeklyGoalHours: 30, joinPolicy: .approval, visibility: .public)
        try renderGroupShot("hub-code", standalonePanel(store))

        store.groupState.panelPage = .hub(.create)
        store.groupState.createName = "밤샘 모각코"
        store.groupState.createGoalHours = 25
        store.groupState.createNeedsApproval = true
        try renderGroupShot("hub-create", standalonePanel(store))

        store.createdTeamCode = "AING2026"
        try renderGroupShot("hub-created", standalonePanel(store))
        store.createdTeamCode = nil

        store.groupState.joinedGroupID = "e0000000-0000-0000-0000-00000000000e"
        try renderGroupShot("hub-joined", standalonePanel(store))
    }

    @Test("렌더 — 개인의 그룹 화면(내 그룹 없음 · 만들 자격 없음)")
    func renderHubForPersonalWithoutRight() throws {
        let store = screenStore("group-screens-render-hub-personal", bootstrap: F.bootstrap(canCreate: false))
        defer { stopLoops(store) }
        seed(store, mine: F.mineJSON([]))
        store.isGroupPanelVisible = true
        store.groupState.panelPage = .hub(.create)
        try renderGroupShot("hub-create-blocked", standalonePanel(store))
        let home = try renderGroupShot("personal-home-no-create", CheckMenuView(store: store))
        #expect(pointHeight(home) <= 700)
    }

    @Test("렌더 — 그룹 설정(그룹장: 내 설정 · 초대 · 받은 요청 · 관리 · 그룹원 펼침 · 해산 묻기) · (그룹원) · 팝오버 안")
    func renderSettingsPages() throws {
        let now = Date()
        let owner = screenStore("group-screens-render-settings-owner", bootstrap: F.bootstrap(teamChat: true))
        defer { stopLoops(owner) }
        seed(owner, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner", code: "AING2026", pending: 2)]),
             board: F.studyBoard(now: now, myRole: "owner"))
        owner.groupState.joinRequests[F.teamA] = F.decode(GroupJoinRequestList.self, F.requestsJSON).items
        owner.isGroupPanelVisible = true
        owner.groupState.panelPage = .settings
        owner.groupState.renameDraft = "아잉 스터디"
        // 셋째 판 4-4-3 ③ — 관리 · 그룹원 칸은 접은 칸이라 펼쳐 놓고 그린다(펼친 사람 줄 · 내보내기 묻기가 보이게).
        owner.groupState.openSettingsFolds = Set(GroupSettingsFold.allCases)
        owner.groupState.expandedMemberID = F.seoyeon
        try renderGroupShot("settings-owner", standalonePanel(owner))
        let inPopover = try renderGroupShot("settings-owner-popover", CheckMenuView(store: owner, previewClipsOverflowList: true,
                                                                                  previewPlainTextEditors: true))
        #expect(pointHeight(inPopover) <= 700)
        owner.groupState.pendingConfirm = .kick(userID: F.seoyeon)
        try renderGroupShot("settings-owner-kick-confirm", standalonePanel(owner))
        owner.groupState.expandedMemberID = nil
        owner.groupState.pendingConfirm = .disband
        owner.groupState.screenResult = .refused(.ownerMustTransfer, message: "그룹장을 다른 사람에게 넘긴 뒤에 나갈 수 있어요")
        try renderGroupShot("settings-owner-disband-confirm", standalonePanel(owner))

        let member = screenStore("group-screens-render-settings-member")
        defer { stopLoops(member) }
        seed(member, mine: F.mineJSON([F.row(F.teamB, "소마 연수생", role: "member", visibility: "private", join: "approval",
                                             admin: true, count: 79, goal: 60)]))
        member.isGroupPanelVisible = true
        member.groupState.panelPage = .settings
        try renderGroupShot("settings-member", standalonePanel(member))
    }
}
