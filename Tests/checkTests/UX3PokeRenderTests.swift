import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 맥 셋째 판 갈래 b · B2 (2026-12-12 · 대표 결재 #d_UMZl7FceLmbN — 인계 §4-4-6 · decl-10 · decl-08).
//
// ① 콕 목록 맨 위 '그룹 대화방' 묶음은 머리 꺾쇠로 접고 편다(접어도 안 읽은 수 빨간 점 · 접은 채 기억).
// ② 홈 '● N명 근무중 ›' → [근무중] 칸 + '<그룹> ✕' 칩이 켜진 채 열린다(그 그룹 근무 중인 사람만 · ✕ 로 풀기).
// ③ 받은 메시지 띠를 없애고 보낸 사람 줄 메시지 단추의 파란 점만(사람 줄 둘째 줄 미리 보기도 없음).
// ④ 집중 모드를 켜 둔 동안 레일 [콕 / 메시지] 왼쪽 위 작은 달 · 말풍선 '집중 모드 1단 · 15:40까지'.
// ⑤ 알림을 꺼 둔 그룹 대화방 — '이 방 알림을 꺼 두었어요 [켜기]'.
// ⑥ 대화 아래 30일 안내 줄 · 글자 수를 뺐다(30일 안내 → 대화방 이름 말풍선 · 글자 수 → 180자 넘으면). 1:1 작성기도 같은 규칙.
// decl-08 사람 프로필 카드 — '● 근무 중'만 · '기준' 줄 없음(타일 말풍선) · 순위 '1위 · 3명'(PersonProfileCardTests 에 렌더).
//
// 렌더는 `UX3_SHOTS_DIR` 가 있을 때만 PNG 를 `<screen-id>-<상태>-dark.png` / `-light.png` 로 쓴다.

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture

@MainActor
private enum UX3P {
    static let schemes: [(name: String, scheme: ColorScheme, appearance: NSAppearance.Name)] = [
        ("dark", .dark, .darkAqua), ("light", .light, .aqua),
    ]
    static let otherGroupPerson = "00000000-0000-0000-0000-0000000000c9"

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

    static func muted(_ row: String) -> String {
        row.replacingOccurrences(of: #""chat_muted":false"#, with: #""chat_muted":true"#)
    }

    /// 아잉 스터디(내가 그룹장 · 대화방 안 읽은 2) + 새벽 러너스(알림 끔 · 안 읽은 14). 콕 명부: 민지 · 하늘(근무) · 준호(쉼) · 다른 그룹 도윤(근무).
    static func pokeStore(_ label: String, function: String = #function) -> WorkTimerStore {
        let now = Date()
        let store = groupScreenStore("ux3p-\(label)", bootstrap: G2.boot(), function: function)
        groupScreenSeed(store, mine: F.mineJSON([
            F.row(F.teamA, "아잉 스터디", role: "owner", count: 5),
            muted(F.row(F.teamB, "새벽 러너스", role: "member", count: 12)),
        ]), board: F.studyBoard(now: now, myRole: "owner"))
        store.groupChat.unread[F.teamA] = 2
        store.groupChat.unread[F.teamB] = 14
        store.pokeDirectory = [
            PokeDirectoryEntry(userID: F.minji, name: "민지", avatarURL: nil, isWorking: true),
            PokeDirectoryEntry(userID: F.haneul, name: "하늘", avatarURL: nil, isWorking: true),
            PokeDirectoryEntry(userID: F.junho, name: "준호", avatarURL: nil, isWorking: false),
            PokeDirectoryEntry(userID: otherGroupPerson, name: "도윤", avatarURL: nil, isWorking: true),
        ]
        store.pokeDirectoryTeamIDs = [F.minji: [F.teamA], F.haneul: [F.teamA], F.junho: [F.teamA], otherGroupPerson: [F.teamB]]
        store.pokeDirectoryLoaded = true
        store.isMenuPresented = true
        store.displayNow = now
        // 시안처럼 나도 근무 중(찌르기 단추가 켜진 그림 · 비근무 안내 줄 없음).
        store.startedAt = now.addingTimeInterval(-3_900)
        store.snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: 3_900)
        return store
    }

    static func unread(from peer: String) -> MessageUnreadSummarySnapshot {
        MessageUnreadSummarySnapshot(serial: 1, summary: MessageUnreadSummary(
            total: 1, peers: [MessageUnreadPeer(peerUserID: peer, count: 1, lastMessageAt: nil)]))
    }
}

/// 렌더 때 팝오버가 열려 있다고 둔다(시계 · 대화방 묶음 시각).
private struct UX3OpenPopover: View {
    let store: WorkTimerStore
    var body: some View {
        let _ = (store.isMenuPresented = true)
        CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true,
                      characterDefaults: V0317ShopTests.isolatedDefaults("ux3p-render"))
    }
}

