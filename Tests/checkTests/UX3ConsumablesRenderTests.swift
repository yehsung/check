import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

/// 맥 셋째 판 갈래 a · A3 — 상점 [소모품] 탭(안 C 가로 카드 두 장) · 울트라 찌르기권 여러 장 사기(§5-2).
///
/// 렌더는 상태마다 어두운 · 밝은 두 장(`UX3_SHOTS_DIR` 이 있을 때만 PNG). 맥 상점 팔레트는 고정 색이라 두 모드가 같은 그림이어야 한다.
@Suite("맥 셋째 판 A3 상점 [소모품] · 울트라 여러 장", .serialized)
@MainActor
struct UX3ConsumablesRenderTests {

    // MARK: - 순수 판정

    @Test("수량: 1 ~ 서버 상한 · [+]는 상한에서만 막힘 · 값이 없으면 1장 고정 · 합계로 모자람")
    func quantityBounds() {
        let store = Self.store(ruby: 13)
        store.selectShopItem(.ultra)
        #expect(store.ultraQuantity == 1 && store.ultraQuantityMax == 20)
        #expect(!store.canDecreaseUltraQuantity && store.canIncreaseUltraQuantity)
        store.increaseUltraQuantity(); store.increaseUltraQuantity()
        #expect(store.ultraQuantity == 3)
        #expect(store.shopSelectionPrice == 15, "합계 = 한 장 값 × N")
        #expect(ShopText.shortfall(price: store.shopSelectionPrice, balance: store.rubyBalance) == "루비 2개 부족")
        #expect(!store.canConfirmShopPurchase)
        #expect(store.canIncreaseUltraQuantity, "[+]는 살 수 있는 수에서 막지 않는다(모자람은 단추 자리 글이 말한다)")
        store.decreaseUltraQuantity()
        #expect(store.ultraQuantity == 2 && store.shopSelectionPrice == 10 && store.canConfirmShopPurchase,
                "[−]로 내리면 다시 [구매하기]")
        for _ in 0..<40 { store.increaseUltraQuantity() }
        #expect(store.ultraQuantity == 20 && !store.canIncreaseUltraQuantity, "상한(서버 ultra_buy_max)에서 멈춘다")
        // 상한은 서버 값을 따른다(앱에 숫자를 박지 않는다).
        store.ultraBuyMax = 7
        #expect(store.ultraQuantityMax == 7 && store.ultraQuantity == 7, "상한이 내려오면 고른 수도 상한으로 접힌다")
        store.ultraBuyMax = nil
        #expect(store.ultraQuantityMax == 1 && store.ultraQuantity == 1 && !store.canIncreaseUltraQuantity,
                "서버가 상한을 안 주면 지금처럼 1장 고정")
        // 다시 고르면 1부터.
        store.ultraBuyMax = 20
        store.selectShopItem(.ultra)
        store.selectShopItem(.ultra)
        #expect(store.shopSelection == .ultra && store.ultraQuantity == 1)
    }

    @Test("콕 '상점에서 사기 ›' 문: [소모품] 탭 · 울트라를 고른 채 열리고 ‹ 는 콕으로")
    func pokeDoorOpensUltraPicked() {
        let store = Self.store(ruby: 420)
        store.closeShopPanel()
        store.openShop(tab: .consumables, select: .ultra, origin: .poke)
        #expect(store.isShopPanelVisible && store.shopTab == .consumables && store.shopSelection == .ultra)
        #expect(store.shopOrigin == .poke && store.ultraQuantity == 1)
        store.backFromShopPanel()
        #expect(!store.isShopPanelVisible && store.isPokePanelVisible, "‹ 는 들어온 화면(콕)으로")
    }

    @Test("상한 숫자 · 쓰임 글의 홀드 시간을 앱 소스에 박지 않는다")
    func noHardcodedServerNumbers() throws {
        let ultra = V0317ShopTests.stripped(try V0317ShopTests.source("WorkTimerStoreShopUltra.swift"))
        #expect(!ultra.contains("20"), "상한 20 은 서버 값(ultra_buy_max)이다")
        #expect(ultra.contains("ultraBuyMax ?? 1"))
        let panel = V0317ShopTests.stripped(try V0317ShopTests.source("CheckShopPanel.swift"))
        #expect(!panel.contains("콕에서 이름을 3초"), "홀드 시간은 UltraChargeStyle 하나에서")
        #expect(ShopText.ultraUse == "콕에서 이름을 \(UltraChargeStyle.holdSecondsText)초 꾹")
        // 뺀 글(4-1-5 '뺀 정보'): 이름 끝 '1개' · 확성기 옛 부제 · 펼침 표시만 있던 줄.
        #expect(!panel.contains("울트라 찌르기 1개") && !panel.contains("모두의 화면에 크게 떠요"))
        #expect(panel.contains("ShopText.megaphoneWrite") && panel.contains("store.toggleMegaphoneComposer()"))
        // 판에서 buyUltra 를 직접 부르지 않는다(2단 구매).
        #expect(!panel.contains("store.buyUltra("))
    }

    @Test("세는 말은 '장' — 카드 · 산 뒤 판 · 콕 배지 말풍선 · 울트라 화면 · 발사 안내")
    func countWordIsJang() {
        #expect(ShopText.ultraHeld(7) == "보유 7장" && ShopText.ultraHeld(nil) == "보유 —")
        #expect(ShopText.ultraBought(3) == "울트라 찌르기권 3장을 샀어요")
        #expect(UltraBalanceText.badgeHelp(balance: 12) == "울트라 12장 — 눌러서 보기")
        #expect(UltraPanelCopy.heroCaption(balance: 3, hasFailed: false) == "\(UltraChargeStyle.holdSecondsText)초 꾹 누르면 한 장 써요")
        #expect(WorkTimerStore.ultraSentNotice(balance: 2) == "울트라 발사! 남은 울트라 2장")
        #expect(WorkTimerStore.ultraSentNotice(balance: 0) == "울트라 발사! 이제 0장이에요")
    }

    // MARK: - 사기(스텁 서버)

    @Test("3장 사기: buy_ultra 를 한 번 · p_count 3 · 서버가 준 잔액으로 갱신 · 고른 채 '3장을 샀어요'")
    func buysOnceWithCount() async throws {
        let host = "a3-ultra-ok"
        A3UltraStub.set(host, ["/rest/v1/rpc/buy_ultra": .init(body: #"{"status":"ok","ruby_balance":405,"ultra_balance":10,"count":3}"#)])
        let store = Self.stubStore(host: host, ruby: 420)
        store.selectShopItem(.ultra)
        store.increaseUltraQuantity(); store.increaseUltraQuantity()
        store.confirmShopPurchase()
        #expect(store.purchasingID == WorkTimerStore.ultraPurchaseID)
        store.confirmShopPurchase()   // 겹쳐 눌러도 한 번
        #expect(await Self.waitUntil { store.purchasingID == nil })
        let buys = A3UltraStub.requests(host).filter { $0.path == "/rest/v1/rpc/buy_ultra" }
        #expect(buys.count == 1, "buy_ultra 가 \(buys.count)번 나갔다 — 한 번에 N장이어야 한다")
        #expect(buys.first?.body.contains(#""p_count":3"#) == true, "본문: \(buys.first?.body ?? "-")")
        #expect(store.rubyBalance == 405 && store.ultraBalance == 10, "서버가 준 값으로만 갱신")
        #expect(store.shopSelection == .ultra && store.shopUltraBoughtCount == 3 && store.shopNotice == nil)
        // 다른 것을 고르면 산 뒤 판은 내려간다 · 다시 고르면 1장부터.
        store.selectShopItem(.ultra)
        store.selectShopItem(.ultra)
        #expect(store.shopUltraBoughtCount == nil && store.ultraQuantity == 1)
        // [콕 찌르기로 ›]
        store.isShopPanelVisible = true
        store.openPokeFromShop()
        #expect(store.isPokePanelVisible && !store.isShopPanelVisible)
    }

    @Test("구매 실패 → 상점 상태를 다시 읽어 실제 보유 수 · 다시 읽기가 끝날 때까지 [구매하기] 잠금")
    func failureRereadsAndLocks() async throws {
        let host = "a3-ultra-fail"
        A3UltraStub.set(host, [
            "/rest/v1/rpc/buy_ultra": .init(status: 500, body: #"{"message":"boom"}"#),
            // 서버는 사실 처리했다(끊긴 응답) — 다시 읽으면 보유 10 · 잔액 405. 늦게 오게 해 잠금을 잰다.
            "/rest/v1/rpc/shop_state": .init(body: #"{"ruby_balance":405,"ultra_balance":10,"ultra_price":5,"ultra_buy_max":20}"#,
                                             delay: 0.4),
        ])
        let store = Self.stubStore(host: host, ruby: 420)
        store.selectShopItem(.ultra)
        store.increaseUltraQuantity(); store.increaseUltraQuantity()
        store.confirmShopPurchase()
        #expect(await Self.waitUntil { store.purchasingID == nil })
        #expect(store.shopNotice == "구매 실패")
        #expect(store.shopUltraRereadPending && !store.canConfirmShopPurchase, "다시 읽는 동안 [구매하기]가 열려 있다")
        store.confirmShopPurchase()
        #expect(store.purchasingID == nil, "잠금 중에 또 샀다")
        #expect(await Self.waitUntil { !store.shopUltraRereadPending })
        #expect(store.ultraBalance == 10 && store.rubyBalance == 405, "다시 읽은 실제 보유 수가 안 보인다")
        #expect(store.canConfirmShopPurchase, "다시 읽기가 끝났는데 잠겨 있다")
        let paths = A3UltraStub.requests(host).map(\.path)
        #expect(paths.filter { $0 == "/rest/v1/rpc/buy_ultra" }.count == 1)
        #expect(paths.contains("/rest/v1/rpc/shop_state"))
    }

    // MARK: - 렌더 (상태마다 어두운 · 밝은)

    enum ConsState: String, CaseIterable {
        /// ① 아무것도 안 고름 — 판 없음(루비 420)
        case first
        /// ② 울트라 · 수량 3 · 합계 15 · [구매하기]
        case qty3
        /// ③ 루비 13 · 3장 — '루비 2개 부족'
        case short
        /// ④ 3장 산 직후 — 보유 10장 · '울트라 찌르기권 3장을 샀어요' [콕 찌르기로 ›]
        case bought
        /// 시안 밖: 서버가 상한을 안 줌 — 수량 단추 없이 1장
        case single
    }

    @Test("상점 [소모품] — 시안 네 상태(+ 1장 고정)를 어두운 · 밝은으로 그린다", arguments: ConsState.allCases)
    func renderConsumables(_ state: ConsState) throws {
        let store = Self.store(for: state)
        var heights: [CGFloat] = []
        var bitmaps: [NSBitmapImageRep] = []
        for (look, appearance) in UX3ShopRenderTests.looks {
            let view = CheckShopPanel(store: store, clipsOverflowInsteadOfScroll: true, onBack: {})
            let bitmap = try #require(UX3ShopRenderTests.render(view, appearance: appearance))
            heights.append(CGFloat(bitmap.pixelsHigh) / 2)
            bitmaps.append(bitmap)
            UX3ShopRenderTests.save(bitmap, name: "shop-consumables-\(state.rawValue)-\(look).png")
        }
        #expect(heights[0] == heights[1], "어두운 · 밝은 구성이 갈렸다: \(heights)")
        // 판이 서도 패널 높이는 같다(고르는 순간 창이 출렁이지 않게).
        let baseline = try #require(UX3ShopRenderTests.render(CheckShopPanel(store: Self.store(for: .first),
                                                                              clipsOverflowInsteadOfScroll: true, onBack: {}),
                                                               appearance: UX3ShopRenderTests.looks[0].1))
        #expect(abs(heights[0] - CGFloat(baseline.pixelsHigh) / 2) < 0.5)
        // 판 유무: 바닥 판 자리(아래 50pt)에 파랑 테가 있는가 — 고르기 전엔 비어 있다(4번).
        let barInk = Self.accentPixels(bitmaps[0], bottomPoints: 50)
        if state == .first {
            #expect(barInk < 40, "고르기 전인데 판 자리에 파랑이 있다(\(barInk)px)")
            #expect(store.shopSelection == nil)
        } else {
            #expect(barInk > 300, "판이 안 그려졌다(\(barInk)px)")
        }
        switch state {
        case .qty3:
            #expect(store.ultraQuantity == 3 && store.shopSelectionPrice == 15 && store.canConfirmShopPurchase)
        case .short:
            #expect(ShopText.shortfall(price: store.shopSelectionPrice, balance: store.rubyBalance) == "루비 2개 부족")
        case .bought:
            #expect(store.shopUltraBoughtCount == 3 && ShopText.ultraHeld(store.ultraBalance) == "보유 10장")
        case .single:
            #expect(store.ultraQuantityMax == 1 && store.shopSelectionPrice == 5)
        case .first:
            break
        }
    }

    @Test("카드 한 장은 판 너비 × 80pt — 고른 칸(2px 테 · 체크)도 같은 크기")
    func cardGeometry() throws {
        for picked in [false, true] {
            let card = ShopConsumableCard(picked: picked, name: ShopText.ultraName, use: ShopText.ultraUse, price: 5) {
                Image(systemName: "bolt.fill")
            } bottom: {
                Text(ShopText.ultraHeld(120)).font(.caption2)
            }
            let bitmap = try #require(UX3ShopRenderTests.render(card.frame(width: 292), appearance: UX3ShopRenderTests.looks[0].1))
            #expect(CGFloat(bitmap.pixelsHigh) / 2 == 80)
        }
        #expect(CheckShopPanel.consumableListHeight == 168)
    }

    @Test("콕 화면 잔량 배지 — 한 · 두 · 세 자리(99+) 폭이 제목 줄 예산 안", arguments: [7, 10, 42, 99, 100, 240])
    func renderPokeBadge(_ balance: Int) throws {
        let digits = UltraBalanceText.badge(balance: balance).count
        let budget = UltraBalanceText.badgeOverflows(balance: balance)
            ? PokeTitleRowWidthBudget.overflowBadgeWidth : PokeTitleRowWidthBudget.badgeWidth(digits: digits)
        var widths: [CGFloat] = []
        for (look, appearance) in UX3ShopRenderTests.looks {
            let view = UltraBalanceBadge(balance: balance, action: {})
            var out: NSBitmapImageRep?
            let draw = {
                let renderer = ImageRenderer(content: view.fixedSize()
                    .environment(\.colorScheme, appearance?.name == .darkAqua ? .dark : .light))
                renderer.scale = 2
                if let tiff = renderer.nsImage?.tiffRepresentation { out = NSBitmapImageRep(data: tiff) }
            }
            if let appearance { appearance.performAsCurrentDrawingAppearance(draw) } else { draw() }
            let bitmap = try #require(out)
            widths.append(CGFloat(bitmap.pixelsWide) / 2)
            UX3ShopRenderTests.save(bitmap, name: "poke-ultra-badge-\(balance)-\(look).png")
        }
        #expect(widths[0] == widths[1])
        #expect(widths[0] <= budget + 1, "배지 \(balance): 실측 \(widths[0])pt > 예산 \(budget)pt")
    }

    // MARK: - 픽스처

    static func store(ruby: Int = 420, function: String = #function, line: Int = #line) -> WorkTimerStore {
        let s = UX3ShopRenderTests.store(owned: ["shiba"], ruby: ruby, function: function, line: line)
        s.selectShopTab(.consumables)
        s.megaphone.applyInfo(MegaphoneInfoResponse(price: 30, cooldownSeconds: 600, cooldownRemainingSeconds: 0,
                                                    recipients: 46, maxLength: 198), mirrorsRubyBalance: false)
        return s
    }

    static func store(for state: ConsState) -> WorkTimerStore {
        switch state {
        case .first:
            return store(ruby: 420)
        case .qty3:
            let s = store(ruby: 420)
            s.selectShopItem(.ultra)
            s.increaseUltraQuantity(); s.increaseUltraQuantity()
            return s
        case .short:
            let s = store(ruby: 13)
            s.selectShopItem(.ultra)
            s.increaseUltraQuantity(); s.increaseUltraQuantity()
            return s
        case .bought:
            let s = store(ruby: 405)
            s.selectShopItem(.ultra)
            s.ultraBalance = 10
            s.shopUltraBoughtCount = 3
            return s
        case .single:
            let s = store(ruby: 420)
            s.ultraBuyMax = nil
            s.selectShopItem(.ultra)
            return s
        }
    }

    static func stubStore(host: String, ruby: Int, function: String = #function) -> WorkTimerStore {
        let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                          session: A3UltraStub.session())
        let store = WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                                   defaults: CheckTestScratch.defaults("ux3-a3-" + host, function: function))
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "me")
        store.applyShopState(ShopStateResponse(rubyBalance: ruby, ultraBalance: 7, ultraPrice: 5, ultraBuyMax: 20, characters: nil))
        store.shopLoaded = true
        store.shopTab = .consumables
        return store
    }

    static func waitUntil(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<400 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return condition()
    }

    /// 아래 `bottomPoints` 안의 파랑(accent 0.33 · 0.67 · 1.0 근처) 픽셀 수 — 판 테가 서 있는가.
    static func accentPixels(_ bitmap: NSBitmapImageRep, bottomPoints: Int) -> Int {
        var count = 0
        let height = bitmap.pixelsHigh
        for y in max(0, height - bottomPoints * 2)..<height {
            for x in 0..<bitmap.pixelsWide {
                guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                if c.blueComponent > 0.85, c.redComponent < 0.5, c.greenComponent > 0.5, c.greenComponent < 0.85 { count += 1 }
            }
        }
        return count
    }
}

