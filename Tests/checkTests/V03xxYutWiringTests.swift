import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 아잉 윷놀이 — **창 밖 표면 배선**(YUT/SPEC.md §4 다음 몫: 초대 말풍선 · 팝오버 배너 · 메뉴바 점 · 확성기 미루기 · 따라잡기 · 차단 거울).
// 마작 · 알까기 배선 시험과 같은 꼴이다: "그 문이 공용 파일에 꽂혀 있는가"를 소스 계약(주석 걷기 → 공백 접기 → 글자 그대로)으로 재고,
// 소스 계약이 모양만 잰다는 한계를 메우려고 **부르는 자리의 결과**를 같이 잰다. 결과 단언마다 **값 하나만 바꾼 기준선**을 함께 둔다.
// 윷놀이 줄은 모두 알까기 줄 **뒤**다.
//
// 각 시험의 첫 줄 주석은 **"없으면 어떤 결함이 초록으로 통과하는가"** 다(관례).

private let ywMe = "0a1b0000-0000-4000-8000-0000000000aa"
private let ywHostID = "0a1b0000-0000-4000-8000-0000000000b1"
private let ywFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/yut-rpc")

private func ywCollapsed(_ source: String) -> String {
    source.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}

private func ywCount(_ needle: String, in source: String) -> Int {
    source.components(separatedBy: needle).count - 1
}

/// Sources/check(+CheckCore) 파일을 주석 걷고 공백 접어 읽는다.
private func ywMac(_ name: String) throws -> String {
    ywCollapsed(V0317ShopTests.stripped(try V0317ShopTests.source(name)))
}

private func ywBetween(_ source: String, _ start: String, _ end: String) -> String? {
    guard let head = source.range(of: start),
          let tail = source.range(of: end, range: head.upperBound..<source.endIndex) else { return nil }
    return String(source[head.lowerBound..<tail.lowerBound])
}

private func ywDecode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(contentsOf: ywFolder.appendingPathComponent("\(name).json")))
}

private func ywState(_ name: String) throws -> YutMatchState {
    try #require(try ywDecode(YutActionResponse.self, name).state)
}

/// 받은 초대 한 줄(방장 민수 · 1:1). 만료는 **이 기기 시계** 기준 몇 초 뒤.
private func ywRoom(_ id: String, expiresIn seconds: TimeInterval = 540, hostID: String = ywHostID) -> YutRoom {
    YutRoom(id: id, isPublic: false, seatsMax: 2, teams: false, host: YutPerson(userId: hostID, displayName: "민수"),
            joinedCount: 1, expiresAtMs: (Date().timeIntervalSince1970 + seconds) * 1_000)
}

private func ywLobby(_ invites: [YutRoom]) -> YutLobbyResponse {
    YutLobbyResponse(status: .ok, invites: invites, publicRooms: [], users: [])
}

@MainActor
private func ywDefaults(_ name: String) -> UserDefaults {
    let path = CheckTestScratch.suitePath(named: name)
    let defaults = UserDefaults(suiteName: path)!
    defaults.removePersistentDomain(forName: path)
    return defaults
}

@MainActor
private func ywStore(_ name: String) -> WorkTimerStore {
    WorkTimerStore(environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"], defaults: ywDefaults(name),
                   workspaceNotifications: nil)
}

private struct YWError: Error {}

@MainActor
private final class YWHost: GomokuStoreHost {
    var session: SupabaseSession?
    var sessionGeneration = 0
    let service: SupabaseWorkService
    var realtimeState: RealtimeState = .idle(.disabled)
    var rubyBalance: Int?

    init(service: SupabaseWorkService) {
        self.service = service
        session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: ywMe)
    }

    func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        guard let session else { throw YWError() }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

@MainActor
private enum YWRetention { static var hosts: [YWHost] = [] }

/// 스텁 서버(`yut_lobby` 만 답한다)에 붙은 윷놀이 스토어와 그 호스트 이름(부른 횟수는 `GomokuStubProtocol.count` 로 센다).
@MainActor
private func ywStubbedYut(_ label: String, body: String) -> (YutStore, String) {
    let host = "yut-wiring-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { rpc, _, _ in
        rpc == "yut_lobby" ? GomokuStubProtocol.Reply(status: 200, body: body) : nil
    }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let owner = YWHost(service: service)
    YWRetention.hosts.append(owner)
    let store = YutStore()
    store.attach(host: owner)
    store.pollStepSeconds = 3_600
    store.practiceDelaySeconds = 3_600
    return (store, host)
}