@Suite("셋째 판 b · B2 콕 — 대화방 접기 · 홈 칩 → 근무중 + 그룹 칩 · 받은 메시지 띠 없음 · 레일 달", .serialized)
@MainActor
struct UX3PokeRenderTests {

    // 없으면: 접어도 머리 아래 줄이 남거나, 접은 머리에 알림 끈 방의 수(14)까지 빨갛게 세는 결함이 초록.
    @Test("① 접기 — 높이는 머리 한 줄 · 빨간 수는 알림 켠 방만 · 접은 채 기억(다시 만든 스토어도 접힘)")
    func roomsCollapse() throws {
        let rows = [
            GroupChatRoomRow(teamID: "a", name: "아잉 스터디", memberCount: 5, lastLine: nil, lastAt: nil, unread: 2, muted: false,
                             callsMe: false, photoURL: nil),
            GroupChatRoomRow(teamID: "b", name: "새벽 러너스", memberCount: 12, lastLine: nil, lastAt: nil, unread: 14, muted: true,
                             callsMe: false, photoURL: nil),
        ]
        #expect(GroupChatRoomsLayout.height(rowCount: 2, collapsed: true) == GroupChatRoomsLayout.headerHeight)
        #expect(GroupChatRoomsLayout.height(rowCount: 2) > GroupChatRoomsLayout.height(rowCount: 2, collapsed: true))
        #expect(GroupChatRoomsLayout.height(rowCount: 0, collapsed: true) == 0)
        #expect(GroupChatRoomsLayout.collapsedUnread(rows) == 2, "알림 끈 방의 안 읽은 수까지 셌다")

        let store = UX3P.pokeStore("collapse")
        defer { groupScreenStopLoops(store) }
        #expect(!store.pokeGroupRoomsCollapsed)
        store.togglePokeGroupRoomsCollapsed()
        #expect(store.pokeGroupRoomsCollapsed && store.defaults.bool(forKey: WorkTimerStore.pokeGroupRoomsCollapsedKey))
        let again = WorkTimerStore(service: store.service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                                   defaults: store.defaults, tokenUsage: groupScreenTokenStore("ux3p-collapse-again"))
        defer { groupScreenStopLoops(again) }
        #expect(again.pokeGroupRoomsCollapsed, "접은 것을 기억하지 못했다")

        // 펼친 그림이 접은 그림보다 사람 줄을 덜 보인다(높이는 같은 상한 안 — 사람 줄 예산이 늘어난다).
        store.isPokePanelVisible = true
        let collapsed = try UX3P.shoot("poke", "rooms-collapsed") { UX3OpenPopover(store: store) }
        store.togglePokeGroupRoomsCollapsed()
        let expanded = try #require(UX3P.bitmap(UX3OpenPopover(store: store), scheme: .dark, appearance: .darkAqua))
        #expect(expanded.pixelsHigh >= collapsed.pixelsHigh)
        #expect(CGFloat(expanded.pixelsHigh) / 2 <= 700 && CGFloat(collapsed.pixelsHigh) / 2 <= 700)
    }