/// 경로마다 답(상태 · 본문 · 늦춤)을 주고 요청을 남기는 스텁(호스트마다 따로).
final class A3UltraStub: URLProtocol {
    struct Reply {
        var status = 200
        var body = "[]"
        var delay: TimeInterval = 0
    }

    private static let lock = NSLock()
    private nonisolated(unsafe) static var replies: [String: [String: Reply]] = [:]
    private nonisolated(unsafe) static var log: [String: [(path: String, body: String)]] = [:]

    static func set(_ host: String, _ map: [String: Reply]) {
        lock.lock(); defer { lock.unlock() }
        replies[host] = map
        log[host] = []
    }

    static func requests(_ host: String) -> [(path: String, body: String)] {
        lock.lock(); defer { lock.unlock() }
        return log[host] ?? []
    }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [A3UltraStub.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    private static func bodyText(_ request: URLRequest) -> String {
        if let body = request.httpBody { return String(data: body, encoding: .utf8) ?? "" }
        guard let stream = request.httpBodyStream else { return "" }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let n = stream.read(&buffer, maxLength: buffer.count)
            if n <= 0 { break }
            data.append(buffer, count: n)
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    override func startLoading() {
        let host = request.url?.host ?? ""
        let path = request.url?.path ?? ""
        Self.lock.lock()
        Self.log[host, default: []].append((path, Self.bodyText(request)))
        let reply = Self.replies[host]?[path] ?? Reply()
        Self.lock.unlock()
        if reply.delay > 0 { Thread.sleep(forTimeInterval: reply.delay) }
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
