import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 맥 셋째 판 갈래 c · C3 — 메뉴바 글 · 점 · 말풍선(§4-4-7 · decl-12) · 로그아웃/앱 끄기 한 번 묻기와 못 보낸 기록 보내기(§3 h4) ·
// 닫고 5분 뒤 홈으로(§3 h2 pop-3) · 근무 밖 메시지 말풍선 누르기(§3 h6 acct-3) · 제보 진단 안내 한 줄(decl-11) · 업데이트 막기(decl-20).
// `UX3_SHOTS_DIR` 이 있을 때만 PNG(`<screen-id>-<상태>-dark.png` / `-light.png`)를 남긴다. 없으면 그리기만 하고 구성을 단언한다.
// 창은 띄우지 않는다(호스팅 뷰를 화면에 올리지 않고 그 자리에서 굽는다 · 캐릭터 패널은 시험 실행 규약대로 알파 0).

private let c3ShotDir = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"]

@MainActor
private func c3Bitmap(_ view: some View, dark: Bool) -> NSBitmapImageRep? {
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

/// 두 모드로 굽고 폴더가 있으면 남긴다. 두 장 크기가 같은지(구성이 같은지) 단언하고 크기를 돌려준다.
@MainActor
@discardableResult
private func c3Shoot(_ name: String, _ view: some View) throws -> CGSize {
    var sizes: [CGSize] = []
    for dark in [true, false] {
        let rep = try #require(c3Bitmap(view, dark: dark), "\(name) 그림이 안 나왔다")
        sizes.append(rep.size)
        if let dir = c3ShotDir {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name)-\(dark ? "dark" : "light").png")
            try #require(rep.representation(using: .png, properties: [:])).write(to: url)
        }
    }
    #expect(sizes[0] == sizes[1], "\(name): 어두운 · 밝은 그림 크기가 다르다 — 구성이 갈렸다")
    return sizes[0]
}

/// 메뉴바 한 칸처럼(바 높이 24 · 시스템 바탕 — 모드에 따라 색만 바뀐다). 말풍선은 아이콘 아래에.
@MainActor
private func c3MenuBar(_ label: MenuBarStatusLabel, toolTip: String? = nil) -> some View {
    VStack(alignment: .leading, spacing: 6) {
        label
            .frame(height: 24)
            .padding(.horizontal, 8)
            .background(Color(nsColor: .windowBackgroundColor))
        if let toolTip {
            CheckTooltipBubble(text: toolTip)
        }
    }
    .padding(10)
    .background(Color(nsColor: .underPageBackgroundColor))
}

@MainActor
private func c3Store(host: String = "ux3-c3-ok", function: String = #function) -> WorkTimerStore {
    let defaults = CheckTestScratch.defaults("ux3-c3-\(host)", function: function)
    let store = WorkTimerStore(
        service: SupabaseWorkService(
            projectURL: URL(string: "http://\(host)")!,
            anonKey: "anon-test-key",
            session: URLSession(configuration: .stubbed)
        ),
        environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        defaults: defaults,
        workspaceNotifications: nil
    )
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil,
                                    userID: "00000000-0000-0000-0000-00000000c3c3")
    // 근무 쓰기 열쇠(팀)가 있어야 큐가 나간다(`workWriteKeying`).
    store.currentTeamID = URLProtocolStub.stubTeamID
    return store
}

@MainActor
@Suite("UX3 C3 — 메뉴바 · 로그아웃 · 5분 홈 · 말풍선 · 제보 · 막기")
struct UX3MenuBarRenderTests {
    // MARK: 메뉴바 글(decl-12 · §4-4-7 1)

    @Test func 근무_밖엔_글이_없고_로그인이_풀리면_로그인() {
        #expect(MenuBarStatusFormatter.title(for: WorkStatusSnapshot(status: .offWork, elapsedSeconds: 0)) == "")
        #expect(MenuBarStatusFormatter.title(for: WorkStatusSnapshot(status: .working, elapsedSeconds: 3_661)) == "01:01")
        #expect(MenuBarStatusFormatter.title(for: WorkStatusSnapshot(status: .offWork, elapsedSeconds: 0, pendingSync: true)) == "대기")

        let store = c3Store()
        store.refreshMenuBarTitle()
        #expect(store.menuBarLabelTitle == "", "근무 밖인데 글이 있다('오프'가 되살아났다?)")
        #expect(!store.menuBarSignedOut)
        store.session = nil
        #expect(store.menuBarSignedOut)
        #expect(store.menuBarLabelTitle == "로그인")
    }

