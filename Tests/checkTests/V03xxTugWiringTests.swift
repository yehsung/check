import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 아잉 줄다리기 — **창 밖 표면 · 앱 배선**(tug/SPEC.md §3: 신청 말풍선 · 팝오버 배너 · 메뉴바 점 · 확성기 미루기 · 따라잡기 · 차단 거울 ·
// 초인종 길 · 사이드바 문 · 스페이스 키). 윷 · 알까기 배선 시험과 같은 꼴: 공용 파일에 꽂혀 있는가를 소스 계약(주석 걷기 → 공백 접기 →
// 글자 그대로)으로 재고, 부르는 자리의 **결과**를 같이 잰다. 결과 단언마다 값 하나만 바꾼 기준선을 둔다. 줄다리기 줄은 모두 알까기 줄 **뒤**다.
// 각 시험의 첫 줄 주석은 **"없으면 어떤 결함이 초록으로 통과하는가"** 다(관례).

private let twMe = "0a1b0000-0000-4000-8000-0000000000aa"
private let twPeer = "0a1b0000-0000-4000-8000-0000000000b1"
private let twFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/tug-rpc")

private func twCollapsed(_ source: String) -> String {
    source.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}

private func twCount(_ needle: String, in source: String) -> Int {
    source.components(separatedBy: needle).count - 1
}

private func twMac(_ name: String) throws -> String {
    twCollapsed(V0317ShopTests.stripped(try V0317ShopTests.source(name)))
}

private func twBetween(_ source: String, _ start: String, _ end: String) -> String? {
    guard let head = source.range(of: start),
          let tail = source.range(of: end, range: head.upperBound..<source.endIndex) else { return nil }
    return String(source[head.lowerBound..<tail.lowerBound])
}

private func twDecode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(contentsOf: twFolder.appendingPathComponent("\(name).json")))
}

/// 받은 신청 한 줄(보낸 사람 민수 · 판돈 3). 만료는 **이 기기 시계** 기준 몇 초 뒤.
private func twInvite(_ id: String, expiresIn seconds: TimeInterval = 50, from: String = twPeer) -> TugInviteRow {
    TugInviteRow(matchId: id, from: TugPeerRow(id: from, displayName: "민수"), stake: 3,
                 expiresAtMs: (Date().timeIntervalSince1970 + seconds) * 1_000)
}

private func twLobby(_ invites: [TugInviteRow]) -> TugLobbyResponse {
    TugLobbyResponse(status: .ok, stakes: [3, 5, 10], me: TugLobbyMe(incoming: invites), users: [])
}

/// 진행 중 판 하나(`invite` 와 같은 id 면 그 신청이 내 판이 된 것).
private func twActive(_ id: String) -> TugStatePayload {
    TugStatePayload(matchId: id, status: "active", stake: 3, serverNowMs: Date().timeIntervalSince1970 * 1000,
                    me: TugPlayerPayload(id: twMe, ready: false), opponent: TugPlayerPayload(id: twPeer, displayName: "민수"))
}

@MainActor
private func twDefaults(_ name: String) -> UserDefaults {
    let path = CheckTestScratch.suitePath(named: name)
    let defaults = UserDefaults(suiteName: path)!
    defaults.removePersistentDomain(forName: path)
    return defaults
}

@MainActor
private func twStore(_ name: String) -> WorkTimerStore {
    WorkTimerStore(environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"], defaults: twDefaults(name),
                   workspaceNotifications: nil)
}

private struct TWError: Error {}

@MainActor
private final class TWHost: GomokuStoreHost {
    var session: SupabaseSession?
    var sessionGeneration = 0
    let service: SupabaseWorkService
    var realtimeState: RealtimeState = .idle(.disabled)
    var rubyBalance: Int?

    init(service: SupabaseWorkService) {
        self.service = service
        session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: twMe)
    }

    func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        guard let session else { throw TWError() }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

@MainActor
private enum TWRetention { static var hosts: [TWHost] = [] }

@MainActor
private func twStubbedTug(_ label: String, body: String) -> (TugStore, String) {
    let host = "tug-wiring-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { rpc, _, _ in
        rpc == "tug_lobby" ? GomokuStubProtocol.Reply(status: 200, body: body) : nil
    }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let owner = TWHost(service: service)
    TWRetention.hosts.append(owner)
    let store = TugStore()
    store.attach(host: owner)
    store.loopStepSeconds = 3_600
    store.makeFrameChannel = { nil }
    return (store, host)
}