/// 서버 시각 T0 의 로비 원문 — 살아 있는 초대 하나(10분 뒤 만료) · 이미 만료된 초대 하나.
private let ywT0Ms: Double = 1_800_000_000_000
private let ywLobbyBody = """
{"status":"ok","server_now_ms":\(Int(ywT0Ms)),"invites":[
 {"id":"r-live","status":"forming","is_public":false,"seats_max":2,"teams":false,"joined_count":1,
  "host":{"user_id":"\(ywHostID)","display_name":"민수"},"expires_at_ms":\(Int(ywT0Ms + 600_000))},
 {"id":"r-old","status":"forming","is_public":false,"seats_max":2,"teams":false,"joined_count":1,
  "host":{"user_id":"\(ywHostID)","display_name":"민수"},"expires_at_ms":\(Int(ywT0Ms - 1_000))}
],"public_rooms":[],"users":[]}
"""

/// 팝오버 높이를 재는 스토어. `teamless` 면 무소속 화면(헤더 카드 없이 배너가 맨 위에 선다).
@MainActor
private func ywMenuStore(teamless: Bool) -> WorkTimerStore {
    let store = ywStore(teamless ? "v03xx-yut-wiring-menu-teamless" : "v03xx-yut-wiring-menu")
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: ywMe)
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
private func ywOverlay() -> (ReactionEngine, CheckOverlayController, WorkTimerStore) {
    let store = ywStore("v03xx-yut-wiring-overlay")
    let engine = ReactionEngine(clock: { Date(timeIntervalSince1970: 900_000) })
    let controller = CheckOverlayController(
        store: store, notificationCenter: NotificationCenter(), engine: engine,
        defaults: ywDefaults("v03xx-yut-wiring-overlay"), workspaceNotifications: nil)
    return (engine, controller, store)
}

@MainActor
private func ywBitmap(_ view: some View) throws -> NSBitmapImageRep {
    guard let bitmap = CheckRenderSettle.bitmap(view.fixedSize(), scale: 2) else { throw YWError() }
    return bitmap
}

@MainActor
@Suite("아잉 윷놀이 창 밖 표면 배선", .serialized)
struct V03xxYutWiringTests {
    // MARK: 스토어 — 받은 초대 한 출처

    /// 없으면: 만료된 초대가 로비를 다시 받기 전까지 점 · 배너 · 말풍선에 남고, 같은 초대가 로비를 받을 때마다 말풍선으로 다시 뜨고,
    /// 이미 만료된 초대도 말풍선이 한 번 뜬다(스토어가 목록을 그대로 건네면 화면 시험은 초록이다).
    @Test
    func theLobbyAnnouncesEachLiveInviteOnceAndDropsExpiredOnes() async throws {
        let (store, host) = ywStubbedYut("announce", body: ywLobbyBody)
        func calls() -> Int { GomokuStubProtocol.count(host: host, rpc: "yut_lobby") }
        let t0 = Date(timeIntervalSince1970: ywT0Ms / 1_000)
        store.clock = { t0 }
        var heard: [String] = []
        store.onInviteArrived = { heard.append($0.id) }
        await store.refreshLobby()
        #expect(calls() == 1)
        #expect(store.visibleInvites.map(\.id) == ["r-live"], "만료된 초대가 목록에 남았다")
        #expect(heard == ["r-live"], "만료된 초대도 말풍선으로 알렸거나 살아 있는 초대를 안 알렸다: \(heard)")
        await store.refreshLobby()
        #expect(calls() == 2)
        #expect(heard == ["r-live"], "같은 초대를 로비를 받을 때마다 다시 알린다")
        // 시계가 만료를 지나면 스토어가 스스로 걷는다(★ 기준선: 지나기 전에는 남아 있다).
        #expect(store.hasIncomingInvite)
        store.clock = { t0.addingTimeInterval(601) }
        store.pruneExpiredInvites()
        #expect(!store.hasIncomingInvite && store.visibleInvites.isEmpty, "만료된 초대가 점 · 배너에 남는다")
        store.reset()
    }