    // MARK: 점 · 말풍선(§4-4-7 2 · 3)

    @Test func 말풍선은_점의_까닭을_말하고_점이_없으면_근무_전() {
        #expect(MenuBarDotReasons().toolTip(isWorking: false, pendingSync: false) == "근무 전")
        #expect(MenuBarDotReasons().toolTip(isWorking: true, pendingSync: false) == "근무 중")
        #expect(MenuBarDotReasons().toolTip(isWorking: false, pendingSync: true) == "아직 못 보낸 근무 기록이 있어요")
        // 시안 그대로.
        #expect(MenuBarDotReasons(unreadMessages: true, joinRequests: 1).toolTip(isWorking: false, pendingSync: false)
                == "가입 요청 1건 · 새 메시지가 있어요")
        #expect(MenuBarDotReasons(signedOut: true).toolTip(isWorking: false, pendingSync: false) == "로그인이 풀렸어요")
        #expect(MenuBarDotReasons(unreadPokes: true).toolTip(isWorking: false, pendingSync: false) == "콕이 있어요")
        #expect(MenuBarDotReasons(updateAvailable: true).toolTip(isWorking: true, pendingSync: false) == "새 버전이 있어요")
        #expect(MenuBarDotReasons(joinOutcome: true).toolTip(isWorking: false, pendingSync: false) == "가입 결과가 있어요")
        #expect(MenuBarDotReasons(updateRequired: true).toolTip(isWorking: false, pendingSync: false) == "업데이트해야 써요")
        // 새 사유도 점을 켠다 · 옛 사유만 있을 때의 보이스오버 문구는 그대로다.
        #expect(!MenuBarDotReasons(signedOut: true).isEmpty)
        #expect(!MenuBarDotReasons(joinRequests: 2).isEmpty)
        #expect(MenuBarDotReasons(joinRequests: 0).isEmpty)
        #expect(MenuBarDotReasons(unreadMessages: true, gomokuInvite: true).accessibilityDescription == "새 메시지 · 오목 신청")
    }

    @Test func 새_버전_점은_팝오버에서_한_번_보면_꺼지고_다음_버전에_다시_켜진다() {
        let defaults = CheckTestScratch.defaults("ux3-c3-update-dot")
        defaults.set("v9.9.0", forKey: UpdateCheckStore.latestVersionKey)
        let restored = UpdateCheckStore(currentVersion: "0.4.6", defaults: defaults, currentBuild: nil,
                                        workspaceNotifications: nil, edition: .developerID)
        #expect(restored.isUpdateAvailable)
        #expect(!restored.menuBarDotSeen, "아직 안 봤는데 본 것으로 친다")
        restored.markMenuBarDotSeen()
        #expect(restored.menuBarDotSeen)
        // 다시 켜도(같은 저장소) 본 것으로 남는다.
        let relaunched = UpdateCheckStore(currentVersion: "0.4.6", defaults: defaults, currentBuild: nil,
                                          workspaceNotifications: nil, edition: .developerID)
        #expect(relaunched.menuBarDotSeen)
        // 다음 버전이 오면 다시 켜진다.
        defaults.set("v9.9.1", forKey: UpdateCheckStore.latestVersionKey)
        let next = UpdateCheckStore(currentVersion: "0.4.6", defaults: defaults, currentBuild: nil,
                                    workspaceNotifications: nil, edition: .developerID)
        #expect(!next.menuBarDotSeen)
    }

    @Test func 메뉴바_그림_로그인_풀림_점_말풍선_근무_밖() throws {
        // 시안 menubar-fix-a: 로그인이 풀렸을 때 — 점 + '로그인'.
        let signedOut = MenuBarStatusLabel(
            snapshot: WorkStatusSnapshot(status: .offWork, elapsedSeconds: 0),
            title: MenuBarStatusFormatter.signedOutTitle, isSignedOut: true
        )
        #expect(!signedOut.dotReasons.isEmpty)
        try c3Shoot("menubar-signedout", c3MenuBar(signedOut))
        // 시안 menubar-fix-b: 점이 켜진 아이콘에 마우스를 올렸을 때(근무 밖이라 글 없음 — decl-12 와 함께).
        let dotted = MenuBarStatusLabel(
            snapshot: WorkStatusSnapshot(status: .offWork, elapsedSeconds: 0), title: "",
            hasUnreadMessages: true, joinRequestCount: 1
        )
        #expect(dotted.toolTip == "가입 요청 1건 · 새 메시지가 있어요")
        try c3Shoot("menubar-hover", c3MenuBar(dotted, toolTip: dotted.toolTip))
        // 근무 밖 점 없음 — 마스코트만, 말풍선 '근무 전'.
        let off = MenuBarStatusLabel(snapshot: WorkStatusSnapshot(status: .offWork, elapsedSeconds: 0), title: "")
        #expect(off.toolTip == "근무 전")
        let offSize = try c3Shoot("menubar-offwork", c3MenuBar(off, toolTip: off.toolTip))
        let working = MenuBarStatusLabel(snapshot: WorkStatusSnapshot(status: .working, elapsedSeconds: 3_661), title: "01:01")
        let workingSize = try c3Shoot("menubar-working", c3MenuBar(working))
        #expect(offSize.width < workingSize.width || offSize.height > workingSize.height,
                "근무 밖 라벨이 글자 자리를 차지한다")
    }

    // MARK: 로그아웃 · 앱 끄기(§3 h4)

    @Test func 로그아웃은_근무를_마치고_못_보낸_기록을_보낸_뒤_나간다() async {
        let store = c3Store()
        let item = PendingWorkItem(id: UUID(), operation: .stop(durationSeconds: 60), sessionID: UUID().uuidString.lowercased(),
                                   sessionStartedAt: Date().addingTimeInterval(-60), endedAt: Date(),
                                   ownerUserID: store.session?.userID)
        store.pendingItems = [item]
        let done = await store.signOutGracefully(drainTimeout: 5)
        #expect(done)
        #expect(store.session == nil, "다 보냈는데 로그아웃하지 않았다")
        #expect(store.pendingItems.isEmpty)
    }

    @Test func 다_못_보내면_로그아웃하지_않고_기록을_버리지_않는다() async {
        let store = c3Store(host: "\(URLProtocolStub.alwaysDelayedHostPrefix)ux3-c3")
        let item = PendingWorkItem(id: UUID(), operation: .stop(durationSeconds: 60), sessionID: UUID().uuidString.lowercased(),
                                   sessionStartedAt: Date().addingTimeInterval(-60), endedAt: Date(),
                                   ownerUserID: store.session?.userID)
        store.pendingItems = [item]
        // 응답(0.15초)보다 먼저 기다림이 끝난다 = 아직 못 보냈다.
        let done = await store.signOutGracefully(drainTimeout: 0.01)
        #expect(!done)
        #expect(store.session != nil, "못 보냈는데 로그아웃했다")
        #expect(store.pendingItems.contains(item), "못 보낸 기록이 사라졌다")
    }

    @Test func 앱_끄기는_근무_중일_때만_묻는다() {
        let store = c3Store()
        #expect(!store.quitNeedsConfirm)
        store.startedAt = Date().addingTimeInterval(-120)
        #expect(store.quitNeedsConfirm)
        store.adoptedRemoteSession = true
        #expect(!store.quitNeedsConfirm, "다른 맥의 근무는 이 맥을 꺼도 이어진다")
        #expect(FooterConfirmText.ask(.signOut, isWorking: false) == "로그아웃할까요?")
        #expect(FooterConfirmText.ask(.signOut, isWorking: true) == "로그아웃하면 근무가 끝나요")
        #expect(FooterConfirmText.ask(.quit, isWorking: true) == "끄면 근무가 끝나요")
    }

    @Test func 아래_줄_묻기_그림() throws {
        func row(_ state: FooterConfirmState, working: Bool) -> some View {
            FooterConfirmRow(state: state, isWorking: working, onCancel: {}, onConfirm: {}, onDiscard: {})
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(width: CheckMenuView.contentColumnWidth)
                .panelStyle()
                .padding(12)
                .background(CheckTheme.background)
        }
        let sizes = try [
            c3Shoot("footer-confirm-signout", row(.ask(.signOut), working: false)),
            c3Shoot("footer-confirm-signout-working", row(.ask(.signOut), working: true)),
            c3Shoot("footer-confirm-quit-working", row(.ask(.quit), working: true)),
            c3Shoot("footer-confirm-sending", row(.sending, working: false)),
            c3Shoot("footer-confirm-failed", row(.failed, working: false))
        ]
        // 묻는 줄은 아이콘 줄과 높이가 같다(팝오버가 출렁이지 않는다).
        #expect(Set(sizes.map(\.height)).count == 1, "묻는 줄 높이가 상태마다 다르다: \(sizes)")
    }

    // MARK: 닫고 5분 뒤 홈으로(§3 h2 pop-3)

    @Test func 닫고_5분_지나_열면_홈으로_쓰다_만_글이_있으면_그대로() {
        let store = c3Store()
        store.isShopPanelVisible = true
        store.menuClosedAt = Date().addingTimeInterval(-120)
        #expect(!store.returnHomeIfClosedLong(), "2분만 닫혔는데 홈으로 갔다")
        #expect(store.isShopPanelVisible)

        store.menuClosedAt = Date().addingTimeInterval(-301)
        #expect(store.returnHomeIfClosedLong())
        #expect(!store.isShopPanelVisible)

        store.isFeedbackPanelVisible = true
        store.feedbackDraft = "버그가 있어요"
        store.menuClosedAt = Date().addingTimeInterval(-3_600)
        #expect(!store.returnHomeIfClosedLong(), "쓰다 만 제보가 있는데 닫았다")
        #expect(store.isFeedbackPanelVisible)
        #expect(store.feedbackDraft == "버그가 있어요")

        // 열고 닫는 길이 시각을 적고 지운다.
        store.feedbackDraft = ""
        store.isMenuPresented = true
        store.setMenuPresented(false)
        #expect(store.menuClosedAt != nil)
        store.menuClosedAt = Date().addingTimeInterval(-400)
        store.setMenuPresented(true)
        #expect(!store.isFeedbackPanelVisible, "다시 열 때 홈으로 안 갔다")
        #expect(store.menuClosedAt == nil)
    }

    // 반박 검증(C3): 말풍선을 눌러 연 대화를 '5분 뒤 홈으로'가 곧바로 닫았다 — `onOpenMessages` 는 패널을 먼저 세우고 팝오버를
    // 연다(`CheckApp`). 근무 밖이면 팝오버는 거의 늘 5분 넘게 닫혀 있으니, 말풍선을 눌러도 대화 대신 홈이 떴다(근무 중 말풍선도 같다).
    @Test func 닫힌_동안_말풍선이_연_대화는_5분_홈이_닫지_않는다() {
        let store = c3Store()
        store.isMenuPresented = true
        store.isShopPanelVisible = true
        store.setMenuPresented(false)
        store.menuClosedAt = Date().addingTimeInterval(-600)
        // `CheckApp.onOpenMessages` 와 같은 순서: 대화를 세운 뒤 팝오버가 열린다.
        store.openMessagePanel(peer: "00000000-0000-0000-0000-0000000000a1", from: .overlay)
        store.setMenuPresented(true)
        #expect(store.isMessagePanelVisible, "말풍선으로 연 대화가 홈으로 닫혔다")
        #expect(store.selectedMessagePeerID == "00000000-0000-0000-0000-0000000000a1")

        // 보낸이를 모르는 말풍선 → 콕 목록도 같다.
        store.closeMessagePanel()
        store.setMenuPresented(false)
        store.menuClosedAt = Date().addingTimeInterval(-600)
        store.openPokeListToPickAPeer()
        store.setMenuPresented(true)
        #expect(store.isPokePanelVisible, "말풍선으로 연 콕 목록이 홈으로 닫혔다")

        // 팝오버 안에서 연 화면은 그대로 5분 규칙을 따른다(닫힌 시각을 지우지 않는다).
        store.setMenuPresented(false)
        let closedAt = Date().addingTimeInterval(-600)
        store.menuClosedAt = closedAt
        store.isMenuPresented = true
        store.keepPanelOpenedWhileMenuClosed()
        #expect(store.menuClosedAt == closedAt)
    }

    // 반박 검증(C3): 홈으로 돌려보내며 콕 목록이 안 열려 있어도 `closePokePanel()` 을 불러 마지막 메시지를 소비했고,
    // 콕 목록에서 들어간 울트라 화면은 [뒤로]용 닫기가 콕 목록을 되살려 홈이 아니었다.
    @Test func 홈으로_가도_마지막_메시지는_남고_울트라는_콕_목록을_되살리지_않는다() {
        let store = c3Store()
        let message = ReceivedMessage(id: "m-c3", fromName: "영식", body: "밥?", createdAt: Date())
        store.lastShownMessage = message
        store.isShopPanelVisible = true
        store.menuClosedAt = Date().addingTimeInterval(-600)
        #expect(store.returnHomeIfClosedLong())
        #expect(!store.isShopPanelVisible)
        #expect(store.lastShownMessage == message, "본 적 없는 마지막 메시지를 홈으로 가며 지웠다")

        store.openUltraPanel(from: .poke)
        #expect(store.isUltraPanelVisible)
        store.menuClosedAt = Date().addingTimeInterval(-600)
        #expect(store.returnHomeIfClosedLong())
        #expect(!store.isUltraPanelVisible)
        #expect(!store.isPokePanelVisible, "홈으로 갔는데 콕 목록이 떴다")
    }

    // 반박 검증(C3): 기다림이 시간으로 끝날 때 큐를 보지 않고 '못 보냈다'고 했다 — 보내기 Task 는 큐를 비운 뒤에도
    // 그룹 현황 새로 받기 · 앞선 박자를 기다리느라 늦게 끝난다. 그때 다 보냈는데 '연결되면 다시 눌러 주세요'가 섰다.
    @Test func 보내기가_늦게_끝나도_큐가_비었으면_보낸_것이다() async {
        let store = c3Store()
        let item = PendingWorkItem(id: UUID(), operation: .stop(durationSeconds: 60), sessionID: UUID().uuidString.lowercased(),
                                   sessionStartedAt: Date().addingTimeInterval(-60), endedAt: Date(),
                                   ownerUserID: store.session?.userID)
        store.pendingItems = [item]
        // 깨움 게이트가 이 보내기를 붙잡는다(시간 안에 끝나지 않는다).
        let gate = Task<Void, Never> { try? await Task.sleep(for: .seconds(5)) }
        store.wakeGateTask = gate
        // 그 사이 다른 길(주기 박자)이 큐를 다 보냈다.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            store.pendingItems = []
        }
        let drained = await store.drainPendingWork(timeout: 1)
        gate.cancel()
        store.wakeGateTask = nil
        #expect(drained, "다 보냈는데 못 보냈다고 했다")
    }

    // MARK: 근무 밖 메시지 말풍선(§3 h6 acct-3)

    @Test func 근무_밖_메시지_말풍선을_누르면_그_대화가_열린다() {
        var now = Date(timeIntervalSince1970: 130_000)
        let engine = ReactionEngine(clock: { now })
        let store = c3Store()
        let controller = CheckOverlayController(
            store: store, notificationCenter: NotificationCenter(), engine: engine,
            defaults: CheckTestScratch.defaults("ux3-c3-overlay"), workspaceNotifications: nil
        )
        store.snapshot = WorkStatusSnapshot(status: .offWork, elapsedSeconds: 0)
        controller.updateWorking(false)
        var opens = 0
        controller.onOpenMessages = { opens += 1 }
        // 누를 수 있는 것은 '도착' 꼴 말풍선(긴 글 — ✉️ … 메시지 도착!)이다(근무 중과 같은 판정).
        let arrival = CheckOverlayController.messageBubbleText(name: "이유성", body: String(repeating: "가", count: 200))
        #expect(OverlayMessageBubble.isArrival(arrival))
        let before = controller.panel.frame
        // peek 전에는 눌리지 않는다.
        #expect(!controller.handlePeekBubbleClick(at: NSPoint(x: before.minX + 20, y: before.maxY - 20)))
        controller.presentReward(.poked(bubbleText: arrival))
        // peek 가 창을 제자리(우상단)로 옮긴 뒤의 자리로 잰다.
        let frame = controller.panel.frame
        let onBubble = NSPoint(x: frame.minX + 20, y: frame.maxY - 20)
        #expect(controller.isPeekArmed)
        #expect(!controller.shouldBeVisible, "근무 밖인데 정상 표시가 됐다")
        engine.greetingText = arrival
        // 말풍선 위로 오면 클릭을 받고, 벗어나면 다시 통과.
        controller.updatePeekBubbleHitThrough(at: onBubble)
        #expect(!controller.panel.ignoresMouseEvents)
        controller.updatePeekBubbleHitThrough(at: NSPoint(x: frame.midX, y: frame.minY + 5))
        #expect(controller.panel.ignoresMouseEvents)
        #expect(controller.handlePeekBubbleClick(at: onBubble))
        #expect(opens == 1)
        now = now.addingTimeInterval(1)
    }

    // MARK: 제보(decl-11)

    @Test func 제보_진단_안내는_한_줄_글자_수는_900자를_넘을_때만() throws {
        let store = c3Store()
        store.isFeedbackPanelVisible = true
        #expect(FeedbackText.autoAttachShort == "진단 정보가 함께 가요")
        // 몰래 보내지 않는다는 약속 전문은 그대로 있다(ⓘ 말풍선).
        #expect(store.feedbackAutoAttachNotice.hasSuffix("정보가 함께 전송돼요"))
        #expect(!FeedbackComposer.isCounterWarning("짧은 글"))
        #expect(FeedbackComposer.isCounterWarning(String(repeating: "가", count: 901)))
        func panel() -> some View {
            CheckFeedbackView(store: store, rendersPlainTextEditor: true, clipsOverflowInsteadOfScroll: true,
                              now: Date(timeIntervalSince1970: 1_797_660_000), onBack: {})
                .frame(width: FeedbackPanelLayout.contentWidth + 24)
                .background(CheckTheme.background)
        }
        store.feedbackDraft = "메뉴바 점이 안 꺼져요"
        try c3Shoot("feedback-compose", panel())
        store.feedbackDraft = String(repeating: "가", count: 950)
        try c3Shoot("feedback-compose-long", panel())
    }

    // MARK: 업데이트 막기(decl-20)

    @Test func 막기_화면은_제목_안심_한_줄_업데이트_실패했을_때만_직접_받기() throws {
        let refused = try #require({ () -> UpdateBlock? in
            if case .blocked(let block) = UpdateGate.decide(
                myBuild: 142,
                release: {
                    var release = ClientRelease(status: "ok", platform: "macos", minBuild: 150, latestBuild: 150)
                    release.latestVersion = "0.4.7"
                    return release
                }(),
                bootstrap: nil,
                refusal: .init(message: UpdateGate.defaultMessage(for: .macos), at: Date(timeIntervalSince1970: 0))
            ) { return block }
            return nil
        }())
        #expect(!UpdateRequiredText.showsMessage(for: refused), "제목과 같은 '메뉴에서 …' 줄이 남았다")
        #expect(UpdateRequiredText.keepsData == "기록과 루비는 그대로예요")
        #expect(UpdateRequiredText.updateHelp(refused.latestVersion) == "새 버전 0.4.7")
        func runner() -> UpdateRunner {
            UpdateRunner(fileExists: { _ in false }, isWritable: { _ in true }, bundlePath: "/Applications/aing-check.app",
                         currentBuild: 142, clearState: { _ in }, spawn: { _ in false }, spawnDMG: { _ in false })
        }
        let idle = runner()
        #expect(!UpdateRequiredText.showsFallback(idle))
        let failed = runner()
        failed.runUpgrade()
        #expect(UpdateRequiredText.showsFallback(failed))
        let normal = try c3Shoot("update-required", CheckUpdateRequiredView(block: refused, runner: idle, onQuit: {}))
        let afterFail = try c3Shoot("update-required-failed", CheckUpdateRequiredView(block: refused, runner: failed, onQuit: {}))
        #expect(afterFail.height > normal.height, "실패했는데 [직접 받기] · 실패 줄이 안 붙었다")
    }
}
