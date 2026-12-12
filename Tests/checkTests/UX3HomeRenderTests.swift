import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 맥 셋째 판 갈래 c · C1 — 팝오버 첫 화면(근무 카드 · AI 카드 · 그룹원 줄 · 아래 줄) · 목표 편집 칸 · 토큰 순위 판.
// 인계 §4-3-1 home · §4-3-4 goal-edit · §4-4-9 decl-02 · §6 decl-09.
// `UX3_SHOTS_DIR` 이 있을 때만 PNG(`<screen-id>-<상태>-dark.png` / `-light.png`)를 남긴다. 없으면 그리기만 하고 구성을 단언한다.
// 창은 띄우지 않는다(호스팅 뷰를 화면에 올리지 않고 그 자리에서 굽는다).

private let ux3Now = Date(timeIntervalSince1970: 1_797_660_000) // 2026-12-12 (KST 오후)
private let ux3ShotDir = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"]

@MainActor
private func ux3Bitmap(_ view: some View, dark: Bool) -> NSBitmapImageRep? {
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

/// 두 모드로 굽고(구성은 같고 색만 다를 수 있다) 폴더가 있으면 남긴다. 두 장 크기가 같은지(구성이 같은지) 단언한다.
@MainActor
private func ux3Shoot(_ name: String, _ view: some View) throws {
    var sizes: [CGSize] = []
    for dark in [true, false] {
        let rep = try #require(ux3Bitmap(view, dark: dark), "\(name) 그림이 안 나왔다")
        sizes.append(rep.size)
        if let dir = ux3ShotDir {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name)-\(dark ? "dark" : "light").png")
            try #require(rep.representation(using: .png, properties: [:])).write(to: url)
        }
    }
    #expect(sizes[0] == sizes[1], "\(name): 어두운 · 밝은 그림 크기가 다르다 — 구성이 갈렸다")
}

@MainActor
private func ux3Store(working: Bool, todaySeconds: Int, function: String = #function) -> WorkTimerStore {
    let tag = "ux3-c1-\(function)"
    let home = CheckTestScratch.directory("token-\(tag)", function: function)
    let tokens = TokenUsageStore(
        defaults: CheckTestScratch.defaults("token-\(tag)", function: function),
        homeDirectory: home.appendingPathComponent("home", isDirectory: true),
        cacheURL: home.appendingPathComponent("cache.json", isDirectory: false)
    )
    let store = WorkTimerStore(
        environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
        defaults: CheckTestScratch.defaults(tag, function: function),
        tokenUsage: tokens
    )
    store.isMenuPresented = true
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "00000000-0000-0000-0000-000000000009")
    store.displayNow = ux3Now
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.teamName = "아잉 스터디"
    store.teamGoalSeconds = 40 * 3600
    store.accumulatedSeconds = todaySeconds
    store.accumulatedDayStart = TeamWeeklyGoal.koreanDayStart(for: ux3Now)
    store.syncMessage = "동기화됨"
    if working {
        store.startedAt = ux3Now.addingTimeInterval(-65)
        store.snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: todaySeconds)
    } else {
        store.snapshot = WorkStatusSnapshot(status: .offWork, elapsedSeconds: todaySeconds)
    }
    store.teamMembers = [
        TeamMemberStatus(id: "00000000-0000-0000-0000-000000000001", name: "민지", status: .working, updatedAt: nil,
                         currentSessionStartedAt: ux3Now.addingTimeInterval(-7_260), weeklyDurationSeconds: 108_000),
        TeamMemberStatus(id: "00000000-0000-0000-0000-000000000002", name: "준호", status: .working,
                         updatedAt: ux3Now.addingTimeInterval(-900), currentSessionStartedAt: ux3Now.addingTimeInterval(-4_000),
                         weeklyDurationSeconds: 26_000, lastSeenAt: ux3Now.addingTimeInterval(-900)),
        TeamMemberStatus(id: "00000000-0000-0000-0000-000000000009", name: "서연", status: .offWork, updatedAt: nil,
                         currentSessionStartedAt: nil, weeklyDurationSeconds: 61_200),
    ]
    return store
}