/// 서버 시각 T0 의 로비 원문 — 살아 있는 신청 하나(50초 뒤 만료) · 이미 만료된 신청 하나.
private let twT0Ms: Double = 1_800_000_000_000
private let twLobbyBody = """
{"status":"ok","server_now_ms":\(Int(twT0Ms)),"stakes":[3,5,10],"beats":41,"line":15,"duration_ms":20000,
 "me":{"ruby_balance":30,"incoming":[
  {"match_id":"m-live","from":{"id":"\(twPeer)","display_name":"민수"},"stake":3,"expires_at_ms":\(Int(twT0Ms + 50_000))},
  {"match_id":"m-old","from":{"id":"\(twPeer)","display_name":"민수"},"stake":3,"expires_at_ms":\(Int(twT0Ms - 1_000))}
 ],"outgoing":null},"users":[]}
"""

@MainActor
private func twMenuStore(teamless: Bool) -> WorkTimerStore {
    let store = twStore(teamless ? "v03xx-tug-wiring-menu-teamless" : "v03xx-tug-wiring-menu")
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: twMe)
    if !teamless {
        store.currentTeamID = "11111111-1111-1111-1111-111111111111"
        store.teamName = "아잉팀"
        store.teamMembers = (0..<3).map { index in
            TeamMemberStatus(id: "00000000-0000-0000-0000-0000000000d\(index)", name: "멤버\(index)", status: .offWork,
                             updatedAt: nil, currentSessionStartedAt: nil, weeklyDurationSeconds: 3_600)
        }
    }
    store.isMenuPresented = true
    return store
}

@MainActor
private func twOverlay() -> (ReactionEngine, CheckOverlayController, WorkTimerStore) {
    let store = twStore("v03xx-tug-wiring-overlay")
    let engine = ReactionEngine(clock: { Date(timeIntervalSince1970: 900_000) })
    let controller = CheckOverlayController(
        store: store, notificationCenter: NotificationCenter(), engine: engine,
        defaults: twDefaults("v03xx-tug-wiring-overlay"), workspaceNotifications: nil)
    return (engine, controller, store)
}

@MainActor
private func twBitmap(_ view: some View) throws -> NSBitmapImageRep {
    guard let bitmap = CheckRenderSettle.bitmap(view.fixedSize(), scale: 2) else { throw TWError() }
    return bitmap
}

@MainActor
@Suite("아잉 줄다리기 창 밖 표면 · 앱 배선", .serialized)
struct V03xxTugWiringTests {
    // MARK: 스토어 — 받은 신청 한 출처

    /// 없으면: 만료된 신청이 로비를 다시 받기 전까지 점 · 배너 · 말풍선에 남고, 같은 신청이 로비를 받을 때마다 말풍선으로 다시 뜬다.
    @Test
    func theLobbyAnnouncesEachLiveInviteOnceAndDropsExpiredOnes() async throws {
        let (store, host) = twStubbedTug("announce", body: twLobbyBody)
        func calls() -> Int { GomokuStubProtocol.count(host: host, rpc: "tug_lobby") }
        let t0 = Date(timeIntervalSince1970: twT0Ms / 1_000)
        store.clock = { t0 }
        var heard: [String] = []
        store.onInviteArrived = { heard.append($0.matchId) }
        await store.refreshLobby()
        #expect(calls() == 1)
        #expect(store.visibleInvites.map(\.matchId) == ["m-live"], "만료된 신청이 목록에 남았다")
        #expect(heard == ["m-live"], "만료된 신청도 알렸거나 살아 있는 신청을 안 알렸다: \(heard)")
        await store.refreshLobby()
        #expect(heard == ["m-live"], "같은 신청을 로비를 받을 때마다 다시 알린다")
        #expect(store.hasIncomingInvite)
        store.clock = { t0.addingTimeInterval(51) }
        store.pruneExpiredInvites()
        #expect(!store.hasIncomingInvite && store.visibleInvites.isEmpty, "만료된 신청이 점 · 배너에 남는다")
        store.reset()
    }

