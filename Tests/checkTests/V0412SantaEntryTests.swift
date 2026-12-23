import AppKit
import CryptoKit
import Foundation
import SwiftUI
import Testing
import WebKit
@testable import check
@testable import CheckCore

// 산타 보스전 들어가는 자리(0.4.12 · 대표 #d_oZNAjiajH8Vz): 팝오버 오른쪽 줄 [산타] 칸 · 상점 산타 칸 [도전] · 맥용 게임 파일(빠르기 240 #d_VVpiPVnhprGx).
//
// 없으면 초록으로 지나가는 결함:
//  · 행사가 끝났거나 서버가 껐는데 칸 · 단추가 남는다 · 빈자리가 남는다 · 칸을 눌러도 창이 안 열린다 → `rail` · `railPixels` · `shopBar`
//  · 근무 밖에서 끝난 행사가 칸에 굳는다 · 팝오버를 열 때마다 서버를 두드린다 → `menuRefresh`
//  · 느린 맥에서 첫 화면이 임시 그림(빨간 동그라미 · 기본 글꼴)으로 먼저 뜬다 · 그림 하나가 안 오면 영영 안 뜬다 · 뜨기 전 누름이 판을 시작한다 → `firstScreenWaits`
//  · 이름이 같은 폰용 게임 파일이 맥에 들어가 마우스 620 · 키보드 480 으로 돈다 → `macGameFile` · `realSpeed`

@MainActor
@Suite(.serialized) struct V0412SantaEntryTests {
    /// 맥용 게임 파일(만드는 곳: .claude/xmas-game-1221/stick-1223/mk-mac.py). 폰용은 39a2add4… 로 다르다.
    static let macGameSHA256 = "05ab51ac9fe96d73750285ae5d56aee6ceb71e2df277cbab14d5c1c9495a43e8"
    static let macSpeed = 240.0
    static let plainLabels = ["미니게임", "콕 / 메시지", "상점", "미션", "팀 현황", "내 기록", "제보", "설정"]
    static let santaLabels = ["미니게임", "콕 / 메시지", "상점", "미션", "팀 현황", "내 기록", "제보", "산타", "설정"]

    static func offState() -> SantaBossState {
        var state = SBFixture.decodedOpen
        state.off = true
        return state
    }

    static func endedState() -> SantaBossState {
        var state = SBFixture.decodedOpen
        state.phase = .ended
        return state
    }

    @Test("오른쪽 줄 — 열렸을 때만 [제보] 아래 [산타] · 잡은 뒤에도 남는다 · 끝남 · 꺼짐 · 모름이면 여덟 칸 · 누르면 게임 창")
    func rail() async throws {
        await SantaBossWindowTurn.take()
        defer { SantaBossWindowTurn.release() }
        let host = V0355WeeklyStoreTests.host("v0412-rail")
        GomokuStubProtocol.register(host: host) { rpc, _, _ in rpc == "event_boss_state" ? .init(body: SBFixture.stateOK) : nil }
        let store = V0355WeeklyStoreTests.store(host: host, label: "v0412-rail", clock: V0355Clock(V0355WeeklyStoreTests.t0))
        #expect(try V0356MissionRailTests.railButtons(store).map(\.label) == Self.plainLabels, "상태를 모르는데 [산타] 칸이 선다")
        for closed in [Self.offState(), Self.endedState()] {
            store.applySantaBoss(closed)
            #expect(try V0356MissionRailTests.railButtons(store).map(\.label) == Self.plainLabels, "닫힌 행사인데 [산타] 칸이 선다")
        }
        for open in [SBFixture.decodedOpen, SBFixture.decodedOwned] {
            store.applySantaBoss(open)
            #expect(try V0356MissionRailTests.railButtons(store).map(\.label) == Self.santaLabels)
        }
        let controller = SantaBossWindowController.shared
        defer { controller.close() }
        try #require(!controller.isOpen, "전제: 게임 창이 닫혀 있다")
        let tap = try #require(try V0356MissionRailTests.railButtons(store).first { $0.label == "산타" }?.action, "[산타] 칸에 동작이 없다")
        tap()
        #expect(controller.isOpen, "[산타] 칸을 눌러도 게임 창이 안 열린다")
    }