    // 없으면: 홈 칩이 그냥 글자로 남거나, 칩이 다른 그룹 근무자까지 보이거나, 레일로 다시 열어도 칩이 남는 결함이 초록.
    @Test("② 홈 칩 → [근무중] + '아잉 스터디 ✕' · 그 그룹 근무자만 · ✕ 로 풀기 · 레일로 열면 칩 없음 · ‹ 는 홈")
    func homeChipOpensScopedWorking() throws {
        let store = UX3P.pokeStore("home")
        defer { groupScreenStopLoops(store) }
        store.togglePokeGroupRoomsCollapsed()
        store.messageUnreadSummary = UX3P.unread(from: F.minji)
        #expect(store.unreadMessagePeerIDs == [F.minji])

        // 홈 그림 — 칩이 단추이고 끝에 '›'.
        let home = try UX3P.shoot("poke", "home-chip") { UX3OpenPopover(store: store) }
        #expect(!store.isPokePanelVisible)
        let menu = try UX3P.source("CheckMenuView.swift")
        #expect(menu.contains("action: { store.openPokePanelFromHome() }"), "홈 칩이 콕 목록으로 가는 문이 아니다")

        store.openPokePanelFromHome()
        #expect(store.isPokePanelVisible && store.pokePresenceFilter == .working)
        #expect(store.pokeGroupScope == PokeGroupScope(teamID: F.teamA, name: "아잉 스터디"))
        let members = try #require(store.pokeGroupScopeMemberIDs)
        let shown = PokeDirectoryNarrowing.apply(store.visiblePokeDirectory, query: "", presence: store.pokePresenceFilter, members: members)
        #expect(shown.rows.map(\.name) == ["민지", "하늘"], "그 그룹 근무 중인 사람만이 아니다: \(shown.rows.map(\.name))")
        #expect(shown.isNarrowed)
        // 칩만(전체 칸) — 거르는 중이 아니다(자리를 붙들 높이는 칩 안 사람으로 잰다) · 그 그룹에 아무도 없으면 그 말.
        #expect(!PokeDirectoryNarrowing.apply(store.visiblePokeDirectory, query: "", presence: .all, members: members).isNarrowed)
        #expect(PokeDirectoryNarrowing.apply(store.visiblePokeDirectory, query: "", presence: .all, members: []).emptyText
                == PokePresenceFilterText.noneInGroup)
        let scoped = try UX3P.shoot("poke3-fix-home", "home-entry") { UX3OpenPopover(store: store) }
        _ = home
        #expect(CGFloat(scoped.pixelsHigh) / 2 <= 700, "칩 줄이 팝오버를 700pt 위로 밀었다")