    /// 없으면: 창을 열지 않고 두면 만료된 신청의 메뉴바 점이 다음 로비 조회까지 켜진 채 남는다 — 스토어가 스스로 깨어나야 한다.
    @Test
    func anInviteDropsOnItsOwnWhenItExpires() async throws {
        let store = TugStore()
        store.lobby = twLobby([twInvite("m-soon", expiresIn: 0.3), twInvite("m-later")])
        store.pruneExpiredInvites()
        #expect(store.visibleInvites.map(\.matchId) == ["m-soon", "m-later"])
        try await Task.sleep(for: .seconds(1.2))
        #expect(store.visibleInvites.map(\.matchId) == ["m-later"], "만료 시각이 지나도 신청이 스스로 내려가지 않는다")
        store.reset()
    }

    /// 없으면: 방금 수락한 신청이 다음 로비 조회 전까지 배너 · 점에 남고, 차단한 사람의 신청 · 신청할 사람이 서버가 다시 걸러 주기 전까지 보인다.
    @Test
    func myMatchAndBlockedPeopleAreHiddenFromEverySurface() throws {
        let store = TugStore()
        store.makeFrameChannel = { nil }
        store.loopStepSeconds = 3_600
        store.lobby = TugLobbyResponse(status: .ok, me: TugLobbyMe(incoming: [twInvite("m-1")]),
                                       users: [TugUserRow(id: twPeer, displayName: "민수", capable: true)])
        #expect(store.visibleInvites.map(\.matchId) == ["m-1"] && store.visibleUsers.count == 1)
        store.applyState(twActive("m-1"))
        #expect(store.visibleInvites.isEmpty, "내 판이 된 신청이 남았다")
        store.reset()
        store.lobby = TugLobbyResponse(status: .ok, me: TugLobbyMe(incoming: [twInvite("m-2")]),
                                       users: [TugUserRow(id: twPeer, displayName: "민수", capable: true)])
        store.hiddenPeerIDs = [twPeer]
        #expect(store.visibleInvites.isEmpty && store.visibleUsers.isEmpty, "차단한 사람이 남았다")
    }

