import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 맥 셋째 판 갈래 c · C2 — 홈 그룹 카드(§4-3-3) · 그룹 현황(decl-04) · 내 기록(decl-05) · 🔑 초대 줄(§3 p4).
// `UX3_SHOTS_DIR` 이 있을 때만 PNG(`<screen-id>-<상태>-dark.png` / `-light.png`)를 남긴다. 없으면 그리기만 하고 구성을 단언한다.
// 창은 띄우지 않는다(호스팅 뷰를 화면에 올리지 않고 그 자리에서 굽는다).

private typealias F = GroupScreensFixture
private let c2ShotDir = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"]

@MainActor
private func c2Bitmap(_ view: some View, dark: Bool) -> NSBitmapImageRep? {
    let host = NSHostingView(rootView: AnyView(view.fixedSize()))
    let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    host.appearance = appearance
    host.frame = CGRect(origin: .zero, size: host.fittingSize)
    host.layoutSubtreeIfNeeded()
    let size = host.bounds.size
    guard size.width > 0, size.height > 0,
          let rep = NSBitmapImageRep(
              bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { return nil }
    rep.size = size
    appearance?.performAsCurrentDrawingAppearance { host.cacheDisplay(in: host.bounds, to: rep) }
    return rep
}

/// 두 모드로 굽고 폴더가 있으면 남긴다. 두 장 크기가 같은지(구성이 같은지) 단언하고 높이(pt)를 돌려준다.
@MainActor
@discardableResult
private func c2Shoot(_ name: String, _ view: some View) throws -> CGFloat {
    var sizes: [CGSize] = []
    for dark in [true, false] {
        let rep = try #require(c2Bitmap(view, dark: dark), "\(name) 그림이 안 나왔다")
        sizes.append(rep.size)
        if let dir = c2ShotDir {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name)-\(dark ? "dark" : "light").png")
            try #require(rep.representation(using: .png, properties: [:])).write(to: url)
        }
    }
    #expect(sizes[0] == sizes[1], "\(name): 어두운 · 밝은 그림 크기가 다르다 — 구성이 갈렸다")
    return sizes[0].height
}

/// 팝오버 통째(그룹 모드 홈). 렌더 도우미가 판마다 '닫힘'을 적어 시계가 멈추는 것을 되돌린다.
private struct C2Home: View {
    let store: WorkTimerStore
    var pickerOpen = false

    var body: some View {
        let _ = (store.isMenuPresented = true)
        CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true, previewGroupPickerOpen: pickerOpen)
    }
}

private let c2Now = Date(timeIntervalSince1970: 1_797_660_000)

@MainActor
private func c2GroupStore(_ host: String, mine: String, members: [String], myRole: String, function: String = #function) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: F.bootstrap(teamChat: true), function: function)
    groupScreenSeed(store, mine: mine, board: F.boardJSON(F.teamA, name: "아잉 스터디", goal: 40, myRole: myRole, now: c2Now, members: members))
    store.displayNow = c2Now
    return store
}

private let c2Out = #"[{"request_id":"r-out-1","team_id":"\#(F.teamC)","name":"점심 독서회","created_at":"2026-12-10T12:00:00+00:00"}]"#
private let c2TeamD = "d0000000-0000-0000-0000-00000000000d"

@Suite("UX3 · C2 — 홈 그룹 카드 · 그룹 현황 · 내 기록 · 초대 줄", .serialized)
@MainActor
struct UX3GroupRenderTests {
    // MARK: 가입 결과(한 번) — 판정