    @Test("오른쪽 줄 그림 — 짧은 화면은 정확히 한 칸(51pt)만 자란다 · 얼굴이 그려진다 · 이름이 다른 칸과 같은 줄 · 끝나면 예전 그림 그대로")
    func railPixels() throws {
        func home(_ santa: SantaBossState?) throws -> NSBitmapImageRep {
            let store = try sbRenderStore(events: [], santa: santa)
            store.isMissionPanelVisible = false
            return try sbBitmap(CheckMenuView(store: store, previewClipsOverflowList: true))
        }
        let none = try home(nil), open = try home(SBFixture.decodedOpen), off = try home(Self.offState())
        #expect(sbFirstDiffRow(none, off) == nil, "서버가 꺼 두었는데 팝오버 그림이 다르다")
        #expect(CGFloat(none.pixelsHigh) / 2 == CheckMenuSideRail.contentHeight + 24, "전제: 레일이 높이를 정하는 짧은 화면")
        #expect(CGFloat(open.pixelsHigh) / 2 == CheckMenuSideRail.contentHeight(santa: true) + 24,
                "[산타] 칸까지 센 높이와 실제 창(\(open.pixelsHigh / 2)pt)이 다르다")
        #expect(CheckMenuSideRail.contentHeight(santa: true) - CheckMenuSideRail.contentHeight == 51)