        // ✕ — 그룹만 풀린다(고른 근무 칸은 그대로).
        store.clearPokeGroupScope()
        #expect(store.pokeGroupScope == nil && store.pokePresenceFilter == .working && store.pokeGroupScopeMemberIDs == nil)
        // 다시 홈 칩 → ‹(뒤로)는 콕을 닫아 홈으로 · 칩도 풀린다.
        store.openPokePanelFromHome()
        store.togglePokePanel()
        #expect(!store.isPokePanelVisible && store.pokeGroupScope == nil)
        // 레일로 열면 칩 없이.
        store.togglePokePanel()
        #expect(store.isPokePanelVisible && store.pokeGroupScope == nil)
        // 칩 폭: '● 12명 근무중 ›' 이 팀 머리 폭 예산(countChipWidth) 안.
        let chip = try #require(UX3P.bitmap(CountChip(count: 12, showsChevron: true), scheme: .dark, appearance: .darkAqua))
        #expect(CGFloat(chip.pixelsWide) / 2 <= TeamHeaderWidthBudget.countChipWidth, "칩 \(CGFloat(chip.pixelsWide) / 2)pt")
    }

    // 없으면: 받은 메시지 띠가 되살아나 사람이 3줄만 보이거나, 점이 보낸 사람 줄에서 빠지는 결함이 초록.
    @Test("③ 받은 메시지 — 목록 위 띠 없음(메시지가 와도 팝오버 높이 그대로) · 보낸 사람 줄 메시지 단추 파란 점")
    func receivedMessageIsDotOnly() throws {
        let store = UX3P.pokeStore("msg")
        defer { groupScreenStopLoops(store) }
        store.isPokePanelVisible = true
        let before = try #require(UX3P.bitmap(UX3OpenPopover(store: store), scheme: .dark, appearance: .darkAqua))
        store.receivedMessages = [ReceivedMessage(id: "m-1", fromName: "민지", body: "회의록 올려 둘게요", createdAt: Date(),
                                                  fromUserID: F.minji)]
        store.messageUnreadSummary = UX3P.unread(from: F.minji)
        #expect(store.unreadMessagePeerIDs == [F.minji])
        let after = try UX3P.shoot("poke3-fix-msg", "rail-entry") { UX3OpenPopover(store: store) }
        #expect(after.pixelsHigh == before.pixelsHigh, "메시지가 오자 목록 위에 무언가 섰다")
        let menu = try UX3P.source("CheckMenuView.swift")
        let panel = try #require(menu.range(of: "private struct PokePanel: View {").map { String(menu[$0.lowerBound...].prefix(30_000)) })
        #expect(!panel.contains("PokeMessageReceiptStrip("), "받은 메시지 띠가 콕 목록에 남았다")
        #expect(!panel.contains("latestMessage"), "콕 목록이 아직 받은 메시지 한 건을 받는다")
        #expect(menu.contains("unread: PokeRowUnreadMark.of("), "보낸 사람 줄의 점이 빠졌다")
    }

    // 없으면: 집중을 켜 두고 잊어도 레일에 아무 표시가 없거나, 말풍선이 긴 설명을 다시 싣는 결함이 초록.
    @Test("④ 레일 달 — 1단 테두리 달 · 2단 찬 달 · 꺼짐 없음 · 말풍선 '집중 모드 1단 · 15:40까지'만 · 연결 경고가 이긴다")
    func railMoon() throws {
        var parts = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        parts.hour = 15; parts.minute = 40
        let until = try #require(Calendar.current.date(from: parts))
        let timed = FocusRailMark(stage: .timed, until: until)
        #expect(FocusRailText.tooltip(timed) == "집중 모드 1단 · 15:40까지")
        #expect(timed.symbol == "moon" && FocusRailMark(stage: .always, until: nil).symbol == "moon.fill")
        #expect(FocusRailText.tooltip(FocusRailMark(stage: .always, until: nil)) == "집중 모드 2단 · 끌 때까지")
        #expect(!FocusRailText.tooltip(timed).contains("찌르기"), "말풍선에 뺀 설명이 남았다")
        #expect(MessageUnreadRailHelp.text(warns: false, hasUnreadMessages: true, focus: timed) == "집중 모드 1단 · 15:40까지")
        #expect(MessageUnreadRailHelp.text(warns: true, hasUnreadMessages: false, focus: timed) == PokeConnectionNotice.iconHelp)
        #expect(MessageUnreadRailHelp.text(warns: false, hasUnreadMessages: false) == MessageUnreadRailHelp.plain)

        let store = UX3P.pokeStore("moon")
        defer { groupScreenStopLoops(store) }
        #expect(store.focusRailMark(now: Date()) == nil, "꺼져 있는데 달이 섰다")
        let off = try #require(UX3P.bitmap(UX3OpenPopover(store: store), scheme: .dark, appearance: .darkAqua))
        let start = until.addingTimeInterval(-3 * 3600)
        store.clock = { start }
        store.displayNow = start
        store.focusMode = true
        store.defaults.set(try JSONEncoder().encode(FocusStageRecord(stage: .timed, until: until)),
                           forKey: WorkTimerStore.focusStageRecordKey(userID: F.me))
        store.focusStageRevision += 1
        #expect(store.focusRailMark(now: start) == timed)
        // 집중 모드 1단 · 홈 · 레일에 마우스(팝오버 윗부분 + 말풍선 — 말풍선은 호버라 렌더에 따로 얹는다).
        let on = try UX3P.shoot("poke3-fix-moon", "rail-moon") {
            UX3OpenPopover(store: store)
                .overlay(alignment: .topTrailing) {
                    CheckTooltipBubble(text: MessageUnreadRailHelp.text(warns: false, hasUnreadMessages: false, focus: timed))
                        .padding(.top, 12 + CheckMenuSideRail.buttonHeight * 2 + 8)
                        .padding(.trailing, 4)
                }
                .frame(height: 190, alignment: .top)
                .clipped()
        }
        #expect(on.pixelsHigh == 380)
        // 달이 있는 그림은 없는 그림과 레일 칸 왼쪽 위가 다르다.
        let onFull = try #require(UX3P.bitmap(UX3OpenPopover(store: store), scheme: .dark, appearance: .darkAqua))
        #expect(onFull.pixelsHigh == off.pixelsHigh, "달이 팝오버 높이를 바꿨다")
        let diff = CheckRenderDiff(try #require(onFull.cgImage), try #require(off.cgImage))
        #expect(diff?.looksDifferent ?? true, "달을 켰는데 그림이 같다")
    }
}

@Suite("셋째 판 b · B2 대화방 · 작성기 둘레 — [켜기] · 30일 안내는 이름 말풍선 · 글자 수 180자 넘으면", .serialized)
@MainActor
struct UX3ChatComposerTests {

    @Test("규칙: 글자 수는 180자를 넘을 때만(181~) · 상한 200 그대로")
    func counterRule() {
        #expect(!ChatComposerCounter.shows(length: 0) && !ChatComposerCounter.shows(length: 12) && !ChatComposerCounter.shows(length: 180))
        #expect(ChatComposerCounter.shows(length: 181) && ChatComposerCounter.shows(length: 201))
        #expect(GroupChatRules.maxLength == 200 && MessageBody.maxLength == 200)
    }