    @Test("가입 결과: 지난번 기다림이 내 그룹이 되면 '들어왔어요', 둘 다 아니면 '들어가지 못했어요', 거둔 것은 말하지 않는다 · 한 번")
    func joinOutcomesFromListDiff() async {
        let store = groupScreenStore("ux3-c2-outcome", bootstrap: F.bootstrap())
        defer { groupScreenStopLoops(store) }
        let two = #"[{"request_id":"r1","team_id":"\#(F.teamB)","name":"새벽 러너스"},{"request_id":"r2","team_id":"\#(F.teamC)","name":"점심 독서회"},{"request_id":"r3","team_id":"\#(c2TeamD)","name":"코테 스터디"}]"#
        // 처음 목록 — 적어 두기만(지난 기록이 없으면 결과도 없다).
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner")], requestsOut: two))
        #expect(store.groupJoinOutcomes.isEmpty)
        // 코테 스터디는 내가 거둔다 — 적어 둔 기다림에서 먼저 지운다.
        store.forgetOutgoingJoinRequest(teamID: c2TeamD)
        // 다음 목록: 새벽 러너스는 내 그룹이 됐고, 점심 독서회는 사라졌다(거절 · 끝남), 코테 스터디도 사라졌다(거둠).
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner"),
                                                 F.row(F.teamB, "새벽 러너스", role: "member")]))
        #expect(store.groupJoinOutcomes.map(\.teamID).sorted() == [F.teamB, F.teamC].sorted())
        #expect(store.groupJoinOutcomes.first { $0.teamID == F.teamB }?.joined == true)
        #expect(store.groupJoinOutcomes.first { $0.teamID == F.teamC }?.joined == false)
        // ▾ 목록: 새벽 러너스 줄에 '들어왔어요', 아래 칸에 점심 독서회 '들어가지 못했어요'.
        #expect(store.groupPickerEntries.first { $0.teamID == F.teamB }?.joinedNow == true)
        #expect(store.groupPickerWaitingEntries.map(\.closed) == [true])
        // 앱을 다시 켜도(같은 맥 · 같은 계정) 아직 안 본 결과는 남는다.
        let again = WorkTimerStore(service: store.service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                                   defaults: store.defaults, tokenUsage: store.tokenUsage)
        defer { groupScreenStopLoops(again) }
        again.session = store.session
        again.appBootstrap = store.appBootstrap
        groupScreenSeed(again, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner"),
                                                 F.row(F.teamB, "새벽 러너스", role: "member")]))
        #expect(again.groupJoinOutcomes.count == 2)
        // 목록을 접으면(한 번 보임) 지운다 — 다음 목록에도 다시 나오지 않는다.
        again.acknowledgePickerJoinOutcomes()
        #expect(again.groupJoinOutcomes.isEmpty)
        groupScreenSeed(again, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner"),
                                                 F.row(F.teamB, "새벽 러너스", role: "member")]))
        #expect(again.groupJoinOutcomes.isEmpty)
    }

    // MARK: group-home ⑥ 그룹 이름 ▾ 목록

    @Test("group-home 목록: ▾ 옆 빨간 수 · 다른 그룹 '💬 2 · 요청 2 ›' · '들어왔어요' · '기다리는 중 [거두기]' · 근무 중 수 없음 · 폭 250")
    func groupList() async throws {
        let mine0 = F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner", code: "AING42")],
                               requestsOut: #"[{"request_id":"r0","team_id":"\#(F.teamB)","name":"새벽 러너스"}]"#)
        let store = c2GroupStore("ux3-c2-list", mine: mine0, members: [
            F.boardMember(F.me, "서연", role: "owner", working: false, week: 61_200),
            F.boardMember(F.minji, "민지", role: "member", working: true, since: c2Now.addingTimeInterval(-7_300), today: 7_300, week: 108_000),
            F.boardMember(F.junho, "준호", role: "member", working: true, since: c2Now.addingTimeInterval(-4_000), today: 4_000, week: 26_000, stale: true),
            F.boardMember(F.haneul, "하늘", role: "member", visible: false),
        ], myRole: "owner")
        defer { groupScreenStopLoops(store) }
        // 새벽 러너스 승인 · 코딩 모임(요청 2 · 새 글 2) · 점심 독서회 기다림.
        groupScreenSeed(store, mine: F.mineJSON([
            F.row(F.teamA, "아잉 스터디", role: "owner", code: "AING42"),
            F.row(c2TeamD, "코딩 모임", role: "owner", pending: 2),
            F.row(F.teamB, "새벽 러너스", role: "member"),
        ], requestsOut: c2Out), board: F.boardJSON(F.teamA, name: "아잉 스터디", goal: 40, myRole: "owner", now: c2Now, members: [
            F.boardMember(F.me, "서연", role: "owner", working: false, week: 61_200),
            F.boardMember(F.minji, "민지", role: "member", working: true, since: c2Now.addingTimeInterval(-7_300), today: 7_300, week: 108_000),
            F.boardMember(F.junho, "준호", role: "member", working: true, since: c2Now.addingTimeInterval(-4_000), today: 4_000, week: 26_000, stale: true),
            F.boardMember(F.haneul, "하늘", role: "member", visible: false),
        ]))
        _ = await store.selectGroup(F.teamA)
        store.groupChat.unread[c2TeamD] = 2
        store.displayNow = c2Now

        let entries = store.groupPickerEntries
        #expect(entries.map(\.name) == ["아잉 스터디", "코딩 모임", "새벽 러너스"])
        #expect(entries.map(\.pendingRequests) == [0, 2, 0])
        #expect(entries.map(\.chatUnread) == [0, 2, 0])
        #expect(entries.map(\.joinedNow) == [false, false, true])
        #expect(store.groupPickerWaitingEntries.map(\.name) == ["점심 독서회"])
        #expect(store.groupPickerWaitingEntries.map(\.closed) == [false])
        #expect(store.groupPickerBadge == 2)
        #expect(GroupPickerLayout.width == 250)
        #expect(GroupPickerText.requests(2) == "요청 2 ›")
        #expect(GroupJoinOutcomeText.waiting == "기다리는 중" && GroupJoinOutcomeText.cancel == "거두기")

        try c2Shoot("group-home-list", C2Home(store: store, pickerOpen: true))
        // 목록만(줄 · 글 대조용).
        try c2Shoot("group-home-list-only", GroupPickerList(entries: entries, waiting: store.groupPickerWaitingEntries,
                                                            onPick: { _ in }, onAdd: {}, onOpenRequests: { _ in },
                                                            onCancelRequest: { _ in }).padding(8).background(CheckTheme.background))
    }

    @Test("group-home 목록: '요청 N ›'은 그 그룹을 고르고 그 그룹 설정을 연다")
    func requestsOpenThatGroupSettings() async {
        let store = groupScreenStore("ux3-c2-requests", bootstrap: F.bootstrap())
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner"),
                                                 F.row(c2TeamD, "코딩 모임", role: "owner", pending: 2)]))
        _ = await store.selectGroup(F.teamA)
        await store.openGroupRequestsFromPicker(c2TeamD)
        #expect(store.currentTeamID == c2TeamD)
        #expect(store.isGroupPanelVisible && store.groupState.panelPage == .settings)
    }

    // MARK: group-home ⑥ 나 혼자인 그룹 · 🔑 초대 줄(p4)

    @Test("group-home 혼자: 내 줄 아래 '아직 나 혼자예요 [링크 복사]' 한 줄 · 둘 이상이면 없음 · 🔑 줄은 [링크 복사] 큰 단추 + 코드 ⧉")
    func soloAndInviteRow() async throws {
        let store = c2GroupStore("ux3-c2-solo", mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner", count: 1, code: "AING42")]),
                                 members: [F.boardMember(F.me, "서연", role: "owner", working: true,
                                                         since: c2Now.addingTimeInterval(-65), today: 65, week: 65_100)],
                                 myRole: "owner")
        defer { groupScreenStopLoops(store) }
        _ = await store.selectGroup(F.teamA)
        store.displayNow = c2Now
        let link = try #require(store.selectedGroupInviteLink)
        #expect(link.hasSuffix("/g/AING42"))
        #expect(GroupSoloInviteRow.text == "아직 나 혼자예요")
        try c2Shoot("group-home-solo", C2Home(store: store))
        try c2Shoot("group-home-solo-row", GroupSoloInviteRow(link: link).frame(width: 292).padding(12).background(CheckTheme.background))
        // 🔑 줄(p4) — 그룹 모드는 링크가 큰 단추, legacy(링크 없음)는 지금 그대로 [복사].
        try c2Shoot("group-home-invite-row", InviteCodeInlineRow(code: "AING42", label: GroupScreenCopy.inviteCodeLabel, link: link)
            .frame(width: 292).padding(12).background(CheckTheme.background))
        try c2Shoot("group-home-invite-row-legacy", InviteCodeInlineRow(code: "AING42").frame(width: 292).padding(12)
            .background(CheckTheme.background))
    }

    // MARK: group-home ⑥ 그룹 없는 사람

    @Test("group-home 그룹 없음: '혼자 쓰는 중' 제목과 단추만 · 끝난 요청 자리에 한 번 '들어가지 못했어요' · 설명 두 줄 없음")
    func personalCard() throws {
        let store = groupScreenStore("ux3-c2-none", bootstrap: F.bootstrap())
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([], requestsOut: #"[{"request_id":"r1","team_id":"\#(F.teamB)","name":"새벽 러너스"}]"#))
        groupScreenSeed(store, mine: F.mineJSON([]))
        store.displayNow = c2Now
        #expect(store.groupJoinOutcomes.map(\.joined) == [false])
        #expect(store.groupJoinOutcomes.map(\.name) == ["새벽 러너스"])
        try c2Shoot("group-home-none", C2Home(store: store))
        try c2Shoot("group-home-none-card", PersonalHomeCard(store: store).frame(width: 316))
        // 결과가 없으면 제목 · 단추뿐.
        store.acknowledgeGroupJoinOutcomes([F.teamB])
        #expect(store.groupJoinOutcomes.isEmpty)
        try c2Shoot("group-home-none-plain", PersonalHomeCard(store: store).frame(width: 316))
        let source = try String(contentsOfFile: #filePath.replacingOccurrences(of: "Tests/checkTests/UX3GroupRenderTests.swift",
                                                                                   with: "Sources/check/CheckGroupScreens.swift"), encoding: .utf8)
        #expect(!source.contains("personalLead"))
        #expect(!source.contains("그룹에 들면 함께 근무하는 사람이 여기 보여요"))
    }

    @Test("first-run 4 · 3 · 1 · 2: 새로 가입한 사람만 '루비 N개를 받았어요 [상점 ›]' · 체크 까닭 한 줄 · 메뉴 막대 한 줄 · 설정 · 앱 끄기")
    func firstRunPieces() throws {
        let store = groupScreenStore("ux3-e2-first", bootstrap: F.bootstrap())
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([]))
        store.rubyBalance = 60
        // 가입한 적 없는 사람(평소) — 한 줄이 없다.
        #expect(!store.showsWelcomeRuby)
        let plain = try c2Shoot("first-run-home-plain", PersonalHomeCard(store: store).frame(width: 316))
        store.showsWelcomeRuby = true
        let welcome = try c2Shoot("first-run-welcome-ruby", PersonalHomeCard(store: store).frame(width: 316))
        #expect(welcome > plain, "가입 보상 한 줄이 안 그려졌다")
        #expect(WelcomeRubyLine.text(60) == "루비 60개를 받았어요")
        // 상점을 열면 내린다(한 번만).
        store.openShop(tab: .characters)
        #expect(!store.showsWelcomeRuby)
        // 체크 까닭: 둘째(약관)가 빠지면 그 말, 다 하면 없음.
        #expect(GroupAccountCopy.signupCheckReason(age14: true, terms: false) == "이용약관 · 개인정보 처리방침에 동의해 주세요")
        #expect(GroupAccountCopy.signupCheckReason(age14: false, terms: true) == "만 14세 이상인지 확인해 주세요")
        #expect(GroupAccountCopy.signupCheckReason(age14: true, terms: true) == nil)
        store.groupAccount.signupAge14 = true
        store.groupAccount.signupTermsAgreed = false
        try c2Shoot("first-run-signup-reason", GroupSignUpChecks(state: store.groupAccount).frame(width: 292))
        try c2Shoot("first-run-menubar-hint", VStack(spacing: 8) {
            FirstRunMenuBarHint()
            LoginSettingsQuitRow(onSettings: {}, onQuit: {})
        }.frame(width: 316))
        // 처음 한 번만 · 로그인 전만 · 앱스토어 판 첫 실행 창이 뜨는 실행은 건너뜀.
        let defaults = CheckTestScratch.defaults("ux3-first-run-popover")
        #expect(FirstRunPopover.shouldOpen(defaults: defaults, hasSession: false, masFirstRunWindow: false))
        #expect(!FirstRunPopover.shouldOpen(defaults: defaults, hasSession: true, masFirstRunWindow: false))
        #expect(!FirstRunPopover.shouldOpen(defaults: defaults, hasSession: false, masFirstRunWindow: true))
        FirstRunPopover.markShown(defaults: defaults)
        #expect(!FirstRunPopover.shouldOpen(defaults: defaults, hasSession: false, masFirstRunWindow: false))
        // 통째 팝오버(시안 first-fix-a · first3-fix-c) — 처음 켜자마자 저절로 열린 로그인 · 가입 체크 까닭 · 가입을 마친 새 사람의 홈.
        let login = groupScreenStore("ux3-e2-login", bootstrap: F.bootstrap())
        defer { groupScreenStopLoops(login) }
        login.session = nil
        login.groupAccount.preLoginRelease = F.decode(ClientRelease.self, #"{"status":"ok","mode":"group","features":{"social_login":true}}"#)
        #expect(login.loginUsesSocialOnly, "준비 실패 — 소셜 로그인 화면이 아니다")
        login.showsFirstRunMenuBarHint = true
        try c2Shoot("first-run-login", CheckMenuView(store: login))
        login.showsFirstRunMenuBarHint = false
        login.groupAccount.signupAge14 = true
        login.groupAccount.signupTermsAgreed = false
        try c2Shoot("first-run-signup", CheckMenuView(store: login, initialAuthMode: .signUp))
        // 위에서 [상점 ›]으로 연 상점을 닫고 홈으로(가입 직후 첫 화면).
        if store.isShopPanelVisible { store.toggleShopPanel() }
        #expect(!store.isShopPanelVisible)
        store.showsWelcomeRuby = true
        try c2Shoot("first-run-home-welcome", C2Home(store: store))
        store.showsWelcomeRuby = false
        // 팝오버가 닫히면 메뉴 막대 한 줄을 내린다.
        store.isMenuPresented = true
        store.showsFirstRunMenuBarHint = true
        store.setMenuPresented(false)
        #expect(!store.showsFirstRunMenuBarHint)
    }

    // MARK: decl-04 그룹 현황

    @Test("decl-04: 줄은 두 단(이름 · 평균 / 막대) · 막대 끝 % 없음 · '평균 10시간' · 말풍선 '각자 목표 · 총 · 인원'(0명 근무중 없음)")
    func groupBoard() throws {
        let now = Date()
        let rows = [
            TeamLeaderboardEntry(id: "1", name: "코드 크래프터", weeklyGoalHours: 50, totalSeconds: 36_000, workingCount: 0, memberCount: 1),
            TeamLeaderboardEntry(id: URLProtocolStub.stubTeamID, name: "아잉팀", weeklyGoalHours: 40, totalSeconds: 72_000, workingCount: 1, memberCount: 3),
            TeamLeaderboardEntry(id: "3", name: "오목교 브라더스", weeklyGoalHours: 60, totalSeconds: 30_000, workingCount: 0, memberCount: 2),
            TeamLeaderboardEntry(id: "4", name: "새벽 러너스", weeklyGoalHours: 50, totalSeconds: 18_000, workingCount: 0, memberCount: 2),
        ]
        #expect(LeaderboardRow.caption(rows[3], now: now) == "각자 목표 50시간 · 총 5시간 · 2명")
        #expect(LeaderboardRow.caption(rows[1], now: now) == "각자 목표 40시간 · 총 20시간 · 3명 · 1명 근무중")
        #expect(HomeHoursText.hours(rows[0].averageSeconds) == "10시간")
        #expect(HomeHoursText.hours(rows[1].averageSeconds) == "6시간 40분")
        let store = WorkTimerStore(environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
                                   defaults: CheckTestScratch.defaults("ux3-c2-board"))
        store.session = SupabaseSession(accessToken: "a", refreshToken: nil, userID: "00000000-0000-0000-0000-000000000009")
        store.currentTeamID = URLProtocolStub.stubTeamID
        store.teamName = "아잉팀"
        store.teamGoalSeconds = 60 * 3600
        store.leaderboard = rows
        store.syncMessage = "동기화됨"
        store.isLeaderboardVisible = true
        store.isMenuPresented = true
        let height = try c2Shoot("decl-04-group-board", CheckMenuView(store: store, previewClipsOverflowList: true))
        #expect(height <= 700)
        // 말풍선(마우스를 올린 때) — 같은 말풍선 부품을 줄 아래 얹는다.
        try c2Shoot("decl-04-group-board-hover", VStack(alignment: .leading, spacing: 6) {
            LeaderboardRow(entry: rows[3], now: now).frame(width: 292, height: 42)
            CheckTooltipBubble(text: LeaderboardRow.caption(rows[3], now: now))
        }.padding(12).background(CheckTheme.background))
    }

    // MARK: decl-05 내 기록

    @Test("decl-05: 회고 카드 세 줄(시간 · 막대 · 전주 대비) · 리듬 아래 가장 활발한 시간만 · 잔디 하나 [근무|AI 토큰] · 말풍선 글")
    func myRecords() throws {
        let retro = WeeklyRetro(weekStart: Date(timeIntervalSince1970: 1_784_000_000), totalSeconds: 47 * 3600 + 60,
                                goalSeconds: 40 * 3600, previousWeekSeconds: 47 * 3600 + 60 - (4 * 3600 + 54 * 60),
                                sessionCount: 13, busiestDayIndex: 3, busiestDaySeconds: 9 * 3600 + 37 * 60)
        #expect(InsightsPanel.retroHelp(retro) == "목표 40시간 · 세션 13회\n가장 많이 일한 날 목요일 9시간 37분")
        var buckets = Array(repeating: Array(repeating: 0, count: WorkRhythmHeatmap.hourCount), count: WorkRhythmHeatmap.dayCount)
        for day in 0..<5 { for hour in 9...18 { buckets[day][hour] = hour == 10 && day == 0 ? 3600 : 2400 } }
        buckets[5][13] = 1800
        let total = buckets.reduce(0) { $0 + $1.reduce(0, +) }
        let heatmap = WorkRhythmHeatmap(buckets: buckets, totalSeconds: total)
        #expect(InsightsRhythmCaption.text(heatmap, offset: 1) == "가장 활발한 시간: 월요일 10시")
        #expect(InsightsRhythmCaption.text(.empty, offset: 0) == "이번 주 기록이 아직 없어요")
        #expect(InsightsGrassKind.legendHelp(.work) == "옅을수록 적게 · 진할수록 많이")
        let gridNow = Date(timeIntervalSince1970: 1_784_000_000)
        var work = WorkDailyGrid.build(parsed: [], now: gridNow)
        var tokens = TokenDailyGrid.build(daily: [:], now: gridNow)
        for week in 0..<work.weeks {
            for weekday in 0..<7 where !work.isFuture(week: week, weekday: weekday) {
                work.seconds[week][weekday] = weekday < 5 ? ((week + weekday) % 4 + 1) * 2 * 3600 : 0
                tokens.tokens[week][weekday] = ((week * 3 + weekday) % 4 + 1) * (TokenDailyGrid.fullDayTokens / 4)
            }
        }
        for kind in InsightsGrassKind.allCases {
            let panel = InsightsPanel(heatmap: heatmap, retro: retro, dailyGrid: work, tokenDailyGrid: tokens,
                                      showsTokenGrid: true, hasLoaded: true, clipsOverflowInsteadOfScroll: true,
                                      initialGrass: kind, onBack: {})
                .frame(width: 316)
            try c2Shoot("decl-05-my-records-\(kind.rawValue)", panel)
        }
        // 높이 예산 재기(본문 자연 높이 = 안 깎은 패널 − 패널 테두리 · 머리. 테두리는 바닥(190)까지 깎은 패널 − 190).
        for (hasRetro, showsToken) in [(true, true), (false, true), (true, false), (false, false)] {
            func panel(_ chrome: CGFloat) -> some View {
                InsightsPanel(heatmap: hasRetro ? heatmap : .empty, retro: hasRetro ? retro : nil, dailyGrid: work,
                              tokenDailyGrid: tokens, showsTokenGrid: showsToken, hasLoaded: true, extraChromeHeight: chrome,
                              clipsOverflowInsteadOfScroll: true, onBack: {})
                    .frame(width: 316)
            }
            let full = try #require(c2Bitmap(panel(-5000), dark: true)).size.height
            let floor = try #require(c2Bitmap(panel(5000), dark: true)).size.height
            let natural = full - (floor - InsightsPanelChromeBudget.minContentHeight)
            #expect(natural == InsightsPanelChromeBudget.naturalHeight(hasRetro: hasRetro, showsTokenGrid: showsToken),
                    "높이 예산 상수가 실측(\(natural)pt — 지난주=\(hasRetro) 토큰=\(showsToken))과 다르다")
        }
        // 회고 카드 말풍선(마우스를 올린 때) — 같은 말풍선 부품.
        try c2Shoot("decl-05-my-records-hover", CheckTooltipBubble(text: InsightsPanel.retroHelp(retro)).padding(12)
            .background(CheckTheme.background))
        // 뺀 글이 소스에 없다(회고 카드 '지난주 N시간' · '잘하셨어요' · 두 잔디 제목 · 범례 부품).
        let source = try String(contentsOfFile: #filePath.replacingOccurrences(of: "Tests/checkTests/UX3GroupRenderTests.swift",
                                                                                   with: "Sources/check/CheckMenuView.swift"), encoding: .utf8)
        let panelSource = try #require(source.components(separatedBy: "struct InsightsPanel: View {").last?
            .components(separatedBy: "// MARK: - Footer utility bar").first)
        #expect(!panelSource.contains("잘하셨어요\""))
        #expect(!panelSource.contains("Text(\"지난주 \\("))
        #expect(!panelSource.contains("ContributionLegendView("))
        #expect(!panelSource.contains("최근 12주 AI 토큰\")"))
        #expect(panelSource.contains("InsightsGrassPicker("))
    }
}