@MainActor
private func ux3Limits(codexBroken: Bool, antigravityNeverRead: Bool, function: String = #function) -> AILimitStore {
    let name = CheckTestScratch.uniqueSuitePath(function: function)
    let defaults = UserDefaults(suiteName: name) ?? .standard
    defaults.removePersistentDomain(forName: name)
    let store = AILimitStore(defaults: defaults, clock: { ux3Now }, runner: { _, _ in AILimitReadOutcome() })
    store.apply(AILimitReadOutcome(results: [
        .claude: .success(AILimitProviderSnapshot(provider: .claude, windows: [
            AILimitWindowSnapshot(window: .fiveHour, usedPercent: 82, resetsAt: ux3Now.addingTimeInterval(3_600),
                                  observedAt: ux3Now, source: .local),
            AILimitWindowSnapshot(window: .weekly, usedPercent: 31, resetsAt: ux3Now.addingTimeInterval(200_000),
                                  observedAt: ux3Now, source: .local),
        ], planLabel: "max")),
        .codex: .success(AILimitProviderSnapshot(provider: .codex, windows: [
            AILimitWindowSnapshot(window: .weekly, usedPercent: 12, resetsAt: ux3Now.addingTimeInterval(300_000),
                                  observedAt: ux3Now, source: .local),
        ], planLabel: "plus")),
    ]), now: ux3Now)
    var failures: [AILimitProvider: Result<AILimitProviderSnapshot, AILimitReadError>] = [:]
    if codexBroken { failures[.codex] = .failure(AILimitReadError(.expired)) }
    if antigravityNeverRead { failures[.antigravity] = .failure(AILimitReadError(.unauthorized)) }
    if !failures.isEmpty { store.apply(AILimitReadOutcome(results: failures), now: ux3Now) }
    return store
}

private func ux3Board(_ store: WorkTimerStore) -> TokenRowServerValue? {
    var entry = TokenBoardEntry(userID: "00000000-0000-0000-0000-000000000009", name: "서연", avatarURL: nil,
                                total: 4_556_497_355, claudeInput: 4_400_000_000, claudeOutput: 0, claudeCacheRead: 0,
                                claudeCacheCreation: 0, codexInput: 156_497_355, codexOutput: 0,
                                todayTotal: 0, todayDate: TokenUsageDayKey.current())
    entry.codexEffectiveFromServer = 156_497_355
    return TokenRowServerValue(entry: entry, month: TokenUsageMonthKey.current(), fetchedAt: ux3Now)
}

@Suite("UX3 · C1 — 팝오버 첫 화면 · 목표 편집 · AI 카드 · 토큰 순위 판", .serialized)
@MainActor
struct UX3HomeRenderTests {
    // MARK: 글(판정) — 뺀 글은 없고, 옮긴 글은 말풍선으로

    @Test("시간 글: 0분이면 ' 00분'을 뗀다 · 분이 있으면 두 자리")
    func hoursDropZeroMinutes() {
        #expect(HomeHoursText.hours(17 * 3600) == "17시간")
        #expect(HomeHoursText.hours(18 * 3600 + 5 * 60) == "18시간 05분")
        #expect(HomeHoursText.hours(8 * 3600 + 20 * 60 + 59) == "8시간 20분")
        #expect(HomeHoursText.hours(-5) == "0시간")
    }

