import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
import WebKit
@testable import check
@testable import CheckCore

// 산타 보스전 맥 실제 화면(12-21 · 대표 #d_DsRR0MIxBrlY "세 기기 만들기로 넘어가기").
//  · 미션 화면: '크리스마스 이벤트' 묶음 맨 위에 산타 줄 하나(순록 줄 위) · 창은 안 자란다 · 잡은 뒤 부제가 바뀐다.
//  · 게임 창: 실제 컨트롤러(SantaBossWindowController) · 번들 santa-boss.html · 스텁 서버로 상태 → 시작 → 잡기 한 바퀴.
// 창은 시험 알파 0(CheckPanelVisibility) · 마우스 통과 — 대표 화면에 보이지도, 클릭을 가로채지도 않는다.
// 증거 PNG 는 CHECK_SANTA_BOSS_RENDER_DIR 이 있을 때만 쓴다(결재 카드용).
//
// 없으면 어떤 결함이 초록으로 지나가는가:
//  · 줄이 서버 상태를 받고도 안 선다 · 순록 줄 아래에 선다 · 창이 자란다 → `missionPanel`.
//  · 웹이 ready 를 보내도 앱이 boot 를 안 준다(처음 화면에 '맥' 조작 글이 안 뜬다) → `gameWindowRoundTrip`.
//  · 시작 표를 안 쥐어 잡기에 bad_token 을 보낸다 · 통계 키가 바뀐다 · 잡은 뒤 줄이 '잡았어요'로 안 바뀐다 → `gameWindowRoundTrip`.

private let sbRenderDir: URL? = ProcessInfo.processInfo.environment["CHECK_SANTA_BOSS_RENDER_DIR"]
    .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }

func sbSave(_ png: Data?, _ name: String) {
    guard let dir = sbRenderDir, let png else { return }
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try? png.write(to: dir.appendingPathComponent(name))
}

func sbPNG(_ bitmap: NSBitmapImageRep) -> Data? { bitmap.representation(using: .png, properties: [:]) }