    /// 없으면: 창을 열지 않고 두면 만료된 초대의 메뉴바 점이 다음 로비 조회(팝오버 열기 · 신호)까지 켜진 채 남는다 — 스토어가 만료 시각에
    /// 스스로 깨어나야 한다.
    @Test
    func anInviteDropsOnItsOwnWhenItsRoomExpires() async throws {
        let store = YutStore()
        store.lobby = ywLobby([ywRoom("r-soon", expiresIn: 0.3), ywRoom("r-later")])
        store.pruneExpiredInvites()
        // ★ 기준선: 만료 전에는 둘 다 보인다.
        #expect(store.visibleInvites.map(\.id) == ["r-soon", "r-later"])
        try await Task.sleep(for: .seconds(1.2))
        #expect(store.visibleInvites.map(\.id) == ["r-later"], "만료 시각이 지나도 초대가 스스로 내려가지 않는다")
        store.reset()
    }

    /// 없으면: 방금 [참가]한 방의 초대가 다음 로비 조회 전까지 배너 · 점에 남고, 차단한 방장의 초대 · 공개 방 · 부를 사람이 서버가 다시
    /// 걸러 주기 전까지 그대로 보인다.
    @Test
    func seatedAndBlockedHostsAreHiddenFromEverySurface() throws {
        let store = YutStore()
        store.lobby = try ywDecode(YutLobbyResponse.self, "lobby")
        let invite = try #require(store.lobby?.invites?.first)
        // ★ 기준선: 앉기 전 · 차단 전에는 보인다.
        #expect(store.visibleInvites.map(\.id) == [invite.id])
        #expect(!store.visiblePublicRooms.isEmpty && !store.visibleUsers.isEmpty)
        store.applyState(try ywState("state_forming"))
        #expect(store.match?.id == invite.id)
        #expect(store.visibleInvites.isEmpty, "내가 앉은 방의 초대가 남았다")

        let blocked = YutStore()
        blocked.lobby = try ywDecode(YutLobbyResponse.self, "lobby")
        let host = try #require(invite.host?.userId?.lowercased())
        blocked.hiddenPeerIDs = [host]
        #expect(blocked.visibleInvites.isEmpty, "차단한 방장의 초대가 남았다")
        let roomHosts = Set((blocked.lobby?.publicRooms ?? []).compactMap { $0.host?.userId?.lowercased() })
        #expect(blocked.visiblePublicRooms.allSatisfy { !blocked.hiddenPeerIDs.contains(($0.host?.userId ?? "").lowercased()) })
        if roomHosts.contains(host) { #expect(blocked.visiblePublicRooms.count < (blocked.lobby?.publicRooms ?? []).count) }
        #expect(!blocked.visibleUsers.contains { $0.userId?.lowercased() == host })
    }

    /// 없으면(결과): 소유자가 차단 거울을 빠뜨려 차단한 사람의 초대가 배너 · 말풍선 · 점에 남는다 — 스토어 시험은 초록이다.
    @Test
    func theRealOwnerMirrorsBlocksIntoTheYutStore() throws {
        let store = ywStore("v03xx-yut-wiring-owner")
        #expect(store.yut.host as AnyObject? === store, "소유자가 자신을 호스트로 넘기지 않았다")
        // ★ 기준선: 차단 전에는 비어 있다.
        #expect(store.yut.hiddenPeerIDs.isEmpty)
        store.blockHiddenPeerIDs = [ywHostID.uppercased()]
        #expect(store.yut.hiddenPeerIDs == [ywHostID], "차단 거울이 윷놀이 스토어에 (소문자로) 닿지 않는다")
        store.blockHiddenPeerIDs = []
        #expect(store.yut.hiddenPeerIDs.isEmpty)
        let owner = try ywMac("WorkTimerStore.swift")
        #expect(owner.contains("if alkkagi.hiddenPeerIDs != blockHiddenPeerIDs { alkkagi.hiddenPeerIDs = blockHiddenPeerIDs } "
                                + "let yutHidden = Set(blockHiddenPeerIDs.map { $0.lowercased() })"), "차단 거울이 알까기 뒤가 아니다")
    }

    // MARK: 따라잡기 · 팝오버 열기

    /// 없으면: 소켓이 끊긴 사이(또는 뚜껑을 닫아 둔 사이) 온 초대를 창을 열 때까지 모르고, 팝오버를 열어도 초대 배너가 안 선다 —
    /// 윷놀이 폴링은 창이 보일 때만 돈다.
    @Test
    func joinWakeAndPopoverOpenEachCatchUpTheYutLobby() async throws {
        let realtime = try ywMac("WorkTimerStoreRealtime.swift")
        #expect(realtime.contains("alkkagi.realtimeDidJoin() yut.realtimeDidJoin()"), "조인 따라잡기가 윷놀이를 모른다")
        #expect(realtime.contains("if case .didWake = event, !realtime.transportAvailable { alkkagi.systemDidWake() } "
                                    + "if case .didWake = event, !realtime.transportAvailable { yut.systemDidWake() }"),
                "전송자 없는 맥의 깨어남이 별도 블록으로 윷놀이를 안 본다")
        let owner = try ywMac("WorkTimerStore.swift")
        #expect(owner.contains("alkkagi.refreshLobbyIfStale() yut.refreshLobbyIfStale()"), "팝오버 열기가 윷놀이 로비를 안 본다")

        // 결과: 조인 · 깨어남은 초인종과 같은 조회 한 번(창이 닫혀 있어도).
        let (store, host) = ywStubbedYut("catchup", body: ywLobbyBody)
        func calls() -> Int { GomokuStubProtocol.count(host: host, rpc: "yut_lobby") }
        store.clock = { Date(timeIntervalSince1970: ywT0Ms / 1_000) }
        #expect(!store.isWindowVisible)
        store.realtimeDidJoin()
        for _ in 0..<100 where calls() < 1 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(calls() == 1, "조인 따라잡기가 로비를 안 부른다")
        try await Task.sleep(for: .milliseconds(50))
        store.systemDidWake()
        for _ in 0..<100 where calls() < 2 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(calls() == 2, "깨어남이 로비를 안 부른다")
        for _ in 0..<100 where !store.hasIncomingInvite { try await Task.sleep(for: .milliseconds(20)) }
        #expect(store.hasIncomingInvite)
        try await Task.sleep(for: .milliseconds(100))
        // ★ 기준선: 팝오버 스로틀 — 방금 받았으면 다시 부르지 않는다.
        store.refreshLobbyIfStale()
        try await Task.sleep(for: .milliseconds(150))
        #expect(calls() == 2, "방금 받은 로비를 팝오버가 또 부른다")
        store.reset()
    }

    // MARK: 메뉴바 점

    /// 없으면: 세 자리(앱 인자 · 라벨 칸 · dotReasons) 중 하나만 빠져도 컴파일 · 시험이 초록인데 점만 안 켜진다(기본값 false).
    @Test
    func theMenuBarDotLightsForAYutInvite() throws {
        let app = try ywMac("CheckApp.swift")
        #expect(app.contains("hasAlkkagiInvite: appDelegate.store.alkkagi.visibleIncoming != nil, "
                                + "hasYutInvite: appDelegate.store.yut.hasIncomingInvite"),
                "메뉴바 라벨이 윷놀이 초대를 스토어가 걷은 목록으로 안 읽는다")
        let menu = try ywMac("CheckMenuView.swift")
        #expect(menu.contains("var hasYutInvite: Bool = false"))
        #expect(menu.contains("alkkagiInvite: hasAlkkagiInvite, yutInvite: hasYutInvite"))

        let store = ywStore("v03xx-yut-wiring-dot")
        let off = WorkStatusSnapshot(status: .offWork, elapsedSeconds: 0)
        func label() -> MenuBarStatusLabel {
            MenuBarStatusLabel(snapshot: off, title: "오프", hasYutInvite: store.yut.hasIncomingInvite)
        }
        // ★ 기준선: 초대가 없으면 점이 없다.
        #expect(label().dotReasons.isEmpty)
        store.yut.lobby = ywLobby([ywRoom("r-dot")])
        #expect(label().dotReasons == MenuBarDotReasons(yutInvite: true))
        #expect(label().dotReasons.accessibilityDescription == "아잉 윷놀이 초대")
        #expect(MenuBarDotReasons.yutInviteText == YutInviteText.dotReason)
        // 차단한 방장의 초대는 점을 내린다(소유자의 차단 거울을 지나 스토어까지).
        store.blockHiddenPeerIDs = [ywHostID]
        #expect(label().dotReasons.isEmpty, "차단한 사람의 윷놀이 초대에 점이 남았다")
        store.blockHiddenPeerIDs = []
        #expect(!label().dotReasons.isEmpty, "기준선: 차단을 풀면 다시 선다")
        store.yut.lobby = nil
        // 말하는 순서: 알까기 뒤.
        #expect(MenuBarDotReasons(alkkagiInvite: true, yutInvite: true).accessibilityDescription
                    == "\(AlkkagiText.dotReason) · \(YutInviteText.dotReason)")
    }

    // MARK: 팝오버 배너(두 자리)

    /// 없으면: 배너가 한 자리(무소속 · 머리 카드 아래)에만 꽂히거나 우선순위 · 높이 switch 에 빠져 팝오버가 잘린다. 스토어가 걷기 전
    /// 목록(`lobby.invites`)을 읽으면 방금 참가한 방의 배너가 남는다.
    @Test
    func thePopoverShowsTheYutInviteBannerInBothSpots() throws {
        let menu = try ywMac("CheckMenuView.swift")
        #expect(menu.contains("if store.isSignedIn, alkkagiBannerInvite != nil { return .alkkagiInvite } "
                                + "if store.isSignedIn, yutBannerInvite != nil { return .yutInvite }"))
        #expect(menu.contains("case alkkagiInvite case yutInvite"))
        #expect(menu.contains("case .yutInvite: return Self.yutInviteBannerHeight"))
        #expect(CheckMenuView.yutInviteBannerHeight == 92)
        #expect(menu.contains("previewYutInvite ?? store.yut.visibleInvites.first"))
        #expect(!menu.contains("store.yut.lobby?.invites"), "배너가 스토어가 걷기 전 목록을 읽는다")
        #expect(ywCount("alkkagiInviteBanner yutInviteBanner", in: menu) == 2, "두 자리(무소속 · 머리 카드 아래) 모두 알까기 배너 뒤가 아니다")
        let join = try #require(ywBetween(menu, "private func joinYutInvite(_ room: YutRoom) {", "private func declineYutInvite("))
        #expect(join.contains("await yut.join(roomID: room.id) yut.openWindow() WindowTopAnchor.dismissMenuPopover()"),
                "[참가] 뒤 창을 먼저 열고 팝오버를 나중에 닫지 않는다")

        for teamless in [false, true] {
            let store = ywMenuStore(teamless: teamless)
            let without = try ywBitmap(CheckMenuView(store: store))
            store.yut.lobby = try ywDecode(YutLobbyResponse.self, "lobby")
            let with = try ywBitmap(CheckMenuView(store: store))
            let grew = Double(with.pixelsHigh - without.pixelsHigh) / 2
            print("[배너] 아잉 윷놀이 배너(\(teamless ? "무소속" : "팀")) 높이 \(grew)pt (예산 \(CheckMenuView.yutInviteBannerHeight)pt)")
            #expect(with.pixelsHigh > without.pixelsHigh, "\(teamless ? "무소속" : "팀") 화면에 윷놀이 배너가 안 그려진다")
            #expect(abs(grew - Double(CheckMenuView.yutInviteBannerHeight)) < 24,
                    "배너 높이 예산(\(CheckMenuView.yutInviteBannerHeight)pt)과 실제(\(grew)pt)가 크게 다르다")
            if !teamless { MiniGameSnapshots.save(with, name: "7-menu-banner.png", sub: "yut") }
            // ★ 기준선: 그 방에 이미 앉았으면 배너가 없다(같은 높이).
            store.yut.applyState(try ywState("state_forming"))
            let seated = try ywBitmap(CheckMenuView(store: store))
            #expect(seated.pixelsHigh == without.pixelsHigh, "앉은 방의 초대 배너가 그려졌다")
            store.yut.reset()
        }
    }

    // MARK: 캐릭터 말풍선

    /// 없으면: 창을 닫아 둔 사람은 초대를 모르고(방 TTL 10분), 몸체 히트테스트가 말풍선을 놓치면 클릭이 뒤 앱으로 새고, 클릭 자리가
    /// 없으면 눌러도 창이 안 열린다. 첫 건 한 칸만 살아 있다고 보면 둘째 초대가 큐에서 조용히 지워진다.
    @Test
    func theOverlayCarriesYutInviteBubbles() throws {
        let raw = try CheckCoreSourceLayout.joinedSplitSource("CheckOverlayWindow.swift")
        #expect(raw.contains("// MARK: - 아잉 윷놀이 말풍선"))
        let overlay = ywCollapsed(V0317ShopTests.stripped(raw))
        #expect(overlay.contains("if let rect = alkkagiInviteBubbleScreenRect(), rect.contains(screenPoint) { return true } "
                                    + "if let rect = yutInviteBubbleScreenRect(), rect.contains(screenPoint) { return true }"),
                "몸체 히트테스트가 윷놀이 말풍선을 모른다")
        #expect(overlay.contains("if let rect = yutInviteBubbleScreenRect(), rect.contains(location), "
                                    + "let matchID = yutBubbleMatchID() { onOpenYut?(matchID) return }"), "말풍선을 눌러도 창이 안 열린다")
        #expect(overlay.contains("let alive = Set(yut.visibleInvites.map(\\.id))"), "목록 전체로 살아 있음을 보지 않는다")
        #expect(overlay.contains("YutInviteText.bubbleText(name: room.host?.name)"))
        let long = YutInviteText.bubbleText(name: String(repeating: "가", count: 40))
        #expect(OverlayMessageBubble.fitsCapsule(long) && long.contains("아잉 윷놀이"), "긴 이름에서 말풍선 문구가 캡슐을 넘친다: \(long)")
        let short = YutInviteText.bubbleText(name: "민수")
        #expect(short == "민수님이 아잉 윷놀이 방에 초대했어요", "짧은 이름 말풍선: \(short)")
        #expect(!short.contains("루비") && !short.contains("💎"), "루비를 걸지 않는 게임의 말풍선에 루비가 섰다")
        #expect(YutInviteText.bubbleText(name: "  ").hasPrefix(YutNoticeText.someone), "빈 이름이 그대로 나간다")
    }

    /// 없으면(결과): 둘째 초대가 큐에서 지워지거나, 처리된(스토어에서 사라진) · 만료된 초대가 뒤늦게 뜨거나, 배선 전에 클릭 자리가 생긴다.
    @Test
    func twoLiveYutInvitesBothReachTheCharacter() throws {
        let (engine, controller, store) = ywOverlay()
        defer {
            controller.clearYutInvites()
            controller.updateWorking(false)
        }
        let first = ywRoom("room-1"), second = ywRoom("room-2")
        store.yut.lobby = ywLobby([first, second])
        controller.enqueueYutInvite(first)
        controller.enqueueYutInvite(first)
        controller.enqueueYutInvite(second)
        #expect(controller.yutInviteQueue.map(\.id) == ["room-1", "room-2"], "같은 초대가 두 번 들어갔다")
        #expect(controller.showNextYutInviteBubble())
        #expect(engine.greetingText == YutInviteText.bubbleText(name: "민수"))
        #expect(controller.yutInviteQueue.map(\.id) == ["room-2"], "살아 있는 둘째 초대가 큐에서 지워졌다")
        #expect(controller.yutInviteBubbleScreenRect() == nil, "배선 전인데 클릭 자리가 생겼다")
        controller.onOpenYut = { _ in }
        #expect(controller.yutBubbleMatchID() == "room-1", "말풍선을 눌러도 그 방의 창을 열 수 없다")
        engine.greetingText = nil
        #expect(controller.yutBubbleMatchID() == nil, "말풍선이 내려간 뒤에도 클릭 자리가 남는다")
        // 처리된(스토어에서 사라진) 초대는 뒤늦게 뜨지 않는다 — 기준선: 위와 같은 큐인데 스토어 목록만 비었다.
        store.yut.lobby = ywLobby([])
        #expect(controller.showNextYutInviteBubble() == false)
        #expect(controller.yutInviteQueue.isEmpty, "이미 처리된 초대가 뒤늦게 말풍선으로 뜬다")
        // 시간이 지난 초대도 뜨지 않는다(스토어 타이머가 걷기 전의 틈).
        let late = ywRoom("late", expiresIn: -1)
        store.yut.lobby = ywLobby([late])
        controller.enqueueYutInvite(late)
        #expect(controller.showNextYutInviteBubble() == false && controller.yutInviteQueue.isEmpty)
        store.yut.lobby = nil
    }

    // MARK: 앱 배선

    /// 없으면: 스토어 쪽 문이 옵셔널이라 `?.` 가 삼켜 말풍선이 안 오고(onInviteArrived), 눌러도 창이 안 열리고(onOpenYut), 로그아웃해도
    /// 앞 계정의 초대 말풍선이 큐에 남는다. 컴파일 · 스토어 시험은 초록이다.
    @Test
    func theAppWiresEveryYutDoor() throws {
        let app = try ywMac("CheckApp.swift")
        #expect(app.contains("wireAlkkagi() wireYut() wireTug() wireHillDuel() wireBumpSoccer() wireMegaphoneBanner()"), "wireYut() 이 알까기 뒤 · 줄다리기 앞이 아니다")
        let body = try #require(ywBetween(app, "private func wireYut() {", "static func closeRummyWindow() {"))
        for line in [
            "yut.presentWindow = { CheckYutWindowController.shared.show() }",
            "yut.dismissWindow = { CheckYutWindowController.shared.close() }",
            "yut.onInviteArrived = { [weak self] room in self?.overlayController?.enqueueYutInvite(room) }",
            "yut.onAttention = { [weak self] attention in self?.overlayController?.enqueueYutAttention(attention) }",
            "overlayController?.onOpenYut = { [weak self] _ in self?.store.yut.openWindow() }",
            "CheckYutWindowController.shared.close() self?.overlayController?.clearYutInvites() }.start()",
        ] {
            #expect(body.contains(line), "wireYut 에 없다: \(line)")
        }
    }

    // MARK: 판 시작 · 내 차례 말풍선

    /// 없으면: 창을 닫아 둔(또는 다른 창에 가린) 사람은 방장이 시작한 것도, 내 차례가 온 것도 모른다 — 한 결정 30초가 지나면 서버가
    /// 대신 던지다가 자리 비움으로 넘긴다. 창이 보이는데도 말풍선을 내면 화면과 캐릭터가 같은 말을 두 번 한다.
    @Test
    func yutStartAndMyTurnSpeakOnlyWhileTheWindowIsAway() throws {
        let store = ywStore("v03xx-yut-wiring-attention")
        let yut = store.yut
        defer { yut.reset() }
        var heard: [YutAttention] = []
        yut.onAttention = { heard.append($0) }
        let started = try ywState("start")              // seq 1 · 내 자리 0 · 차례 0(나)
        var theirs = started
        theirs.seq = 2
        theirs.turnSeat = 1                              // 상대 차례
        let mine = try ywState("state_move_mine")       // seq 3 · 다시 내 차례
        let opponent = YutStore.opponentName(in: started)
        #expect(!opponent.isEmpty, "1:1 상대 이름을 못 읽는다")

        // 창이 닫혀 있다 — 판 시작 한 번, 상대 차례에선 조용, 내 차례로 들어설 때 한 번.
        yut.applyState(try ywState("state_forming"))
        #expect(heard.isEmpty, "모이는 방에서 말풍선이 섰다")
        yut.applyState(started)
        #expect(heard == [YutAttention(kind: .matchStarted, matchID: started.id, opponentName: opponent)])
        yut.applyState(started)
        #expect(heard.count == 1, "같은 판 시작을 두 번 알렸다")
        yut.applyState(theirs)
        #expect(heard.count == 1, "상대 차례에 말풍선이 섰다")
        yut.applyState(mine)
        #expect(heard.last == YutAttention(kind: .myTurn, matchID: mine.id, opponentName: opponent) && heard.count == 2)
        #expect(yut.attentionIsCurrent(heard[1]), "막 온 내 차례 알림이 사실이 아니라고 본다")

        // ★ 기준선: 창이 보이고 안 가려졌으면 같은 흐름에서 말하지 않는다 — 가리면 다시 말한다.
        yut.reset()
        heard = []
        yut.windowDidShow()
        yut.applyState(started)
        yut.applyState(theirs)
        yut.applyState(mine)
        #expect(heard.isEmpty, "창이 보이는데 말풍선을 냈다")
        #expect(!yut.attentionIsCurrent(YutAttention(kind: .myTurn, matchID: mine.id, opponentName: "")),
                "창이 보이는데 차례 알림이 사실로 남는다")
        var theirsAgain = mine
        theirsAgain.seq = 4
        theirsAgain.turnSeat = 1
        var mineAgain = mine
        mineAgain.seq = 5
        yut.windowOcclusionDidChange(visible: false)
        yut.applyState(theirsAgain)
        yut.applyState(mineAgain)
        #expect(heard.map(\.kind) == [.myTurn], "가린 창 뒤에서 내 차례를 안 알린다")
        yut.windowDidHide()
    }

    /// 없으면(결과): 끝난 판 · 지나간 차례의 말풍선이 뒤늦게 뜨거나, 눌러도 그 판 창이 안 열린다.
    @Test
    func aYutAttentionBubbleOpensTheWindowAndStaleOnesAreDropped() throws {
        let (engine, controller, store) = ywOverlay()
        defer {
            controller.clearYutInvites()
            controller.updateWorking(false)
            store.yut.reset()
        }
        let started = try ywState("start")
        store.yut.applyState(started)
        let opponent = YutStore.opponentName(in: started)
        let attention = YutAttention(kind: .matchStarted, matchID: started.id, opponentName: opponent)
        controller.enqueueYutAttention(attention)
        #expect(controller.showPendingYutAttentionBubble())
        #expect(engine.greetingText == CheckOverlayController.yutAttentionBubbleText(attention))
        #expect(engine.greetingText?.contains("시작") == true)
        controller.onOpenYut = { _ in }
        #expect(controller.yutBubbleMatchID() == started.id, "시작 말풍선을 눌러도 그 판 창을 열 수 없다")
        engine.greetingText = nil
        // 끝난 판의 알림은 버린다(기준선: 진행 중일 때는 위에서 떴다).
        store.yut.applyState(try ywState("state_finished"))
        controller.enqueueYutAttention(YutAttention(kind: .myTurn, matchID: started.id, opponentName: opponent))
        #expect(controller.showPendingYutAttentionBubble() == false)
        #expect(controller.pendingYutAttention == nil, "사실이 아닌 알림이 큐에 남았다")
        // 문구: 긴 이름도 캡슐 안 · 빈 이름은 이름 없는 꼴 · 루비 없음.
        for kind in [YutAttention.Kind.matchStarted, .myTurn] {
            let long = CheckOverlayController.yutAttentionBubbleText(
                YutAttention(kind: kind, matchID: "m", opponentName: String(repeating: "가", count: 40)))
            #expect(OverlayMessageBubble.fitsCapsule(long), "긴 이름 말풍선이 넘친다: \(long)")
            let bare = CheckOverlayController.yutAttentionBubbleText(YutAttention(kind: kind, matchID: "m", opponentName: ""))
            #expect(bare.contains("윷놀이") && !bare.contains("님"), "빈 이름 꼴: \(bare)")
            #expect(!long.contains("루비"))
        }
    }

    // MARK: 확성기

    /// 없으면: 판 중에 확성기 배너가 말판 위로 떠 15초 결정을 가린다 — 배너 시험은 윷놀이를 모르니 초록이다. 연습판까지 미루면 혼자 두는
    /// 동안 확성기가 영영 안 선다.
    @Test
    func theMegaphoneBannerWaitsForAYutMatchWithMySeat() throws {
        let src = try ywMac("WorkTimerStoreMegaphoneBanner.swift")
        #expect(src.contains("alkkagiLive: alkkagi.defersMegaphoneBanner) || yut.defersMegaphoneBanner"))
        let store = ywStore("v03xx-yut-wiring-megaphone")
        // ★ 기준선: 판이 없으면 미루지 않는다.
        #expect(!store.yut.defersMegaphoneBanner && !store.isMegaphoneBannerDeferred)
        store.yut.applyState(try ywState("state_forming"))
        #expect(!store.yut.defersMegaphoneBanner, "아직 모이는 방인데 확성기를 미룬다")
        store.yut.applyState(try ywState("state_move_mine"))
        #expect(store.yut.defersMegaphoneBanner && store.isMegaphoneBannerDeferred, "진행 판에서 확성기를 안 미룬다")
        store.yut.reset()
        #expect(!store.isMegaphoneBannerDeferred)
        store.yut.practiceRoll = { 3 }
        store.yut.startPractice()
        #expect(store.yut.isPractice && !store.isMegaphoneBannerDeferred, "연습판에서 확성기를 미룬다")
        store.yut.reset()
    }
}