    // 없으면: 대화 아래 안내 줄 · 12/200 이 되살아나거나, 30일 안내가 어디에도 없어지는 결함이 초록.
    @Test("소스: 대화 아래 안내 줄 없음 · 방 이름 말풍선 = 30일 안내 · 1:1 은 이름 말풍선 · 글자 수는 규칙 뒤에만")
    func sourceContract() throws {
        let chat = try UX3P.source("CheckGroupChatView.swift")
        #expect(!chat.contains("Text(GroupChatCopy.footnote)"), "대화 아래 30일 안내 줄이 남았다")
        #expect(chat.contains("if ChatComposerCounter.shows(length: length) {"), "그룹 작성기 글자 수가 늘 선다")
        #expect(chat.contains("store.unmuteSelectedGroupChat()"), "[켜기]가 없다")
        let screens = try UX3P.source("CheckGroupScreens.swift")
        #expect(screens.contains("if case .chat = store.groupState.panelPage { return GroupChatCopy.footnote }"))
        #expect(screens.contains(".checkTooltip(titleHelp)"))
        let message = try UX3P.source("CheckMessageView.swift")
        #expect(!message.contains("Text(store.messageExpiryNoticeNow)"), "1:1 작성기 아래 규칙 줄이 남았다")
        #expect(message.contains(".checkTooltip(hasPeer ? store.messageExpiryNoticeNow : \"\")"))
        #expect(message.contains("if ChatComposerCounter.shows(length: length) {"), "1:1 작성기 글자 수가 늘 선다")
    }

    // 없으면: [켜기]가 그룹 알림까지 건드리지 않아 '그룹 알림 끔'인 방은 눌러도 그대로 꺼져 있는 결함이 초록.
    @Test("[켜기] — 대화방 알림 끔은 chat_muted:false · 그룹 알림 끔은 notify_muted:false 를 같은 설정 문으로 보낸다")
    func unmuteSendsPatch() async throws {
        let store = groupScreenStore("ux3p-unmute", bootstrap: G2.boot()) { call, _ in
            guard call.rpc == "team_set_my_prefs" else { return nil }
            return .init(body: #"{"status":"ok","prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true}}"#)
        }
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([UX3P.muted(F.row(F.teamA, "아잉 스터디", role: "owner", count: 5))]))
        #expect(store.selectedGroupChatMuted)
        let result = await store.unmuteSelectedGroupChat()
        #expect(result == .done)
        let sent = GroupStoreStubProtocol.calls(host: "ux3p-unmute").filter { $0.rpc == "team_set_my_prefs" }
        let patch = sent.first?.json["p_patch"] as? [String: Any]
        #expect(sent.count == 1 && patch?["chat_muted"] as? Bool == false && patch?["notify_muted"] == nil,
                "보낸 것: \(sent.map(\.body))")
        #expect(!store.selectedGroupChatMuted, "[켜기] 뒤에도 꺼져 있다")
    }

    @Test("poke3-fix-chat: 알림 끈 그룹 대화방 — '이 방 알림을 꺼 두었어요 [켜기]' · 안내 줄 · 글자 수 없음 · 180자 넘으면 글자 수")
    func renderMutedRoom() throws {
        let store = groupScreenStore("ux3p-chat", bootstrap: G2.boot())
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([UX3P.muted(F.row(F.teamA, "아잉 스터디", role: "owner", count: 5))]),
                        board: F.studyBoard(now: Date(), myRole: "owner"))
        store.isGroupPanelVisible = true
        store.groupState.panelPage = .chat
        store.groupChat.teamID = F.teamA
        store.groupChat.messages = F.decode(GroupChatPage.self, G2.page(G2.roomItems)).items!
        store.groupChat.loaded = true
        store.groupChat.draft = "점심 먹고 다시 올게요"
        #expect(store.selectedGroupChatMuted)
        let short = try UX3P.shoot("poke3-fix-chat", "muted-room") { UX3OpenPopover(store: store) }
        store.groupChat.draft = String(repeating: "가", count: 185)
        let long = try #require(UX3P.bitmap(UX3OpenPopover(store: store), scheme: .dark, appearance: .darkAqua))
        #expect(long.pixelsHigh == short.pixelsHigh, "글자 수가 서면서 작성기 높이가 바뀌었다")
        UX3P.save(long, "poke3-fix-chat-over180-dark.png")
        #expect(CGFloat(short.pixelsHigh) / 2 <= 700)
    }
}