    /// 없으면(결과): 소유자가 차단 거울을 빠뜨려 차단한 사람의 신청이 배너 · 말풍선 · 점에 남는다.
    @Test
    func theRealOwnerMirrorsBlocksIntoTheTugStore() throws {
        let store = twStore("v03xx-tug-wiring-owner")
        #expect(store.tug.host as AnyObject? === store, "소유자가 자신을 호스트로 넘기지 않았다")
        #expect(store.tug.hiddenPeerIDs.isEmpty)
        store.blockHiddenPeerIDs = [twPeer.uppercased()]
        #expect(store.tug.hiddenPeerIDs == [twPeer], "차단 거울이 줄다리기 스토어에 (소문자로) 닿지 않는다")
        store.blockHiddenPeerIDs = []
        #expect(store.tug.hiddenPeerIDs.isEmpty)
        let owner = try twMac("WorkTimerStore.swift")
        #expect(owner.contains("if yut.hiddenPeerIDs != yutHidden { yut.hiddenPeerIDs = yutHidden } "
                                + "let tugHidden = Set(blockHiddenPeerIDs.map { $0.lowercased() })"), "차단 거울이 윷놀이 뒤가 아니다")
        #expect(owner.contains("tug.onMatchFinished = { [weak self] in self?.refreshAchievementsAfterGameResult(game: \"tug\") }"),
                "판 끝남이 일일 미션(daily_tug)을 안 당긴다")
        #expect(twCount("tug.reset()", in: owner) == 2, "로그아웃 · 계정 전환 두 길에서 줄다리기를 안 내린다")
    }

    // MARK: 초인종 · 따라잡기 · 팝오버 열기

    /// 없으면: 'tug' 초인종이 '모르는 이름' 갈래로 떨어져 take_pokes 가 한 번씩 더 나가고 판 상태는 한 번도 안 당긴다.
    @Test
    func theDoorbellRoutesToTheTugStore() throws {
        #expect(RealtimeLinkConstants.tugBroadcastEvent == TugWire.broadcastEvent && TugWire.broadcastEvent == "tug")
        let link = try twMac("RealtimeLink.swift")
        #expect(link.contains("if event == RealtimeLinkConstants.tugBroadcastEvent { return [.tugSignal] }"))
        let realtime = try twMac("WorkTimerStoreRealtime.swift")
        #expect(realtime.contains("case .tugSignal: tug.handleSignal()"), "초인종이 줄다리기 재조회로 안 간다")
    }

    /// 없으면: 소켓이 끊긴 사이(뚜껑을 닫아 둔 사이) 온 신청을 창을 열 때까지 모르고, 팝오버를 열어도 신청 배너가 안 선다.
    @Test
    func joinWakeAndPopoverOpenEachCatchUpTheTugLobby() async throws {
        let realtime = try twMac("WorkTimerStoreRealtime.swift")
        #expect(realtime.contains("yut.realtimeDidJoin() tug.realtimeDidJoin()"), "조인 따라잡기가 줄다리기를 모른다")
        #expect(realtime.contains("if case .didWake = event, !realtime.transportAvailable { yut.systemDidWake() } "
                                    + "if case .didWake = event, !realtime.transportAvailable { tug.systemDidWake() }"))
        let owner = try twMac("WorkTimerStore.swift")
        #expect(owner.contains("yut.refreshLobbyIfStale() tug.refreshLobbyIfStale()"), "팝오버 열기가 줄다리기 로비를 안 본다")

        let (store, host) = twStubbedTug("catchup", body: twLobbyBody)
        func calls() -> Int { GomokuStubProtocol.count(host: host, rpc: "tug_lobby") }
        store.clock = { Date(timeIntervalSince1970: twT0Ms / 1_000) }
        #expect(!store.isWindowVisible)
        store.realtimeDidJoin()
        for _ in 0..<100 where calls() < 1 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(calls() == 1, "조인 따라잡기가 로비를 안 부른다")
        let light = GomokuStubProtocol.calls(host: host, rpc: "tug_lobby")[0].json
        #expect(light["p_users"] as? Bool == false, "창이 닫혀 있으면 가벼운 로비(사람 목록 없이)")
        try await Task.sleep(for: .milliseconds(50))
        store.systemDidWake()
        for _ in 0..<100 where calls() < 2 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(calls() == 2, "깨어남이 로비를 안 부른다")
        for _ in 0..<100 where !store.hasIncomingInvite { try await Task.sleep(for: .milliseconds(20)) }
        #expect(store.hasIncomingInvite)
        try await Task.sleep(for: .milliseconds(100))
        store.refreshLobbyIfStale()
        try await Task.sleep(for: .milliseconds(150))
        #expect(calls() == 2, "방금 받은 로비를 팝오버가 또 부른다")
        store.reset()
    }

    // MARK: 메뉴바 점

    /// 없으면: 세 자리(앱 인자 · 라벨 칸 · dotReasons) 중 하나만 빠져도 컴파일 · 시험이 초록인데 점만 안 켜진다(기본값 false).
    @Test
    func theMenuBarDotLightsForATugInvite() throws {
        let app = try twMac("CheckApp.swift")
        #expect(app.contains("hasYutInvite: appDelegate.store.yut.hasIncomingInvite, "
                                + "hasTugInvite: appDelegate.store.tug.hasIncomingInvite"))
        let menu = try twMac("CheckMenuView.swift")
        #expect(menu.contains("var hasTugInvite: Bool = false"))
        #expect(menu.contains("alkkagiInvite: hasAlkkagiInvite, yutInvite: hasYutInvite, tugInvite: hasTugInvite"))

        let store = twStore("v03xx-tug-wiring-dot")
        let off = WorkStatusSnapshot(status: .offWork, elapsedSeconds: 0)
        func label() -> MenuBarStatusLabel {
            MenuBarStatusLabel(snapshot: off, title: "오프", hasTugInvite: store.tug.hasIncomingInvite)
        }
        #expect(label().dotReasons.isEmpty)
        store.tug.lobby = twLobby([twInvite("m-dot")])
        #expect(label().dotReasons == MenuBarDotReasons(tugInvite: true))
        #expect(label().dotReasons.accessibilityDescription == "아잉 줄다리기 신청")
        #expect(MenuBarDotReasons.tugInviteText == TugInviteText.dotReason)
        store.blockHiddenPeerIDs = [twPeer]
        #expect(label().dotReasons.isEmpty, "차단한 사람의 줄다리기 신청에 점이 남았다")
        store.blockHiddenPeerIDs = []
        #expect(!label().dotReasons.isEmpty, "기준선: 차단을 풀면 다시 선다")
        store.tug.lobby = nil
        #expect(MenuBarDotReasons(alkkagiInvite: true, tugInvite: true).accessibilityDescription
                    == "\(AlkkagiText.dotReason) · \(TugInviteText.dotReason)")
    }

    // MARK: 팝오버 배너(두 자리)

    /// 없으면: 배너가 한 자리에만 꽂히거나 우선순위 · 높이 switch 에 빠져 팝오버가 잘린다. [수락] 이 창을 안 열면 준비 보고가 안 나가 판이 무효가 된다.
    @Test
    func thePopoverShowsTheTugInviteBannerInBothSpots() throws {
        let menu = try twMac("CheckMenuView.swift")
        #expect(menu.contains("max(1, store.yut.visibleInvites.count))) } "
                                + "if let r = tugBannerInvite { out.append((.tugInvite,"))
        #expect(menu.contains("case yutInvite case tugInvite"))
        #expect(menu.contains("case .tugInvite: return inviteBannerHeight(stake: tugBannerInvite?.stake)"))
        #expect(CheckMenuView.tugInviteBannerHeight == 92)
        #expect(menu.contains("previewTugInvite ?? store.tug.visibleInvites.first"))
        #expect(twCount("yutInviteBanner tugInviteBanner", in: menu) == 2, "두 자리 모두 윷놀이 배너 뒤가 아니다")
        let join = try #require(twBetween(menu, "private func joinTugInvite(_ room: TugInviteRow) {", "private func declineTugInvite("))
        #expect(join.contains("await tug.respond(matchID: room.matchId, accept: true) tug.openWindow() WindowTopAnchor.dismissMenuPopover()"),
                "[수락] 뒤 창을 먼저 열고 팝오버를 나중에 닫지 않는다")

        for teamless in [false, true] {
            let store = twMenuStore(teamless: teamless)
            let without = try twBitmap(CheckMenuView(store: store))
            store.tug.lobby = try twDecode(TugLobbyResponse.self, "lobby")
            let with = try twBitmap(CheckMenuView(store: store))
            let grew = Double(with.pixelsHigh - without.pixelsHigh) / 2
            print("[배너] 아잉 줄다리기 배너(\(teamless ? "무소속" : "팀")) 높이 \(grew)pt (예산 \(CheckMenuView.tugInviteBannerHeight)pt)")
            #expect(with.pixelsHigh > without.pixelsHigh, "\(teamless ? "무소속" : "팀") 화면에 줄다리기 배너가 안 그려진다")
            #expect(abs(grew - Double(CheckMenuView.tugInviteBannerHeight)) < 24)
            if !teamless { MiniGameSnapshots.save(with, name: "7-menu-banner.png", sub: "tug") }
            store.tug.reset()
        }
    }

    // MARK: 캐릭터 말풍선

    /// 없으면: 창을 닫아 둔 사람은 신청(1분)을 모르고, 몸체 히트테스트가 말풍선을 놓치면 클릭이 뒤 앱으로 새고, 눌러도 창이 안 열린다.
    @Test
    func theOverlayCarriesTugInviteBubbles() throws {
        let raw = try CheckCoreSourceLayout.joinedSplitSource("CheckOverlayWindow.swift")
        #expect(raw.contains("// MARK: - 아잉 줄다리기 말풍선"))
        let overlay = twCollapsed(V0317ShopTests.stripped(raw))
        #expect(overlay.contains("if let rect = yutInviteBubbleScreenRect(), rect.contains(screenPoint) { return true } "
                                    + "if let rect = tugInviteBubbleScreenRect(), rect.contains(screenPoint) { return true }"))
        #expect(overlay.contains("if let rect = tugInviteBubbleScreenRect(), rect.contains(location), "
                                    + "let matchID = tugBubbleMatchID() { onOpenTug?(matchID) return }"))
        #expect(overlay.contains("let alive = Set(tug.visibleInvites.map(\\.matchId))"))
        #expect(overlay.contains("TugInviteText.bubbleText(name: room.from?.displayName)"))
        let long = TugInviteText.bubbleText(name: String(repeating: "가", count: 40))
        #expect(OverlayMessageBubble.fitsCapsule(long) && long.contains("아잉 줄다리기"), "긴 이름 말풍선이 캡슐을 넘친다: \(long)")
        #expect(TugInviteText.bubbleText(name: "민수") == "민수님이 아잉 줄다리기를 신청했어요")
        #expect(TugInviteText.bubbleText(name: "  ").hasPrefix(TugNoticeText.someone))
        #expect(!TugInviteText.bubbleText(name: "민수").contains("생존"), "이름에 '생존'을 붙이지 않는다(대표 결정)")
    }

    /// 없으면(결과): 둘째 신청이 큐에서 지워지거나, 처리된 · 만료된 신청이 뒤늦게 뜨거나, 배선 전에 클릭 자리가 생긴다.
    @Test
    func twoLiveTugInvitesBothReachTheCharacter() throws {
        let (engine, controller, store) = twOverlay()
        defer {
            controller.clearTugInvites()
            controller.updateWorking(false)
        }
        let first = twInvite("m-1"), second = twInvite("m-2")
        store.tug.lobby = twLobby([first, second])
        controller.enqueueTugInvite(first)
        controller.enqueueTugInvite(first)
        controller.enqueueTugInvite(second)
        #expect(controller.tugInviteQueue.map(\.matchId) == ["m-1", "m-2"], "같은 신청이 두 번 들어갔다")
        #expect(controller.showNextTugInviteBubble())
        #expect(engine.greetingText == TugInviteText.bubbleText(name: "민수"))
        #expect(controller.tugInviteQueue.map(\.matchId) == ["m-2"])
        #expect(controller.tugInviteBubbleScreenRect() == nil, "배선 전인데 클릭 자리가 생겼다")
        controller.onOpenTug = { _ in }
        #expect(controller.tugBubbleMatchID() == "m-1")
        engine.greetingText = nil
        #expect(controller.tugBubbleMatchID() == nil)
        store.tug.lobby = twLobby([])
        #expect(controller.showNextTugInviteBubble() == false && controller.tugInviteQueue.isEmpty, "처리된 신청이 뒤늦게 뜬다")
        let late = twInvite("late", expiresIn: -1)
        store.tug.lobby = twLobby([late])
        controller.enqueueTugInvite(late)
        #expect(controller.showNextTugInviteBubble() == false && controller.tugInviteQueue.isEmpty)
        store.tug.lobby = nil
    }

    // MARK: 앱 배선 · 사이드바 · 키

    /// 없으면: 스토어 쪽 문이 옵셔널이라 `?.` 가 삼켜 말풍선이 안 오고, 판이 서도 창이 안 떠 준비가 안 나가고(무효), 로그아웃해도 큐가 남는다.
    @Test
    func theAppWiresEveryTugDoor() throws {
        let app = try twMac("CheckApp.swift")
        #expect(app.contains("wireAlkkagi() wireYut() wireTug() wireHillDuel() wireBumpSoccer() wireMegaphoneBanner()"), "wireTug() 이 윷놀이 뒤 · 확성기 앞이 아니다")
        let body = try #require(twBetween(app, "private func wireTug() {", "static func closeRummyWindow() {"))
        for line in [
            "tug.presentWindow = { CheckTugWindowController.shared.show() }",
            "tug.dismissWindow = { CheckTugWindowController.shared.close() }",
            "CheckTugWindowController.shared.onClosed = { [weak self] byUser in self?.store.duelWindowDidClose(.tug, byUser: byUser) }",
            "tug.onInviteArrived = { [weak self] invite in self?.overlayController?.enqueueTugInvite(invite) }",
            "tug.onMatchStarted = { [weak tug] _ in tug?.openWindow() }",
            "overlayController?.onOpenTug = { [weak self] _ in self?.store.tug.openWindow() }",
            "CheckTugWindowController.shared.close() self?.overlayController?.clearTugInvites() }.start()",
        ] {
            #expect(body.contains(line), "wireTug 에 없다: \(line)")
        }
    }

    /// 없으면: 미니게임 창 사이드바에 문이 없어 창을 여는 길이 배너 · 말풍선뿐이고, 미니게임 키 모니터가 줄다리기 창의 스페이스를 먼저 삼킨다.
    @Test
    func theSidebarHasTheTenthDoorAndTheWindowIsRegistered() throws {
        // 열한째 문(언덕 드라이브 1:1 — 서버 문이 열려야 선다) · 열두째 문(아잉 박치기 축구)이 뒤에 붙었다 — 줄다리기는 열째 그대로다.
        #expect(MiniGameDuelDoor.allCases[9] == .tug && MiniGameDuelDoor.allCases.count == 13)  // 〔0.4.9〕 열셋째 문 아잉 탱크 1:1(서버 문)
        #expect(MiniGameDuelDoor.allCases.filter { !$0.needsServerDoor }.dropLast().last == .tug)
        #expect(MiniGameSpaceKey.standaloneWindowIDs.contains(CheckTugWindowController.frameAutosaveName))
        #expect(CheckTugWindowController.frameAutosaveName == "check.tug.window")
        #expect(MiniGameTugEntryButton.title == "아잉 줄다리기" && MiniGameTugEntryButton.help == TugNoticeText.sidebarHelp)
        #expect(NSImage(systemSymbolName: TugEntryIcon.resolved, accessibilityDescription: nil) != nil, "입구 아이콘이 빈 칸이다")
        #expect(MiniGameDuelInvites(tug: true)[.tug] && !MiniGameDuelInvites(alkkagi: true)[.tug])
    }

    /// 없으면: 스페이스를 누르고 있으면 키 반복이 자동 누르기가 되고(대표 결정 '자동 누르기 거르기'), 남의 창 · 로비의 스페이스를 빼앗는다.
    @Test
    func theSpaceKeyPullsOnlyOnFreshPressesInTheLiveTugWindow() {
        let space = MiniGameSpaceKey.spaceKeyCode
        func key(_ code: UInt16 = MiniGameSpaceKey.spaceKeyCode, up: Bool = false, repeating: Bool = false, modifier: Bool = false,
                 belongs: Bool = true, live: Bool = true) -> [Bool] {
            let r = TugKeyRule.handle(keyCode: code, isUp: up, isRepeat: repeating, hasModifier: modifier, belongs: belongs, live: live)
            return [r.consumed, r.pull]
        }
        #expect(key() == [true, true])
        #expect(key(repeating: true) == [true, false], "키 반복이 당기기가 됐다")
        #expect(key(up: true) == [true, false])
        #expect(key(belongs: false) == [false, false], "남의 창의 스페이스를 삼켰다")
        #expect(key(live: false) == [false, false], "로비 · 결과의 스페이스를 삼켰다")
        #expect(key(0) == [false, false])
        #expect(key(modifier: true) == [false, false])
        #expect(space == 49)
    }

    // MARK: 확성기

    /// 없으면: 판 중에 확성기 배너가 떠 박자를 가린다 — 배너 시험은 줄다리기를 모르니 초록이다.
    @Test
    func theMegaphoneBannerWaitsForATugGame() throws {
        let src = try twMac("WorkTimerStoreMegaphoneBanner.swift")
        #expect(src.contains("alkkagiLive: alkkagi.defersMegaphoneBanner) || yut.defersMegaphoneBanner || tug.defersMegaphoneBanner"))
        let store = twStore("v03xx-tug-wiring-megaphone")
        var up: TimeInterval = 0
        store.tug.uptime = { up }
        store.tug.makeFrameChannel = { nil }
        store.tug.loopStepSeconds = 3_600
        #expect(!store.tug.defersMegaphoneBanner && !store.isMegaphoneBannerDeferred)
        store.tug.startPractice()
        #expect(store.tug.defersMegaphoneBanner && store.isMegaphoneBannerDeferred, "카운트다운에 확성기를 안 미룬다")
        up = 30
        store.tug.tick()
        // 세 판 두 판(12-11) — 판 사이 쉼도 대결 중이다(확성기를 미룬다). 안 누르면 둘째 판도 지고 끝난다.
        #expect(store.tug.match?.isFinished == false && store.tug.defersMegaphoneBanner, "판 사이 쉼에 확성기를 안 미룬다")
        up = 30 + Double(TugRules.roundBreakMs) / 1000 + 21
        store.tug.tick()
        #expect(store.tug.match?.isFinished == true && !store.tug.defersMegaphoneBanner, "끝난 판에서도 미룬다")
        store.tug.reset()
        #expect(!store.isMegaphoneBannerDeferred)
    }
}