enum SBFixture {
    static let key = SantaBoss.eventKey
    static func state(owned: Bool = false, tries: Int = 0, extra: String = "") -> String {
        #"{"key":"\#(key)","state":"open","off":false,"character_id":"aing_santa","starts_at":"2026-12-22T00:00:00+09:00","ends_at":"2027-01-05T00:00:00+09:00","owned":\#(owned),"tries":\#(tries),"needs_update":false,"min_protocol":15,"server_now":"2026-12-22T12:00:00+09:00"\#(extra)}"#
    }
    static let stateOK = state(extra: #","status":"ok""#)
    static let startOK = state(tries: 1, extra: #","status":"ok","token":"tok-santa-1","expires_at":"2026-12-22T12:30:00+09:00""#)
    static let clearOK = state(owned: true, tries: 1,
                               extra: #","status":"ok","claimed_now":[{"key":"\#(key)","character_id":"aing_santa"}]"#)
    static let decodedOpen = SantaBossWire.parse(Data(stateOK.utf8))!.state
    static let decodedOwned = SantaBossWire.parse(Data(state(owned: true, tries: 3, extra: #","status":"ok""#).utf8))!.state
}

@MainActor
func sbRenderStore(events: [String], santa: SantaBossState?, function: String = #function, line: Int = #line) throws -> WorkTimerStore {
    let tag = "sb-render-L\(line)"
    let home = CheckTestScratch.directory("token-\(tag)", function: function)
    let tokens = TokenUsageStore(
        defaults: CheckTestScratch.defaults("token-\(tag)", function: function),
        homeDirectory: home.appendingPathComponent("home", isDirectory: true),
        cacheURL: home.appendingPathComponent("cache.json", isDirectory: false)
    )
    let host = "sb-silent-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { _, _, _ in .init(body: "[]", delay: 600) }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let store = WorkTimerStore(service: service,
                               environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                               defaults: CheckTestScratch.defaults(tag, function: function),
                               tokenUsage: tokens)
    store.isMenuPresented = true
    store.hasActivatedStoredSession = true
    store.membershipConfirmed = true
    store.lastTeamStatusAt = Date()
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "00000000-0000-0000-0000-000000000002")
    store.displayNow = Date(timeIntervalSince1970: 1_781_000_000)
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.teamName = "아잉팀"
    store.snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: 3_600, pendingSync: false)
    store.ultraBalance = 3
    store.rubyBalance = 1234
    store.missions = [V0356Fixture.lap]
    store.missionsLoaded = true
    store.streakDays = 9
    store.achievements = try ReindeerEventMissionPanelTests.status(events: events)
    store.santaBossState = santa
    store.isMissionPanelVisible = true
    V0354CoreStub.retain(store)
    return store
}

@MainActor
func sbBitmap(_ view: some View) throws -> NSBitmapImageRep {
    try #require(CheckRenderSettle.bitmap(view.fixedSize(), scale: 2))
}

/// 두 그림의 첫 갈림 줄(pt). 같으면 nil.
func sbFirstDiffRow(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> CGFloat? {
    guard a.pixelsWide == b.pixelsWide, let da = a.bitmapData, let db = b.bitmapData else { return 0 }
    let rows = min(a.pixelsHigh, b.pixelsHigh)
    let bytes = min(a.bytesPerRow, b.bytesPerRow)
    for y in 0..<rows where memcmp(da + y * a.bytesPerRow, db + y * b.bytesPerRow, bytes) != 0 {
        return CGFloat(y) / 2
    }
    return a.pixelsHigh == b.pixelsHigh ? nil : CGFloat(rows) / 2
}

@MainActor
@Suite(.serialized) struct SantaBossMacScreensTests {
    @Test("미션 화면 — 산타 줄은 '크리스마스 이벤트' 맨 위(순록 줄 위) · 창은 안 자란다 · 잡은 뒤 부제가 바뀐다 · 상태 없으면 그림 그대로")
    func missionPanel() throws {
        let reindeer = [ReindeerEventMissionStoreTests.open]
        let none = try sbBitmap(CheckMenuView(store: try sbRenderStore(events: reindeer, santa: nil), previewClipsOverflowList: true))
        let again = try sbBitmap(CheckMenuView(store: try sbRenderStore(events: reindeer, santa: nil), previewClipsOverflowList: true))
        #expect(sbFirstDiffRow(none, again) == nil, "대조군 실패 — 같은 입력에 다른 그림")

        let openStore = try sbRenderStore(events: reindeer, santa: SBFixture.decodedOpen)
        #expect(openStore.santaBossRow != nil, "열린 상태인데 줄 모형이 없다")
        let open = try sbBitmap(CheckMenuView(store: openStore, previewClipsOverflowList: true))
        let owned = try sbBitmap(CheckMenuView(store: try sbRenderStore(events: reindeer, santa: SBFixture.decodedOwned),
                                               previewClipsOverflowList: true))
        #expect(open.pixelsHigh == none.pixelsHigh, "산타 줄 때문에 창이 자랐다(\(none.pixelsHigh / 2) → \(open.pixelsHigh / 2)pt)")
        #expect(CGFloat(open.pixelsHigh) / 2 <= 700)
        let top = try #require(sbFirstDiffRow(none, open), "산타 줄이 안 그려졌다")
        // 순록만 있는 그림과 첫 갈림은 묶음 첫 줄 안(머리 20 + 8 아래 56pt) — 산타 줄이 순록 줄 자리(맨 위)에 서고 순록은 한 칸 내려간다.
        // (두 줄의 카드 테두리는 같아 첫 갈림은 줄 꼭대기가 아니라 아이콘 · 제목 높이다.)
        let reindeerOnly = try sbBitmap(CheckMenuView(store: try sbRenderStore(events: [], santa: nil), previewClipsOverflowList: true))
        let sectionTop = try #require(sbFirstDiffRow(reindeerOnly, none), "순록 묶음이 안 그려졌다")
        #expect(top > sectionTop && top - sectionTop < 20 + 8 + 56, "산타 줄이 묶음 맨 위가 아니다(묶음 \(sectionTop)pt · 산타 \(top)pt)")
        #expect(sbFirstDiffRow(open, owned) != nil, "잡은 뒤에도 줄이 같다")

        // 서버가 꺼 둔(off) 행사는 줄이 없다 — 순록만 있는 그림과 같다(스위치 santa_boss 는 SantaBossEventTests.entryRule).
        var offState = SBFixture.decodedOpen
        offState.off = true
        let offStore = try sbRenderStore(events: reindeer, santa: offState)
        #expect(offStore.santaBossRow == nil)
        #expect(sbFirstDiffRow(none, try sbBitmap(CheckMenuView(store: offStore, previewClipsOverflowList: true))) == nil)

        let row = try sbBitmap(SantaBossRowView(row: try #require(openStore.santaBossRow)).frame(width: 292)
            .padding(12).background(Color(red: 14 / 255, green: 16 / 255, blue: 48 / 255))
            .environment(\.colorScheme, .dark))
        sbSave(sbPNG(open), "mac-1-missions.png")
        sbSave(sbPNG(owned), "mac-2-missions-owned.png")
        sbSave(sbPNG(row), "mac-0-row.png")
        print("[santa-boss] 묶음 \(sectionTop)pt · 산타 줄 \(top)pt · 창 \(open.pixelsHigh / 2)pt")
    }

    @Test("게임 창 — 실제 컨트롤러 · 번들 파일: ready→boot(맥) · [도전]→시작 표 · 잡기→같은 표 · 통계 넷 · 줄이 '잡았어요'로")
    func gameWindowRoundTrip() async throws {
        await SantaBossWindowTurn.take()
        defer { SantaBossWindowTurn.release() }
        let host = V0355WeeklyStoreTests.host("santa-boss-window")
        GomokuStubProtocol.register(host: host) { rpc, _, _ in
            switch rpc {
            case "event_boss_state": return .init(body: SBFixture.stateOK)
            case "event_boss_start": return .init(body: SBFixture.startOK)
            case "event_boss_clear": return .init(body: SBFixture.clearOK)
            default: return nil
            }
        }
        let store = V0355WeeklyStoreTests.store(host: host, label: "santa-boss-window",
                                                clock: V0355Clock(Date(timeIntervalSince1970: 1_798_340_400)))
        await store.refreshSantaBossState()?.value
        #expect(store.santaBossState?.phase == .open)
        #expect(store.santaBossRow?.owned == false)

        let controller = SantaBossWindowController.shared
        controller.show(store: store)
        defer { controller.close() }
        let web = try #require(controller.webView)
        controller.window?.ignoresMouseEvents = true

        // 1) 처음 화면 — 웹 ready → 앱 boot(platform mac · 터치 아님 · 기간 글).
        #expect(await sbWait(web, "window.__xg && __xg.cfg().platform === 'mac'"), "boot 가 안 왔다")
        // 첫 화면은 그림 · 글꼴이 다 준비된 뒤에 선다(0.4.12) — 그 전의 시작은 버려진다.
        #expect(await sbWait(web, "__xg.st().phase === 'ready'"), "첫 화면이 안 섰다")
        #expect(await sbEval(web, "__xg.cfg().touch") as? Bool == false)
        #expect(await sbEval(web, "__xg.cfg().until") as? String == "1월 4일까지")
        try await sbShot(web, "mac-3-ready.png")

        // 2) [도전] → 앱이 event_boss_start → started ok → 판.
        _ = await sbEval(web, "__xg.act(); 0")
        #expect(await sbWait(web, "__xg.st().phase === 'play'"), "시작 답이 판으로 안 이어졌다")
        #expect(GomokuStubProtocol.count(host: host, rpc: "event_boss_start") == 1)
        _ = await sbEval(web, "__xg.god(true); for (let i = 0; i < 150; i++) { if (__xg.paused()) __xg.act(); if (i % 9 === 0) __xg.act(); __xg.setPtr(330 + i); __xg.step(1/60); } __xg.draw(); 0")
        try await sbShot(web, "mac-4-play.png")

        // 3) 잡기 — 마지막 한 방 → 잡기 연출 → 앱이 같은 표로 event_boss_clear → cleared ok → '산타 아잉이를 잡았어요!'.
        _ = await sbEval(web, """
            __xg.setHp(1); __xg.setFt(47);
            for (let i = 0; i < 1200 && __xg.st().phase === 'play'; i++) { if (__xg.paused()) __xg.act(); __xg.setPtr(__xg.st().bx); if (i % 6 === 0) __xg.act(); __xg.step(1/60); }
            for (let i = 0; i < 40; i++) __xg.step(1/60);
            __xg.draw(); __xg.st().phase
            """)
        #expect(await sbEval(web, "__xg.st().phase") as? String == "capture")
        try await sbShot(web, "mac-5-capture.png")
        #expect(await sbWaitStub(host, "event_boss_clear"), "잡기 호출이 안 나갔다")
        _ = await sbEval(web, "for (let i = 0; i < 200; i++) __xg.step(1/60); __xg.draw(); 0")
        #expect(await sbWait(web, "__xg.st().phase === 'won' && !!__xg.clr() && __xg.clr().status === 'ok'"), "잡기 답이 웹에 안 왔다")
        _ = await sbEval(web, "for (let i = 0; i < 60; i++) __xg.step(1/60); __xg.draw(); 0")
        try await sbShot(web, "mac-6-won.png")
        let clear = try #require(GomokuStubProtocol.calls(host: host, rpc: "event_boss_clear").first?.json)
        #expect(clear["p_token"] as? String == "tok-santa-1", "시작 표가 아닌 표로 잡았다")
        #expect(clear["p_key"] as? String == SantaBoss.eventKey && clear["p_protocol"] as? Int == ShopWire.santaBossProtocol)
        #expect(Set((clear["p_stats"] as? [String: Any] ?? [:]).keys) == ["hits", "shots", "hearts", "client_ms"])
        #expect(store.santaBossRow?.owned == true, "잡은 뒤 줄이 '잡았어요'로 안 바뀌었다")

        // 4) 다시 도전 → 하트를 다 잃으면 진 화면.
        let before = await sbEval(web, "JSON.stringify({p: __xg.st().phase, paused: __xg.paused(), clk: __xg.st().clk})")
        print("[santa-boss] 다시 도전 앞 \(String(describing: before))")
        _ = await sbEval(web, "if (__xg.paused()) __xg.act(); __xg.act(); 0")
        #expect(await sbWait(web, "__xg.st().phase === 'play'"), "다시 도전이 판으로 안 이어졌다")
        #expect(GomokuStubProtocol.count(host: host, rpc: "event_boss_start") == 2)
        _ = await sbEval(web, """
            __xg.god(false); __xg.setHearts(1);
            for (let i = 0; i < 6000 && __xg.st().phase === 'play'; i++) { if (__xg.paused()) __xg.act(); if (i % 300 === 0) __xg.force('rain'); __xg.setPtr(400); __xg.step(1/60); }
            for (let i = 0; i < 90; i++) __xg.step(1/60);
            __xg.draw(); 0
            """)
        #expect(await sbEval(web, "__xg.st().phase") as? String == "lost")
        try await sbShot(web, "mac-7-lost.png")
    }
}

@MainActor
private func sbEval(_ web: WKWebView, _ script: String) async -> Any? {
    try? await web.evaluateJavaScript(script)
}

@MainActor
private func sbWait(_ web: WKWebView, _ condition: String, seconds: Double = 30) async -> Bool {
    let started = Date()
    let deadline = started.addingTimeInterval(seconds)
    var polls = 0
    while Date() < deadline {
        polls += 1
        if await sbEval(web, "!!(\(condition))") as? Bool == true { return true }
        try? await Task.sleep(for: .milliseconds(50))
    }
    let state = await sbEval(web, "JSON.stringify({p: __xg.st().phase, paused: __xg.paused(), cfg: __xg.cfg(), clr: __xg.clr(), msg: __xg.msg()})")
    print("[santa-boss] 기다림 실패 \(condition) · \(polls)회 · \(Int(Date().timeIntervalSince(started)))초 · 상태 \(String(describing: state))")
    return false
}

@MainActor
private func sbWaitStub(_ host: String, _ rpc: String, seconds: Double = 10) async -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        if GomokuStubProtocol.count(host: host, rpc: rpc) > 0 { return true }
        try? await Task.sleep(for: .milliseconds(50))
    }
    return false
}

@MainActor
private func sbShot(_ web: WKWebView, _ name: String) async throws {
    guard sbRenderDir != nil else { return }
    _ = await sbEval(web, "__xg.draw(); 0")
    let config = WKSnapshotConfiguration()
    config.afterScreenUpdates = true
    let image = try await web.takeSnapshot(configuration: config)
    guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return }
    sbSave(sbPNG(rep), name)
}