    @Test("근무가 저절로 끝난 까닭은 시간 말풍선 — 다음 근무 시작까지, 근무 중이면 없다")
    func endNoteLivesUntilNextStart() {
        let kst = TimeZone(identifier: "Asia/Seoul")!
        let endedAt = ISO8601DateFormatter().date(from: "2026-12-12T05:02:00Z")!
        #expect(WorkEndNote(reason: .sleep, endedAt: endedAt).text(timeZone: kst) == "잠자기로 14:02에 자동 종료됐어요")
        #expect(WorkEndNote(reason: .away, endedAt: endedAt).text(timeZone: kst) == "자리 비움으로 14:02에 자동 종료됐어요")
        #expect(WorkEndNote(cause: .elsewhere, endedAt: endedAt).text(timeZone: kst) == "다른 기기에서 14:02에 근무를 끝냈어요")
        let store = ux3Store(working: false, todaySeconds: 4_320)
        #expect(WorkEndNote.timerTooltip(store).isEmpty, "까닭이 없는데 말풍선이 있다")
        store.lastWorkEndNote = WorkEndNote(reason: .sleep, endedAt: endedAt)
        #expect(WorkEndNote.timerTooltip(store, timeZone: kst) == "잠자기로 14:02에 자동 종료됐어요")
        store.snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: 4_320)
        #expect(WorkEndNote.timerTooltip(store).isEmpty, "근무 중인데 지난 종료 까닭이 남았다")
    }

    @Test("아래 줄: 잘 될 때는 글 없음 · 문제만 점과 글 · 동기화 대기는 이 줄로")
    func footerSpeaksOnlyProblems() {
        #expect(FooterStatusRule.line(message: "동기화됨", pendingSync: false, pokeDisconnected: false) == nil)
        for quiet in ["별명 변경됨", "프로필 사진 변경됨", "근무 재개됨", "잠자기로 자동 근무종료됨", WorkTimerStore.quickResumeNotice] {
            #expect(FooterStatusRule.line(message: quiet, pendingSync: false, pokeDisconnected: false) == nil, "\(quiet) 가 아래 줄에 떴다")
        }
        #expect(FooterStatusRule.line(message: "동기화됨", pendingSync: true, pokeDisconnected: false)
                == .init(text: "동기화 대기", tone: .pending))
        #expect(FooterStatusRule.line(message: "동기화 실패", pendingSync: true, pokeDisconnected: false)
                == .init(text: "동기화 실패", tone: .pending))
        #expect(FooterStatusRule.line(message: "동기화됨", pendingSync: false, pokeDisconnected: true)
                == .init(text: PokeConnectionNotice.footerText, tone: .danger))
    }

    @Test("그룹원 줄: 쉬는 사람은 알약 없음 · 끊김 · 비공개는 알약 하나")
    func presenceChipOnlyForWorkingStaleHidden() {
        #expect(!TeamMemberRow.showsPresenceChip(presence: .offWork, labelOverride: nil))
        #expect(TeamMemberRow.showsPresenceChip(presence: .activeWorking, labelOverride: nil))
        #expect(TeamMemberRow.showsPresenceChip(presence: .staleWorking(frozenDurationSeconds: 60), labelOverride: nil))
        #expect(TeamMemberRow.showsPresenceChip(presence: .offWork, labelOverride: GroupScreenCopy.hiddenChip))
    }

    @Test("AI 카드: 한 번도 못 읽은 도구는 첫 화면에서 빠지고(설정 창에는 남음) 읽다가 끊긴 도구는 두 칸 '—'")
    func aiCardDropsNeverReadAndBlanksBroken() {
        let limits = ux3Limits(codexBroken: true, antigravityNeverRead: true)
        #expect(limits.listedProviders == [.claude, .codex, .antigravity])
        #expect(limits.homeListedProviders == [.claude, .codex], "안티그래비티(못 읽음)가 첫 화면에 남았다")
        #expect(limits.configurableProviders.contains(.antigravity), "설정 창 AI 칸에서도 빠졌다")
        let models = AILimitCardModel.home(store: limits, now: ux3Now)
        let codex = models.first { $0.provider == .codex }
        #expect(codex?.showsUnknownCells == true)
        #expect(codex?.notice == "코덱스를 한 번 실행해 주세요")
        #expect(models.first { $0.provider == .claude }?.showsUnknownCells == false)
        #expect(HomeAICard.budgetHeight(limitProviders: 2)
                == CheckMenuView.tokenUsageRowHeight + AILimitRowWidthBudget.cardHeight(providers: 2) - AILimitRowWidthBudget.rowInsetY)
        #expect(CheckTokenUsageRow.embeddedTooltip(total: 4_556_497_355, detail: "Claude 1")
                == "4,556,497,355 토큰\nClaude 1")
        #expect(TokenNumberFormatter.compactKorean(4_556_497_355) == "45.6억")
    }

    @Test("토큰 순위 판: 칩 이름은 그룹 이름 · 오른쪽 범위 글 없음 · 꺼짐 본문 한 줄")
    func tokenBoardCopy() {
        #expect(GroupRankCopy.needsOptIn(.token) == "켠 사람끼리 보여요")
        #expect(GroupRankCopy.needsOptIn(.minigame) == "전체 순위는 '전체 순위 공개'를 켠 사람끼리 보여요", "미니게임 글이 바뀌었다(다른 갈래 몫)")
    }

    // MARK: 그림(어두운 · 밝은)

    @Test("home ① 아침(근무 전) · ② 근무 중 · ③ 자동 종료 뒤(+ 시간 말풍선)")
    func homeStates() throws {
        let morning = ux3Store(working: false, todaySeconds: 0)
        try ux3Shoot("home-morning", CheckMenuView(store: morning))
        let working = ux3Store(working: true, todaySeconds: 3_840)
        try ux3Shoot("home-working", CheckMenuView(store: working))
        let autoEnd = ux3Store(working: false, todaySeconds: 4_320)
        autoEnd.lastWorkEndNote = WorkEndNote(reason: .sleep, endedAt: ISO8601DateFormatter().date(from: "2026-12-12T05:02:00Z")!)
        try ux3Shoot("home-autoend", CheckMenuView(store: autoEnd))
        // 말풍선은 마우스를 올려야 뜬다 — 같은 말풍선 부품(`CheckTooltipBubble`)을 시간 아래에 얹어 그 모습을 보인다.
        let bubble = CheckTooltipBubble(text: WorkEndNote.timerTooltip(autoEnd, timeZone: TimeZone(identifier: "Asia/Seoul")!))
        try ux3Shoot("home-autoend-hover", CheckMenuView(store: autoEnd).overlay(alignment: .topLeading) {
            bubble.offset(x: 74, y: 62)
        })
    }

    @Test("home ④ 그룹원 줄 넷(근무 중 · 연결 끊김 · 쉬는 중 · 비공개) + 알약 말풍선")
    func memberRows() throws {
        let rows = VStack(spacing: 6) {
            TeamMemberRow(name: "민지", presence: .activeWorking, primaryDetail: "현재 02:01", goalFraction: 0.75)
                .frame(height: CheckTheme.memberRowHeight)
            TeamMemberRow(name: "준호", presence: .staleWorking(frozenDurationSeconds: 3_600), primaryDetail: "주 8시간 20분",
                          goalFraction: 0.2, presenceHelp: GroupScreenCopy.staleSignal)
                .frame(height: CheckTheme.memberRowHeight)
            TeamMemberRow(name: "서연", presence: .offWork, primaryDetail: "주 17시간", goalFraction: 0.43)
                .frame(height: CheckTheme.memberRowHeight)
            TeamMemberRow(name: "하늘", presence: .offWork, primaryDetail: "",
                          presenceLabelOverride: GroupScreenCopy.hiddenChip, presenceHelp: GroupScreenCopy.hiddenWork)
                .frame(height: CheckTheme.memberRowHeight)
        }
        .padding(12)
        .frame(width: 316)
        .panelStyle()
        try ux3Shoot("home-rows", rows)
        try ux3Shoot("home-rows-stale-hover", rows.overlay(alignment: .topTrailing) {
            CheckTooltipBubble(text: GroupScreenCopy.staleSignal).offset(x: -8, y: 108)
        })
        try ux3Shoot("home-rows-hidden-hover", rows.overlay(alignment: .topTrailing) {
            CheckTooltipBubble(text: GroupScreenCopy.hiddenWork).offset(x: -8, y: 166)
        })
    }

    @Test("home 아래 줄 넷: 잘 될 때(글 없음) · 동기화 대기 · 동기화 실패 · 찌르기 연결 끊김")
    func footerStates() throws {
        let cases: [(String, String, Bool, Bool)] = [
            ("ok", "동기화됨", false, false), ("pending", "동기화됨", true, false),
            ("failed", "동기화 실패", false, false), ("poke", "동기화됨", false, true),
        ]
        let stack = VStack(spacing: 10) {
            ForEach(cases, id: \.0) { item in
                HStack {
                    SyncStatusView(message: item.1, pokeDisconnected: item.3, pendingSync: item.2)
                    Spacer()
                    IconButton(icon: "person.fill", help: "캐릭터") {}
                    IconButton(icon: "arrow.clockwise", help: "새로고침") {}
                    IconButton(icon: "rectangle.portrait.and.arrow.right", help: "로그아웃") {}
                    IconButton(icon: "power", help: "앱 종료", tint: CheckTheme.danger) {}
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .panelStyle()
            }
        }
        .padding(12)
        .frame(width: 340)
        .background(CheckTheme.background)
        try ux3Shoot("home-foot-sync", stack)
    }

    @Test("goal-edit ⑥ 근무 중 연필로 목표 편집: 칸 이름 '그룹원 모두의 주간 목표'(그룹 화면일 때)")
    func goalEdit() throws {
        let store = ux3Store(working: true, todaySeconds: 3_900)
        try ux3Shoot("goal-edit", CheckMenuView(store: store, previewGoalEditing: true))
        var hours = 42
        let binding = Binding(get: { hours }, set: { hours = $0 })
        try ux3Shoot("goal-edit-field", WeeklyGoalStepper(hours: binding, title: "그룹원 모두의 주간 목표").frame(width: 292).padding(12)
            .background(CheckTheme.panel))
    }

    @Test("decl-02 ① AI 카드 한 장(토큰 줄 맨 위 · 못 읽은 도구 빠짐) · ② 읽다가 끊긴 코덱스(두 칸 —, 말풍선)")
    func aiCard() throws {
        let store = ux3Store(working: false, todaySeconds: 0)
        let healthy = ux3Limits(codexBroken: false, antigravityNeverRead: true)
        func card(_ limits: AILimitStore) -> some View {
            HomeAICard(
                tokenRow: CheckTokenUsageRow(store: store.tokenUsage, serverRow: ux3Board(store),
                                             userID: store.session?.userID, onOpenBoard: {}, embedded: true),
                limits: limits,
                clock: { ux3Now }
            )
            .frame(width: 316)
            .padding(12)
            .background(CheckTheme.background)
        }
        try ux3Shoot("decl02-card", card(healthy))
        let broken = ux3Limits(codexBroken: true, antigravityNeverRead: true)
        try ux3Shoot("decl02-broken", card(broken).padding(.bottom, 34).background(CheckTheme.background).overlay(alignment: .topLeading) {
            CheckTooltipBubble(text: "코덱스를 한 번 실행해 주세요").offset(x: 22, y: 134)
        })
        // 토큰 줄만(리밋을 안 쓰는 사람) — 순위 진입 줄 'AI 토큰 순위 ›'.
        try ux3Shoot("decl02-token-only", HomeAICard(
            tokenRow: CheckTokenUsageRow(store: store.tokenUsage, onOpenBoard: {}, embedded: true),
            limits: nil, clock: { ux3Now }
        ).frame(width: 316).padding(12).background(CheckTheme.background))
    }

    @Test("decl-09 토큰 순위 판: [아잉 스터디|전체] · 줄 = 얼굴 · 이름 · '21 토큰' · 오늘 늘었을 때만 '+3' · 꺼짐 본문 한 줄")
    func tokenBoard() throws {
        let today = TokenUsageDayKey.current()
        func entry(_ id: String, _ name: String, _ total: Int, today todayTotal: Int) -> TokenBoardEntry {
            TokenBoardEntry(userID: id, name: name, avatarURL: nil, total: total, claudeInput: total / 2, claudeOutput: 0,
                            claudeCacheRead: 0, claudeCacheCreation: 0, codexInput: total - total / 2, codexOutput: 0,
                            todayTotal: todayTotal, todayDate: today)
        }
        let header = RankScopeHeader(scope: .group, caption: "아잉 스터디 사람끼리", emptyNote: nil, offersTurnOn: false,
                                     onSelect: { _ in }, onTurnOn: {}, groupLabel: "아잉 스터디")
        let board = VStack(alignment: .leading, spacing: 12) {
            RankScopeRow(header: header)
            PanelDivider()
            TokenBoardRowView(entry: entry("u1", "민지", 21, today: 3), showsToday: true, todayKey: today).frame(height: 44)
            TokenBoardRowView(entry: entry("u2", "준호", 15, today: 0), showsToday: true, todayKey: today).frame(height: 44)
        }
        .padding(12)
        .frame(width: 316)
        .background(CheckTheme.panel)
        try ux3Shoot("decl09-board", board)
        let offHeader = RankScopeHeader(scope: .global, caption: GroupRankCopy.globalCaption,
                                        emptyNote: GroupRankCopy.needsOptIn(.token), offersTurnOn: true,
                                        onSelect: { _ in }, onTurnOn: {}, groupLabel: "아잉 스터디")
        let off = VStack(alignment: .leading, spacing: 12) {
            RankScopeRow(header: offHeader)
            PanelDivider()
            RankScopeEmptyRow(header: offHeader, note: GroupRankCopy.needsOptIn(.token))
        }
        .padding(12)
        .frame(width: 316)
        .background(CheckTheme.panel)
        try ux3Shoot("decl09-off", off)
    }
}
