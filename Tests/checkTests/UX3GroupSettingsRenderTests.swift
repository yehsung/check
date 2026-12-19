import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 맥 셋째 판 갈래 b · E1 (2026-12-12 · 대표 결재 #d_UMZl7FceLmbN — 인계 §4-4-3 · decl-13).
//
// 그룹 설정(그룹장)
// ① 내 설정 스위치 넷은 이름만 — 설명은 이름 말풍선 안으로.
// ② 초대 칸은 코드 상자 + [링크 복사][새 코드로 바꾸기] 한 줄(주소 글 줄 없음).
// ③ 그룹 관리 · 막은 게임 · 그룹원은 순서 그대로 '제목 · 개수 · ⌄' 한 줄로 접어 두고, 누르면 그 자리에서 펼친다.
// ④ 나가기는 단추 둘만 — 그룹장 안내 두 줄은 [그룹 나가기] 확인 창 안으로.
// 그룹 화면(decl-13) — 줄 안 주황 '승인 기다리는 중' 없음(묶음 머리만) · 머리 '내 그룹 2/5'는 다 찼을 때만 '5/5 · 더 들어갈 수 없어요' ·
//   만든 뒤 카드는 제목 '그룹이 만들어졌어요 · 이 코드를 알려 주세요' + 코드 + [링크 복사][확인](주소 글 · 아래 안내 줄 없음).
//
// 렌더는 `UX3_SHOTS_DIR` 가 있을 때만 PNG 를 `<screen-id>-<상태>-dark.png` / `-light.png` 로 쓴다.

private typealias F = GroupScreensFixture

@MainActor
private enum UX3G {
    static let schemes: [(name: String, scheme: ColorScheme, appearance: NSAppearance.Name)] = [
        ("dark", .dark, .darkAqua), ("light", .light, .aqua),
    ]

    static func bitmap(_ view: some View, scheme: ColorScheme, appearance: NSAppearance.Name) -> NSBitmapImageRep? {
        var rep: NSBitmapImageRep?
        NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
            rep = CheckRenderSettle.bitmap(view.environment(\.colorScheme, scheme).fixedSize(), scale: 2)
        }
        return rep
    }

    static func save(_ rep: NSBitmapImageRep, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"], !dir.isEmpty else { return }
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url.appendingPathComponent(name))
    }

    /// 두 모드를 다 그리고(있으면 저장), 두 그림의 크기가 같은지(구성이 같다) 본다.
    @discardableResult
    static func shoot(_ id: String, _ state: String, _ view: () -> some View) throws -> NSBitmapImageRep {
        var reps: [NSBitmapImageRep] = []
        for mode in schemes {
            let rep = try #require(bitmap(view(), scheme: mode.scheme, appearance: mode.appearance), "\(id)-\(state)-\(mode.name) 렌더 실패")
            save(rep, "\(id)-\(state)-\(mode.name).png")
            reps.append(rep)
        }
        #expect(reps[0].pixelsWide == reps[1].pixelsWide && reps[0].pixelsHigh == reps[1].pixelsHigh,
                "\(id)-\(state): 어두운 · 밝은 그림의 크기가 다르다(구성이 갈렸다)")
        return reps[0]
    }

    static func source(_ name: String) throws -> String {
        let url = CheckCoreSourceLayout.macDirectory.appendingPathComponent(name)
        return V0317ShopTests.stripped(try String(contentsOf: url, encoding: .utf8))
    }

    static func height(_ rep: NSBitmapImageRep) -> CGFloat { CGFloat(rep.pixelsHigh) / 2 }

    /// 대화방 · 막은 게임 스위치가 켜진 부트(그룹 다섯까지).
    static func boot() -> AppBootstrap {
        F.decode(AppBootstrap.self, #"{"status":"ok","contract":1,"mode":"group","gate":"off","server_bundle":9,"features":{"groups_ui":true,"person_work":true,"team_chat":true,"team_game_blocks":true},"me":{"can_create_team":true},"limits":{"teams_max":5,"team_member_cap_default":50}}"#)
    }

    static func withBlocks(_ row: String, _ keys: [String]) -> String {
        String(row.dropLast()) + #","game_blocks":[\#(keys.map { "\"\($0)\"" }.joined(separator: ","))]}"#
    }

    /// 시안 그대로 — 아잉 스터디(내가 그룹장 · 코드 AING2026 · 가입 요청 도윤 · 지우 · 오목 · 체스를 막음 · 그룹원 5).
    static func ownerStore(_ label: String, role: String = "owner", function: String = #function) -> WorkTimerStore {
        let now = Date()
        let store = groupScreenStore("ux3g-\(label)", bootstrap: boot(), function: function)
        groupScreenSeed(store, mine: F.mineJSON([
            withBlocks(F.row(F.teamA, "아잉 스터디", role: role, code: "AING2026", pending: 2), [GameBlockKey.gomoku, GameBlockKey.chess]),
        ]), board: F.studyBoard(now: now, myRole: role))
        store.groupState.joinRequests[F.teamA] = F.decode(GroupJoinRequestList.self, F.requestsJSON).items
        store.isGroupPanelVisible = true
        store.groupState.panelPage = .settings
        store.groupState.renameDraft = "아잉 스터디"
        store.displayNow = now
        return store
    }

    /// 팝오버 안(시안 '맨 위' 그림 — 스크롤 맨 위).
    static func popover(_ store: WorkTimerStore) -> some View {
        CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true,
                      characterDefaults: V0317ShopTests.isolatedDefaults("ux3g-render"))
    }

    /// 패널 한 장을 통째로(스크롤 없이 — 시안 '맨 아래까지 내린' 그림의 아래쪽까지 한 장에).
    static func panel(_ store: WorkTimerStore) -> some View {
        GroupPanel(store: store, showsFullContentForPreview: true, onBack: {})
            .environment(\.groupPlainFieldPreview, true)
            .frame(width: CheckMenuView.contentColumnWidth)
            .padding(12)
            .background(CheckTheme.background)
            .foregroundStyle(CheckTheme.primaryText)
            .appUserAvatarCharacters(from: store)
    }
}