        // [산타] 칸 = 위에서 여덟째(0부터 7). 아이콘 줄의 산타 빨강과, 이름의 바닥이 바로 위 [제보] 칸과 같은 자리인지 본다.
        let left = 12 + CheckMenuView.contentColumnWidth + 10
        func cellTop(_ index: Int) -> CGFloat { 12 + CGFloat(index) * (CheckMenuSideRail.buttonHeight + CheckMenuSideRail.buttonSpacing) }
        func color(_ x: Int, _ y: Int) -> (r: Double, g: Double, b: Double) {
            guard let c = open.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return (0, 0, 0) }
            return (c.redComponent, c.greenComponent, c.blueComponent)
        }
        func red(_ index: Int) -> Int {
            var count = 0
            for y in Int(cellTop(index) * 2)..<Int((cellTop(index) + 32) * 2) {
                for x in Int(left * 2)..<Int((left + CheckMenuSideRail.width) * 2) {
                    let c = color(x, y)
                    if c.r > 0.6, c.g < 0.35, c.b < 0.35 { count += 1 }
                }
            }
            return count
        }
        #expect(red(7) > 150, "[산타] 칸에 산타 얼굴이 안 그려졌다(빨강 \(red(7))화소)")
        #expect(red(6) == 0, "대조군: [제보] 칸엔 빨강이 없다")
        /// 이름 글자의 맨 아래 줄(칸 꼭대기부터 pt). 테두리(바닥 2pt)는 뺀다.
        func labelBottom(_ index: Int) -> CGFloat? {
            let top = Int(cellTop(index) * 2)
            for y in stride(from: top + Int((CheckMenuSideRail.buttonHeight - 2) * 2), to: top + 60, by: -1) {
                for x in Int((left + 8) * 2)..<Int((left + CheckMenuSideRail.width - 8) * 2) {
                    let c = color(x, y)
                    if c.r > 0.55, c.g > 0.55, c.b > 0.55 { return CGFloat(y - top) / 2 }
                }
            }
            return nil
        }
        let santa = try #require(labelBottom(7), "[산타] 이름이 안 그려졌다"), other = try #require(labelBottom(6))
        #expect(abs(santa - other) <= 1.5, "[산타] 이름이 다른 칸과 어긋난 줄에 있다(\(santa) · \(other)pt)")
        sbSave(sbPNG(open), "mac-3-rail.png")
        sbSave(sbPNG(none), "mac-3-rail-none.png")
        print("[v0412] 짧은 홈 \(none.pixelsHigh / 2) → \(open.pixelsHigh / 2)pt · 얼굴 빨강 \(red(7)) · 이름 바닥 \(santa) · \(other)")
    }

    @Test("상점 — 잠긴 산타 칸은 행사가 열렸을 때 [도전], 아니면 예전처럼 [미션 ›] · 다른 미션 칸과 가진 산타는 그대로")
    func shopBar() throws {
        func bar(_ id: String, owned: Bool = false, open: Bool) -> ShopCharacterBar {
            ShopCharacterBar.of(id: id, owned: owned, worn: false, justBought: false, rows: [], giftArrived: false,
                                gachaAvailable: true, price: nil, balance: 250, santaBossOpen: open)
        }
        #expect(bar(SantaBoss.characterID, open: true) == .playSantaBoss)
        #expect(bar(SantaBoss.characterID, open: false) == .toMission)
        #expect(bar(SantaBoss.characterID, owned: true, open: true) == .wear)
        #expect(bar(DevAingArt.characterID, open: true) == .toMission, "산타가 아닌 미션 칸까지 [도전]이 됐다")

        func shop(_ state: SantaBossState?) throws -> NSBitmapImageRep {
            let store = stShopStore(owned: [])
            store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "me")
            store.applySantaBoss(state)
            store.selectShopItem(.character(SantaBoss.characterID))
            #expect(store.shopPickedCharacterID == SantaBoss.characterID)
            return try sbBitmap(CheckShopPanel(store: store, onBack: {}).frame(width: CheckMenuView.contentColumnWidth))
        }
        let closed = try shop(nil), open = try shop(SBFixture.decodedOpen), off = try shop(Self.offState())
        #expect(sbFirstDiffRow(closed, off) == nil, "꺼진 행사인데 상점 그림이 다르다")
        #expect(sbFirstDiffRow(closed, open) != nil, "행사가 열렸는데 상점 단추가 그대로다")
        #expect(closed.pixelsHigh == open.pixelsHigh, "[도전] 때문에 상점 높이가 바뀌었다")
        sbSave(sbPNG(open), "mac-4-shop.png")

        // 단추의 동작은 그림으로 못 잰다 — 연결 줄을 소스로 못 박는다(주석 제외). 실제 누름은 앱에서 해 보는 한 판의 몫이다.
        let code = try String(contentsOf: CheckCoreSourceLayout.repoRoot.appendingPathComponent("Sources/check/CheckShopPanel.swift"), encoding: .utf8)
            .components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        #expect(code.contains("ShopNavButton(title: SantaBossCopy.play) { store.openSantaBoss() }"), "상점 [도전]이 게임 창을 여는 문에 안 이어졌다")
    }

    @Test("팝오버를 열 때 — 모르면 묻고 · 10분 안엔 다시 안 묻고 · 칸이 서 있으면 10분 뒤 다시 물어 끝난 행사를 내린다 · 끝난 뒤엔 0건")
    func menuRefresh() async throws {
        let host = V0355WeeklyStoreTests.host("v0412-menu")
        GomokuStubProtocol.register(host: host) { rpc, _, index in
            guard rpc == "event_boss_state" else { return nil }
            return .init(body: index == 0 ? SBFixture.stateOK : SBFixture.stateOK.replacingOccurrences(of: #""state":"open""#, with: #""state":"ended""#))
        }
        let clock = V0355Clock(V0355WeeklyStoreTests.t0)
        let store = V0355WeeklyStoreTests.store(host: host, label: "v0412-menu", clock: clock)
        func count() -> Int { GomokuStubProtocol.count(host: host, rpc: "event_boss_state") }
        func open() async {
            store.setMenuPresented(true)
            await store.santaBossFetchTask?.value
            await V0355WeeklyStoreTests.settle()
            store.setMenuPresented(false)
        }
        await open()
        #expect(count() == 1 && store.santaBossRow != nil, "처음 연 팝오버가 행사 상태를 안 물었다(\(count())건)")
        clock.advance(599)
        await open()
        #expect(count() == 1, "10분 안에 다시 열었는데 또 물었다(\(count())건)")
        clock.advance(2)
        await open()
        #expect(count() == 2 && store.santaBossRow == nil, "끝난 행사의 칸이 남았다(\(count())건)")
        clock.advance(3_600)
        await open()
        #expect(count() == 2, "끝난 행사를 계속 묻는다(\(count())건)")
    }

    @Test("팝오버는 서버를 안 기다린다 — 답이 늦어도 바로 열리고 · 기다리는 동안 또 안 묻고 · 실패하면 서 있던 칸을 그대로 둔다")
    func menuOpensWithoutWaiting() async throws {
        let host = V0355WeeklyStoreTests.host("v0412-slow")
        GomokuStubProtocol.register(host: host) { rpc, _, index in
            guard rpc == "event_boss_state" else { return nil }
            return index == 0 ? .init(body: SBFixture.stateOK, delay: 1.0) : .init(status: 500, body: "{}")
        }
        let clock = V0355Clock(V0355WeeklyStoreTests.t0)
        let store = V0355WeeklyStoreTests.store(host: host, label: "v0412-slow", clock: clock)
        store.setMenuPresented(true)
        // 같은 턴에서 본다 — 여기까지 기다림이 없다.
        #expect(store.isMenuPresented, "팝오버가 안 열렸다")
        #expect(store.santaBossFetchTask != nil && store.santaBossRow == nil, "전제: 답이 아직 안 왔다")
        store.setMenuPresented(false)
        clock.advance(601)
        store.setMenuPresented(true)
        await store.santaBossFetchTask?.value
        #expect(GomokuStubProtocol.count(host: host, rpc: "event_boss_state") == 1, "답을 기다리는 동안 또 물었다")
        #expect(store.santaBossRow != nil, "늦게 온 답이 칸을 안 세웠다")
        store.setMenuPresented(false)

        clock.advance(601)
        store.setMenuPresented(true)
        #expect(store.isMenuPresented && store.santaBossRow != nil, "다시 읽는 동안 칸이 사라졌다")
        await store.santaBossFetchTask?.value
        #expect(GomokuStubProtocol.count(host: host, rpc: "event_boss_state") == 2, "전제: 실패할 요청이 나갔다")
        #expect(store.santaBossRow != nil, "한 번 실패했다고 칸이 사라졌다")
        store.setMenuPresented(false)
        store.setMenuPresented(true)
        await store.santaBossFetchTask?.value
        #expect(GomokuStubProtocol.count(host: host, rpc: "event_boss_state") == 3, "실패한 읽기를 답으로 세어 다음에 열 때 안 묻는다")
        store.setMenuPresented(false)
    }

    @Test("읽는 중에 로그인이 풀려도 — 앞 사람 상태를 지우고 · 다시 로그인하면 다시 물어 칸이 서고 · 늦게 온 앞 답은 버린다")
    func signOutWhileReading() async throws {
        let host = V0355WeeklyStoreTests.host("v0412-signout")
        GomokuStubProtocol.register(host: host) { rpc, _, index in
            guard rpc == "event_boss_state" else { return nil }
            switch index {
            case 0: return .init(body: SBFixture.state(owned: true, extra: #","status":"ok""#))
            case 1: return .init(body: SBFixture.state(owned: true, extra: #","status":"ok""#), delay: 0.6)
            default: return .init(body: SBFixture.stateOK)
            }
        }
        let store = V0355WeeklyStoreTests.store(host: host, label: "v0412-signout", clock: V0355Clock(V0355WeeklyStoreTests.t0))
        let session = store.session
        await store.refreshSantaBossState()?.value
        #expect(store.santaBossRow?.owned == true, "전제: 앞 사람은 이미 잡았다")
        let stale = try #require(store.refreshSantaBossState(), "전제: 읽기가 떠 있다")
        // 요청이 실제로 나간 뒤에 로그아웃한다(그 전이면 이 시험은 아무것도 안 잰다).
        let sent = Date().addingTimeInterval(5)
        while GomokuStubProtocol.count(host: host, rpc: "event_boss_state") < 2, Date() < sent { try? await Task.sleep(for: .milliseconds(10)) }
        try #require(GomokuStubProtocol.count(host: host, rpc: "event_boss_state") == 2, "전제: 둘째 읽기가 나갔다")
        store.clearPersistedSession()
        #expect(store.santaBossState == nil, "로그아웃했는데 앞 사람의 산타 상태가 남았다")

        store.session = session
        let fresh = try #require(store.refreshSantaBossState(), "다시 로그인했는데 산타 상태를 안 묻는다 — 떠 있음 표시가 남았다")
        await fresh.value
        await stale.value
        #expect(GomokuStubProtocol.count(host: host, rpc: "event_boss_state") == 3)
        #expect(store.santaBossRow != nil, "다시 로그인했는데 [산타] 칸이 안 선다")
        #expect(store.santaBossRow?.owned == false, "늦게 온 앞 사람의 답이 새 상태를 덮었다")
    }

    @Test("앱에 든 게임 파일은 맥용이다 — 내용 지문")
    func macGameFile() throws {
        let url = try #require(CheckResources.bundle.url(forResource: SantaBoss.resourceName, withExtension: "html"))
        let digest = SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
        #expect(digest == Self.macGameSHA256, "맥용 산타 게임 파일이 아니다(\(digest)) — 폰용이 들어갔거나 다시 만든 뒤 지문을 안 고쳤다")
    }

    @Test("첫 화면은 그림이 다 준비된 뒤에 — ready 신호는 바로 · 그 전 시작은 버림 · 그림 하나가 끝내 안 와도 6초면 선다 · 창 바탕은 남색")
    func firstScreenWaits() async throws {
        final class Inbox: NSObject, WKScriptMessageHandler {
            var texts: [String] = []
            func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
                if let text = message.body as? String { texts.append(text) }
            }
        }
        // 창 없는 웹뷰(닫은 뒤 미리 읽힌 페이지처럼 화면 박자가 안 돌 수 있다). 넷째 그림은 끝내 안 온다. 6초 한도는 시험이 쥐고 있다가 넘긴다(붐비는 맥에서 때를 놓치지 않게).
        let inbox = Inbox(), config = WKWebViewConfiguration()
        config.userContentController.add(inbox, name: SantaBoss.messageHandlerName)
        config.userContentController.addUserScript(WKUserScript(source: """
            (()=>{const d=HTMLImageElement.prototype.decode;let n=0;
            HTMLImageElement.prototype.decode=function(){return n++===3?new Promise(()=>{}):d.call(this);};
            const st=window.setTimeout;window.setTimeout=(f,ms,...a)=>ms===6000?(window.__limit=f,0):st(f,ms,...a);})();
            """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let web = WKWebView(frame: NSRect(origin: .zero, size: SantaBossWindowController.contentSize), configuration: config)
        let url = try #require(CheckResources.bundle.url(forResource: SantaBoss.resourceName, withExtension: "html"))
        web.loadHTMLString(try String(contentsOf: url, encoding: .utf8), baseURL: nil)
        let waiting = await SBInput.until(web) { SBInput.phase($0) == "loading" }
        try #require(SBInput.phase(waiting) == "loading", "그림이 안 왔는데 첫 화면이 섰다 — \(SBInput.phase(waiting))")
        #expect(inbox.texts.contains { $0.contains("\"ready\"") }, "앱에 보내는 ready 가 그림을 기다린다")
        _ = await SBInput.js(web, "__xg.act(); 0")
        #expect(SBInput.phase(await SBInput.look(web)) == "loading", "첫 화면이 서기 전 누름이 판을 시작했다")
        #expect(await SBInput.js(web, "typeof window.__limit") as? String == "function", "6초 한도가 안 걸렸다(화면 박자가 아니라 setTimeout 이어야 한다)")
        _ = await SBInput.js(web, "window.__limit(); 0")
        let shown = await SBInput.until(web) { SBInput.phase($0) == "ready" }
        #expect(SBInput.phase(shown) == "ready", "그림 하나가 안 오면 첫 화면이 영영 안 선다")
        #expect(!inbox.texts.contains { $0.contains("\"start\"") }, "버린 누름이 뒤늦게 판을 시작했다")

        await SantaBossWindowTurn.take()
        defer { SantaBossWindowTurn.release() }
        let controller = SantaBossWindowController.shared
        defer { controller.close() }
        controller.show(store: V0355WeeklyStoreTests.store(host: V0355WeeklyStoreTests.host("v0412-first"), label: "v0412-first",
                                                           clock: V0355Clock(V0355WeeklyStoreTests.t0)))
        #expect(controller.webView?.isOpaque == false, "웹뷰가 제 바탕(회색)을 칠한다")
        #expect(controller.window?.backgroundColor == SantaBossWindowController.background)
    }

    @Test("실제 창에서 잰 빠르기 — 마우스 · 키보드 모두 240(예전 620 · 480)")
    func realSpeed() async throws {
        await SantaBossWindowTurn.take()
        defer { SantaBossWindowTurn.release() }
        let host = V0355WeeklyStoreTests.host("v0412-speed")
        GomokuStubProtocol.register(host: host) { rpc, _, _ in
            switch rpc {
            case "event_boss_state": return .init(body: SBFixture.stateOK)
            case "event_boss_start": return .init(body: SBFixture.startOK)
            default: return nil
            }
        }
        let store = V0355WeeklyStoreTests.store(host: host, label: "v0412-speed", clock: V0355Clock(V0355WeeklyStoreTests.t0))
        await store.refreshSantaBossState()?.value
        let controller = SantaBossWindowController.shared
        defer { controller.close() }
        store.openSantaBoss()
        let window = try #require(controller.window), web = try #require(controller.webView)
        let ready = await SBInput.until(web) { SBInput.phase($0) == "ready" }
        try #require(SBInput.phase(ready) == "ready", "게임 첫 화면이 안 떴다 — \(ready)")
        SBInput.key(window, code: 49, chars: " ", down: true)
        SBInput.key(window, code: 49, chars: " ", down: false)
        let play = await SBInput.until(web, seconds: 15) { SBInput.phase($0) == "play" }
        try #require(SBInput.phase(play) == "play", "판이 안 시작했다")
        /// 입력을 준 채 엔진을 한 번에 0.5초 밀며 가장 빠른 걸음(초당)을 잰다 — 밀기는 한 JS 안이라 사이에 실시간 프레임이 못 낀다.
        func fastest() async -> Double {
            await SBInput.js(web, """
                (()=>{__xg.god(true);let a=__xg.st().plx,m=0;for(let i=0;i<30;i++){if(__xg.paused())__xg.act();__xg.step(1/60);
                const b=__xg.st().plx;m=Math.max(m,Math.abs(b-a)*60);a=b;}return m;})()
                """) as? Double ?? -1
        }
        // 마우스: 왼쪽 끝으로 보낸 뒤 오른쪽 끝을 가리킨다.
        await SBInput.hover(web, gameX: 40, gameY: 300)
        for _ in 0..<8 { _ = await fastest() }
        await SBInput.hover(web, gameX: 760, gameY: 300)
        let mouse = await fastest()
        #expect(abs(mouse - Self.macSpeed) < 2, "마우스 최고 빠르기 \(mouse) ≠ 240")
        // 키보드: ← 를 누르고 있는다(지금 자리에서 왼쪽으로 자리가 남아 있다).
        await SBInput.hover(web, gameX: 760, gameY: 300)
        for _ in 0..<8 { _ = await fastest() }
        let arrow = String(UnicodeScalar(0xF702)!)
        SBInput.key(window, code: 123, chars: arrow, down: true)
        let keyboard = await fastest()
        SBInput.key(window, code: 123, chars: arrow, down: false)
        #expect(abs(keyboard - Self.macSpeed) < 2, "키보드 최고 빠르기 \(keyboard) ≠ 240")
        print("[v0412] 실제 창 최고 빠르기 — 마우스 \(mouse) · 키보드 \(keyboard)")
    }
}