@Suite("셋째 판 b · E1 그룹 설정 — 설명 글 걷기 · 세 칸 접기 · 그룹 화면 글", .serialized)
@MainActor
struct UX3GroupSettingsRenderTests {

    // 없으면: 접은 줄에 둘째 판의 회색 요약이 붙거나, '모두 막기'를 0개로 세거나, 다 차지 않았는데 머리에 '2/5'가 서는 결함이 초록.
    @Test("글 — 접은 줄 '제목 · 개수' · 막은 게임 모두 · 다 찼을 때만 '5/5 · 더 들어갈 수 없어요' · 만든 뒤 제목 한 줄 · 그룹장 나가기 안내는 확인 창에만")
    func copy() {
        #expect(GroupScreenCopy.foldTitle("그룹원", count: 5) == "그룹원 5")
        #expect(GroupScreenCopy.foldTitle("그룹 관리", count: nil) == "그룹 관리")
        #expect(GroupScreenCopy.gameBlocksFoldTitle([GameBlockKey.gomoku, GameBlockKey.chess]) == "막은 게임 2")
        #expect(GroupScreenCopy.gameBlocksFoldTitle([]) == "막은 게임")
        #expect(GroupScreenCopy.gameBlocksFoldTitle([GameBlockKey.all]) == "막은 게임 모두")
        // 내린 게임은 세지 않는다 — 칸 안 그룹원 요약과 같은 거르기. 0.4.9 에서 윷놀이 · 줄다리기를 되살려(#d_uplcKyndgOiX)
        // 내린 게임이 없다 — 윷놀이도 센다(내린 키가 다시 생기면 이 줄이 그 키를 빼고 세는지 잰다).
        #expect(MiniGameDuelDoor.hiddenGameBlockKeys.isEmpty)
        #expect(GroupScreenCopy.gameBlocksFoldTitle(MacGameBlocksTakedown.namedBlockKeys([GameBlockKey.yut, GameBlockKey.gomoku]))
                == "막은 게임 2")
        #expect(GroupScreenCopy.groupFullLine(count: 2, max: 5) == nil)
        #expect(GroupScreenCopy.groupFullLine(count: 5, max: 5) == "5/5 · 더 들어갈 수 없어요")
        #expect(GroupScreenCopy.groupFullLine(count: 9, max: nil) == nil)
        #expect(GroupScreenCopy.createdHeadline == "그룹이 만들어졌어요 · 이 코드를 알려 주세요")
        #expect(GroupScreenCopy.confirmNote(.leave, isOwner: true) == GroupScreenCopy.ownerLeaveNote)
        #expect(GroupScreenCopy.confirmNote(.leave, isOwner: false) == nil)
        #expect(GroupScreenCopy.confirmNote(.disband, isOwner: true) == nil)
    }

    // 없으면: 접은 칸이 처음부터 펼쳐져 있거나, 그룹원 칸을 접어도 펼친 사람 줄 · 묻던 줄이 남거나, 화면을 다시 열어도 펼친 채인 결함이 초록.
    @Test("접기 — 처음엔 셋 다 접힘 · 누르면 그 칸만 펼침 · 그룹원 칸을 접으면 펼친 사람 · 묻던 줄도 접힘 · 화면을 다시 열면 다시 접힘")
    func foldState() {
        let store = UX3G.ownerStore("fold-state")
        defer { groupScreenStopLoops(store) }
        #expect(store.groupState.openSettingsFolds.isEmpty)
        store.toggleGroupSettingsFold(.roster)
        #expect(store.groupState.openSettingsFolds == [.roster])
        store.toggleGroupMemberRow(F.seoyeon)
        store.groupState.pendingConfirm = .kick(userID: F.seoyeon)
        store.toggleGroupSettingsFold(.roster)
        #expect(store.groupState.openSettingsFolds.isEmpty)
        #expect(store.groupState.expandedMemberID == nil && store.groupState.pendingConfirm == nil, "접었는데 펼친 사람 · 묻던 줄이 남았다")
        store.toggleGroupSettingsFold(.admin)
        store.toggleGroupSettingsFold(.gameBlocks)
        #expect(store.groupState.openSettingsFolds == [.admin, .gameBlocks])
        store.closeGroupPanel()
        store.openGroupPanel(.settings)
        #expect(store.groupState.openSettingsFolds.isEmpty, "그룹 화면을 다시 열었는데 펼친 채다")
    }

    // 없으면: 스위치 설명 줄 · 주소 글 줄 · 나가기 안내가 화면에 남거나 접은 칸이 머리 줄 없이 그려지는 결함이 초록.
    @Test("소스 — 내 설정은 말풍선 · 주소 글 줄 없음 · 세 칸은 접은 머리 줄 · 나가기 안내는 확인 창 · 그룹 화면 줄 안 기다림 글 끔")
    func sourceContract() throws {
        let screens = try UX3G.source("CheckGroupScreens.swift")
        #expect(screens.contains("detailInTooltip: true"), "내 설정 스위치 설명이 말풍선으로 가지 않았다")
        #expect(screens.contains(".checkTooltip(detail)"))
        #expect(!screens.contains("Text(link)"), "주소 글 줄이 남았다")
        #expect(!screens.contains("Text(GroupScreenCopy.ownerLeaveNote)"), "나가기 안내가 칸에 늘 떠 있다")
        #expect(screens.contains("note: GroupScreenCopy.confirmNote(.leave"), "나가기 안내가 확인 창으로 가지 않았다")
        #expect(screens.contains("fold(.admin, title: \"그룹 관리\")") && screens.contains("fold(.gameBlocks,")
                && screens.contains("fold(.roster,"), "세 칸이 접은 머리 줄로 서지 않는다")
        #expect(!screens.contains("GroupSectionLabel(title: \"그룹원"), "그룹원 칸에 따로 제목 줄이 남았다")
        #expect(screens.contains("showsWaitingLine: false"), "그룹 화면 줄 안 '승인 기다리는 중'이 남았다")
        #expect(!screens.contains("Text(GroupScreenCopy.createdCaption)"), "만든 뒤 카드 아래 안내 줄이 남았다")
        #expect(!screens.contains("GroupScreenCopy.groupCountLine("), "그룹 화면 머리에 '내 그룹 N/5'가 늘 선다")
    }

    // 시안 gset3-fix-top_v3b / gset3-fix-bottom_v3b. 없으면: 접은 칸이 내용을 그리거나 설명 줄로 칸이 길어진 결함이 초록.
    @Test("그룹 설정(그룹장) — 맨 위(팝오버 안) · 맨 아래까지(통째) · 셋 다 펼침 · 나가기 확인 창 · 어두운 · 밝은")
    func settingsShots() throws {
        let store = UX3G.ownerStore("settings")
        defer { groupScreenStopLoops(store) }
        _ = UX3G.bitmap(UX3G.panel(store), scheme: .dark, appearance: .darkAqua)   // 첫 그림은 버린다(ImageRenderer 첫 두 장)

        let top = try UX3G.shoot("group-settings", "top") { UX3G.popover(store) }
        #expect(UX3G.height(top) <= 700, "팝오버가 700pt 를 넘었다 \(UX3G.height(top))")

        let folded = try UX3G.shoot("group-settings", "bottom") { UX3G.panel(store) }

        store.groupState.openSettingsFolds = Set(GroupSettingsFold.allCases)
        store.groupState.expandedMemberID = F.seoyeon
        let open = try UX3G.shoot("group-settings", "open") { UX3G.panel(store) }
        // 펼치면 이름 칸 · 공개/승인/초대 스위치 · 막은 게임 고르기 · 그룹원 다섯 줄이 선다 — 접힌 것보다 한참 길다.
        #expect(UX3G.height(open) > UX3G.height(folded) + 300, "펼쳤는데 내용이 서지 않았다 \(UX3G.height(folded)) → \(UX3G.height(open))")

        store.groupState.openSettingsFolds = []
        store.groupState.expandedMemberID = nil
        store.groupState.pendingConfirm = .leave
        let ownerLeave = try UX3G.shoot("group-settings", "leave-confirm") { UX3G.panel(store) }

        // 그룹원은 안내 줄이 없다 — 같은 확인 창이 그룹장보다 낮다(안내는 그룹장 확인 창에만).
        let member = UX3G.ownerStore("settings-member", role: "member")
        defer { groupScreenStopLoops(member) }
        member.groupState.pendingConfirm = .leave
        let memberLeave = try #require(UX3G.bitmap(UX3G.panel(member), scheme: .dark, appearance: .darkAqua))
        member.groupState.pendingConfirm = nil
        let memberPlain = try UX3G.shoot("group-settings", "member") { UX3G.panel(member) }
        store.groupState.pendingConfirm = nil
        let ownerDelta = UX3G.height(ownerLeave) - UX3G.height(folded)
        let memberDelta = UX3G.height(memberLeave) - UX3G.height(memberPlain)
        #expect(ownerDelta > memberDelta + 10, "그룹장 확인 창에 안내가 없다(그룹장 +\(ownerDelta) · 그룹원 +\(memberDelta))")
    }

    // decl-13. 없으면: 다 차지 않았는데 머리에 '2/5'가 서거나, 줄 안 주황 글 · 만든 뒤 카드 주소 줄이 남는 결함이 초록.
    @Test("그룹 화면 — 찾기(2/5 = 머리 비움) · 다 참(5/5 · 더 들어갈 수 없어요) · 만든 뒤 카드 · 어두운 · 밝은")
    func hubShots() throws {
        let store = groupScreenStore("ux3g-hub", bootstrap: UX3G.boot())
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([
            F.row(F.teamA, "아잉 스터디", role: "owner", code: "AING2026", pending: 2),
            F.row("e0000000-0000-0000-0000-00000000000e", "주말 개발 모임", role: "member", count: 23, goal: 15),
        ], requestsOut: F.waitingOut))
        store.groupState.publicGroups = F.decode(PublicGroupPage.self, F.publicJSON).items ?? []
        store.groupState.publicLoaded = true
        store.isGroupPanelVisible = true
        store.groupState.panelPage = .hub(.find)
        store.groupState.findDraft = "스터디"
        _ = UX3G.bitmap(UX3G.panel(store), scheme: .dark, appearance: .darkAqua)

        let find = try UX3G.shoot("group-hub", "find") { UX3G.popover(store) }
        #expect(UX3G.height(find) <= 700)
        // 기다리는 줄의 높이 — 줄 안 '승인 기다리는 중'이 빠져 묶음 머리 아래 줄이 한 줄 높이다.
        let row = try #require(UX3G.bitmap(
            OutgoingRequestRow(request: store.outgoingJoinRequests[0], showsWaitingLine: false) {}.frame(width: 300),
            scheme: .dark, appearance: .darkAqua))
        let rowWithLine = try #require(UX3G.bitmap(
            OutgoingRequestRow(request: store.outgoingJoinRequests[0]) {}.frame(width: 300), scheme: .dark, appearance: .darkAqua))
        #expect(UX3G.height(row) < UX3G.height(rowWithLine), "줄 안 기다림 글이 빠지지 않았다")

        // 다 찼을 때(5/5)만 머리 오른쪽 글.
        let full = groupScreenStore("ux3g-hub-full", bootstrap: UX3G.boot())
        defer { groupScreenStopLoops(full) }
        groupScreenSeed(full, mine: F.mineJSON((0..<5).map { i in
            F.row("f000000\(i)-0000-0000-0000-00000000000f", ["아잉 스터디", "주말 개발 모임", "새벽 러너스", "코테 스터디", "독서 모임"][i],
                  role: i == 0 ? "owner" : "member", count: 5 + i)
        }))
        full.groupState.publicLoaded = true
        full.isGroupPanelVisible = true
        full.groupState.panelPage = .hub(.find)
        #expect(full.hasReachedGroupLimit)
        try UX3G.shoot("group-hub", "full") { UX3G.panel(full) }

        store.createdTeamCode = "AING2026"
        store.groupState.panelPage = .hub(.create)
        let created = try UX3G.shoot("group-hub", "created") { UX3G.panel(store) }
        store.createdTeamCode = nil
        // 제목 한 줄 · 코드 · 단추 줄만 — 주소 글 · 안내 줄 둘이 빠져 예전(패널 통째 약 315pt)보다 낮다(지금 약 265pt).
        #expect(UX3G.height(created) < 290, "만든 뒤 카드에 빠진 줄이 남았다 \(UX3G.height(created))")
    }
}
